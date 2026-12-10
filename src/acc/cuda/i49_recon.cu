// I49: GPU double-precision reconstruct chain (see i49_recon.h).
// Mirrors BackProjector::reconstruct (skip_gridding path), windowToOridimRealSpace, softMaskOutsideMap
// (default radius/width) and Projector::griddingCorrect element by element. Differences to the CPU path
// come only from FP association order (radial weight sums, background average) and cuFFT vs FFTW.
#include <cuda_runtime.h>
#include <cufft.h>
#include <chrono>
#include <cmath>
#include <cstdio>
#include <cstdlib>
#include <algorithm>
#include <vector>
#include <cstring>
#include <thread>
#include "src/acc/cuda/i49_recon.h"
#include "src/i49_timer.h"

namespace i49 {

static int g_device = -1;
void setDevice(int dev) { g_device = dev; }
int device() { return g_device; }

int mode()
{
	static int m = [] {
		const char *e = std::getenv("RELION_I49_RECON");
		return (e == nullptr) ? 1 : std::atoi(e);   // default on; RELION_I49_RECON=0 restores the CPU path
	}();
	return m;
}

#define I49_PI 3.14159265358979323846

// RELION's ROUND/FLOOR macros (macros.h), reproduced for device code.
__device__ __forceinline__ int i49_round(double x) { return (x > 0) ? (int)(x + 0.5) : (int)(x - 0.5); }
__device__ __forceinline__ int i49_floor(double x) { return (x == (int)x) ? (int)x : ((x > 0) ? (int)x : (int)(x - 1)); }

struct DevParams {
	// BP arrays (centred, x from 0): dims and logical origins
	int bz, by, bx; long bz0, by0, bx0;
	int max_r2, round_max_r2, r_max, minres_map, tau2_n;
	double pad, oversampling_correction, tau2_fudge;
	bool do_map;
	// Fourier output (N, N, N/2+1)
	int N, Nh;
};

// Regularised weight of one BP element (CPU: decenter + the do_map loop). Returns false on invalid tau2.
__device__ __forceinline__ double regularisedWeight(const DevParams &p, const double *__restrict__ weight,
                                                    const double *__restrict__ tau2, long bidx, int r2, int *err)
{
	double invw = weight[bidx];
	if (p.do_map && r2 < p.max_r2)
	{
		int ires = i49_round(sqrt((double)r2) / p.pad);
		if (ires >= p.tau2_n) { *err = 1; return invw; }
		double t = tau2[ires], invtau2;
		if (t > 0.)
			invtau2 = 1. / (p.oversampling_correction * p.tau2_fudge * t);
		else if (t < 1e-20)
			invtau2 = (invw > 1e-20) ? 1. / (0.001 * invw) : 0.;
		else { *err = 1; invtau2 = 0.; }
		if (ires >= p.minres_map)
			invw += invtau2;
	}
	return invw;
}

// Pass 1: per-shell sums of the regularised weight over r2 < round_max_r2 (shell = FLOOR(sqrt(r2)/pad)).
// Deterministic: each warp owns a contiguous slice and a private shared histogram, lanes add in lane order;
// warps are combined in warp order, blocks later in block order.
constexpr int HIST_WARPS = 8;
__global__ void k_shell_sums(DevParams p, const double *__restrict__ weight, const double *__restrict__ tau2,
                             double *__restrict__ part_sum, int *__restrict__ part_cnt, int *err)
{
	extern __shared__ unsigned char smem[];
	double *hs = (double *)smem;                         // [HIST_WARPS][r_max]
	int *hc = (int *)(hs + HIST_WARPS * p.r_max);        // [HIST_WARPS][r_max]
	const int warp = threadIdx.x >> 5, lane = threadIdx.x & 31;
	for (int i = threadIdx.x; i < HIST_WARPS * p.r_max; i += blockDim.x) { hs[i] = 0.; hc[i] = 0; }
	__syncthreads();
	const long n = (long)p.bz * p.by * p.bx;
	const long nwarps = (long)gridDim.x * HIST_WARPS;
	const long gw = (long)blockIdx.x * HIST_WARPS + warp;
	const long chunk = (n + nwarps - 1) / nwarps;
	const long beg = gw * chunk, end = min(n, beg + chunk);
	double *mys = hs + warp * p.r_max; int *myc = hc + warp * p.r_max;
	for (long base = beg; base < end; base += 32)
	{
		long idx = base + lane;
		int shell = -1; double w = 0.;
		if (idx < end)
		{
			int x = (int)(idx % p.bx); long t = idx / p.bx; int y = (int)(t % p.by); int z = (int)(t / p.by);
			long kp = z + p.bz0, ip = y + p.by0, jp = x + p.bx0;
			int r2 = (int)(kp * kp + ip * ip + jp * jp);
			if (r2 < p.round_max_r2)
			{
				w = regularisedWeight(p, weight, tau2, idx, r2, err);
				shell = i49_floor(sqrt((double)r2) / p.pad);
				if (shell >= p.r_max) { *err = 2; shell = -1; }
			}
		}
		for (int l = 0; l < 32; l++)
		{
			if (lane == l && shell >= 0) { mys[shell] += w; myc[shell] += 1; }
			__syncwarp();
		}
	}
	__syncthreads();
	for (int s = threadIdx.x; s < p.r_max; s += blockDim.x)
	{
		double a = 0.; int c = 0;
		for (int w = 0; w < HIST_WARPS; w++) { a += hs[w * p.r_max + s]; c += hc[w * p.r_max + s]; }
		part_sum[(long)blockIdx.x * p.r_max + s] = a;
		part_cnt[(long)blockIdx.x * p.r_max + s] = c;
	}
}

__global__ void k_shell_final(int nblocks, int r_max, const double *__restrict__ part_sum, const int *__restrict__ part_cnt,
                              double *__restrict__ radavg, int *err)
{
	int s = blockIdx.x * blockDim.x + threadIdx.x;
	if (s >= r_max) return;
	double a = 0.; long c = 0;
	for (int b = 0; b < nblocks; b++) { a += part_sum[(long)b * r_max + s]; c += part_cnt[(long)b * r_max + s]; }
	if (c > 0 || a > 0.)
		radavg[s] = a / (1000. * (double)c);
	else
		*err = 3; // CPU: REPORT_ERROR("BUG: zeros in counter or radavg_weight!")
}

// Pass 2: divide, window into the (N, N, N/2+1) layout and CenterFFTbySign.
__global__ void k_divide_window(DevParams p, const double2 *__restrict__ data, const double *__restrict__ weight,
                                const double *__restrict__ tau2, const double *__restrict__ radavg,
                                double2 *__restrict__ F, int *err)
{
	const long n = (long)p.N * p.N * p.Nh;
	for (long idx = (long)blockIdx.x * blockDim.x + threadIdx.x; idx < n; idx += (long)gridDim.x * blockDim.x)
	{
		int x = (int)(idx % p.Nh); long t = idx / p.Nh; int y = (int)(t % p.N); int z = (int)(t / p.N);
		long kp = (z < p.Nh) ? z : z - p.N;
		long ip = (y < p.Nh) ? y : y - p.N;
		long jp = x;
		int r2 = (int)(kp * kp + ip * ip + jp * jp);
		double2 v = make_double2(0., 0.);
		if (r2 <= p.max_r2)
		{
			long bidx = ((kp - p.bz0) * p.by + (ip - p.by0)) * p.bx + (jp - p.bx0);
			double2 d = data[bidx];
			double w = regularisedWeight(p, weight, tau2, bidx, r2, err);
			int ires = i49_floor(sqrt((double)r2) / p.pad);
			double ra = radavg[(ires < p.r_max) ? ires : (p.r_max - 1)];
			double wd = (w > ra) ? w : ra;  // XMIPP_MAX(Fweight, radavg)
			if (wd != 0.) { d.x /= wd; d.y /= wd; }
			v = d;
		}
		if (((z ^ y ^ x) & 1) != 0) { v.x = -v.x; v.y = -v.y; }
		F[idx] = v;
	}
}

struct MaskParams {
	int N, ori; long firstN, firstO;   // logical first index of the padded and the windowed box
	double normfft, radius, radius_p, cosine_width;
	double gc_den;                      // ori_size * padding_factor
	int gc_mode;                        // 2 = sinc^2, 1 = sinc
};

// Pass 3: window the real-space box to ori, normalise, and background sums of softMaskOutsideMap.
constexpr int RED_THREADS = 256;
__global__ void k_window_norm_bg(MaskParams m, const double *__restrict__ R, double *__restrict__ V,
                                 double *__restrict__ part)
{
	__shared__ double ss[RED_THREADS], sb[RED_THREADS];
	const long n = (long)m.ori * m.ori * m.ori;
	double sum = 0., sum_bg = 0.;
	for (long idx = (long)blockIdx.x * blockDim.x + threadIdx.x; idx < n; idx += (long)gridDim.x * blockDim.x)
	{
		int x = (int)(idx % m.ori); long t = idx / m.ori; int y = (int)(t % m.ori); int z = (int)(t / m.ori);
		long k = z + m.firstO, i = y + m.firstO, j = x + m.firstO;              // logical indices
		long zr = k - m.firstN, yr = i - m.firstN, xr = j - m.firstN;           // direct indices in the N box
		double v = R[(zr * m.N + yr) * m.N + xr] / m.normfft;
		V[idx] = v;
		double r = sqrt((double)(k * k + i * i + j * j));
		if (r < m.radius) continue;
		else if (r > m.radius_p) { sum += 1.; sum_bg += v; }
		else
		{
			double raisedcos = 0.5 + 0.5 * cos(I49_PI * (m.radius_p - r) / m.cosine_width);
			sum += raisedcos; sum_bg += raisedcos * v;
		}
	}
	ss[threadIdx.x] = sum; sb[threadIdx.x] = sum_bg;
	__syncthreads();
	for (int s = RED_THREADS / 2; s > 0; s >>= 1)
	{
		if (threadIdx.x < s) { ss[threadIdx.x] += ss[threadIdx.x + s]; sb[threadIdx.x] += sb[threadIdx.x + s]; }
		__syncthreads();
	}
	if (threadIdx.x == 0) { part[2 * blockIdx.x] = ss[0]; part[2 * blockIdx.x + 1] = sb[0]; }
}

__global__ void k_bg_final(int nblocks, const double *__restrict__ part, double *__restrict__ bg)
{
	if (blockIdx.x != 0 || threadIdx.x != 0) return;
	double s = 0., b = 0.;
	for (int i = 0; i < nblocks; i++) { s += part[2 * i]; b += part[2 * i + 1]; }
	bg[0] = b / s;
}

// Pass 4: apply the soft mask and the gridding correction.
__global__ void k_mask_grid(MaskParams m, const double *__restrict__ bg, double *__restrict__ V)
{
	const long n = (long)m.ori * m.ori * m.ori;
	const double sum_bg = bg[0];
	for (long idx = (long)blockIdx.x * blockDim.x + threadIdx.x; idx < n; idx += (long)gridDim.x * blockDim.x)
	{
		int x = (int)(idx % m.ori); long t = idx / m.ori; int y = (int)(t % m.ori); int z = (int)(t / m.ori);
		long k = z + m.firstO, i = y + m.firstO, j = x + m.firstO;
		double v = V[idx];
		double r = sqrt((double)(k * k + i * i + j * j));
		if (r >= m.radius)
		{
			if (r > m.radius_p) v = sum_bg;
			else
			{
				double raisedcos = 0.5 + 0.5 * cos(I49_PI * (m.radius_p - r) / m.cosine_width);
				v = (1 - raisedcos) * v + raisedcos * sum_bg;
			}
		}
		if (r > 0.)
		{
			double rval = r / m.gc_den;
			double sinc = sin(I49_PI * rval) / (I49_PI * rval);
			if (m.gc_mode == 2) v /= sinc * sinc;
			else v /= sinc;
		}
		V[idx] = v;
	}
}

#define I49_CK(x) do { cudaError_t e_ = (x); if (e_ != cudaSuccess) { std::fprintf(stderr, "I49 CUDA error %s at %s:%d\n", cudaGetErrorString(e_), __FILE__, __LINE__); ok = false; goto done; } } while (0)
#define I49_CF(x) do { cufftResult r_ = (x); if (r_ != CUFFT_SUCCESS) { std::fprintf(stderr, "I49 cuFFT error %d at %s:%d\n", (int)r_, __FILE__, __LINE__); ok = false; goto done; } } while (0)

struct PlanCache { int N = 0; cufftHandle plan = 0; size_t ws = 0; cudaStream_t stream = 0; };
static PlanCache g_plan;

// ---------------------------------------------------------------------------------------------------------------
// I93-V1: row-packed transfers of the Fourier-space half volumes (x index from 0, so a row's useful part is a prefix).
// Row (z, y) moves only its first ext[row] elements: for reconstruct the analytic extent of the sphere the chain reads
// (r2 <= max(max_r2, round_max_r2 - 1)); for symmetrise the input's last nonzero (host scan from the row end) and, on the
// way back, max(input extent, the symmetrisation sphere r2 <= rmax2), outside which the output equals the (zero) input.
// The device arrays are zero-filled first, so every element a kernel reads holds the stock value; bytes are copied,
// never converted. RELION_I93_VOLPACK: 1 (default) packed, 0 stock full copies, 2 check (packed on copies, then the
// stock path; outputs compared bitwise, counters printed at exit).
int volpackMode()
{
	static const int m = [] { const char *e = std::getenv("RELION_I93_VOLPACK"); return (e != nullptr && *e) ? std::atoi(e) : 1; }();
	return m;
}

struct VolpackStats
{
	unsigned long long calls[2] = {0, 0}, full_bytes = 0, moved_bytes = 0, checks = 0, check_bad = 0;
	bool announced = false;
	~VolpackStats()
	{
		if (calls[0] + calls[1] == 0) return;
		const char *r = std::getenv("OMPI_COMM_WORLD_RANK");
		std::fprintf(stderr, "I93_VOLPACK rank=%s mode=%d symmetrise_calls=%llu reconstruct_calls=%llu bytes_full=%llu bytes_moved=%llu (%.1f%%)"
		             " checks=%llu mismatching=%llu\n", r ? r : "-", volpackMode(), calls[0], calls[1], full_bytes, moved_bytes,
		             full_bytes ? 100. * (double)moved_bytes / (double)full_bytes : 0., checks, check_bad);
	}
};
static VolpackStats g_vp;

static void announceVolpack()
{
	if (g_vp.announced) return;
	g_vp.announced = true;
	const char *r = std::getenv("OMPI_COMM_WORLD_RANK");
	std::fprintf(stderr, "I93_VOLPACK rank=%s mode=%d: row-packed volume transfers for GPU symmetrise/reconstruct%s [opt-out: RELION_I93_VOLPACK=0]\n",
	             r ? r : "-", volpackMode(), volpackMode() == 2 ? " (check: packed vs stock, bitwise)" : "");
}

// exact floor(sqrt(v)) for v >= 0
static long isqrtl(long v)
{
	long s = (long)std::sqrt((double)v);
	while (s > 0 && s * s > v) s--;
	while ((s + 1) * (s + 1) <= v) s++;
	return s;
}

// Extent of every row of a (bz, by, bx) array with logical origins (bz0, by0, x from 0): elements with
// x^2 + y^2 + z^2 <= r2max, as a prefix length, capped at bx.
static void sphereExtents(std::vector<int> &ext, int bz, int by, int bx, long bz0, long by0, long r2max)
{
	ext.assign((size_t)bz * by, 0);
	for (int k = 0; k < bz; k++)
		for (int i = 0; i < by; i++)
		{
			const long z = k + bz0, y = i + by0, v = r2max - z * z - y * y;
			ext[(size_t)k * by + i] = (v < 0) ? 0 : (int)std::min<long>(bx, isqrtl(v) + 1);
		}
}

static unsigned volpackThreads() { const unsigned h = std::thread::hardware_concurrency(); return std::max(1u, std::min(8u, h ? h : 1u)); }

template <class F> static void parRows(long nrows, F f)
{
	const unsigned nt = volpackThreads();
	if (nt <= 1 || nrows < 64) { f(0L, nrows); return; }
	std::vector<std::thread> th;
	for (unsigned t = 0; t < nt; t++)
		th.emplace_back([&, t] { f(nrows * t / nt, nrows * (t + 1) / nt); });
	for (auto &x : th) x.join();
}

// element offsets (prefix sums of ext), nrows + 1 entries
static long rowOffsets(const std::vector<int> &ext, std::vector<long> &off)
{
	off.resize(ext.size() + 1);
	off[0] = 0;
	for (size_t r = 0; r < ext.size(); r++) off[r + 1] = off[r] + ext[r];
	return off.back();
}

// Host side: pack the row prefixes of `src` (rows of rowlen elements of wpe 8-byte words) into dst
static void hostPack(unsigned long long *dst, const unsigned long long *src, const std::vector<long> &off, long rowlen, int wpe)
{
	const long nrows = (long)off.size() - 1;
	parRows(nrows, [&](long a, long b) {
		for (long r = a; r < b; r++)
			std::memcpy(dst + off[r] * wpe, src + r * rowlen * wpe, (size_t)(off[r + 1] - off[r]) * wpe * 8);
	});
}
static void hostUnpack(unsigned long long *dst, const unsigned long long *src, const std::vector<long> &off, long rowlen, int wpe)
{
	const long nrows = (long)off.size() - 1;
	parRows(nrows, [&](long a, long b) {
		for (long r = a; r < b; r++)
			std::memcpy(dst + r * rowlen * wpe, src + off[r] * wpe, (size_t)(off[r + 1] - off[r]) * wpe * 8);
	});
}

// Device side: one block per row (grid-stride over rows), words copied between the row prefix and the packed range
__global__ void k_unpack_rows(unsigned long long *__restrict__ dst, const unsigned long long *__restrict__ src,
                              const long *__restrict__ off, long nrows, long rowlen, int wpe)
{
	for (long r = blockIdx.x; r < nrows; r += gridDim.x)
	{
		const long a = off[r] * wpe, n = (off[r + 1] - off[r]) * wpe;
		for (long i = threadIdx.x; i < n; i += blockDim.x) dst[r * rowlen * wpe + i] = src[a + i];
	}
}
__global__ void k_pack_rows(unsigned long long *__restrict__ dst, const unsigned long long *__restrict__ src,
                            const long *__restrict__ off, long nrows, long rowlen, int wpe)
{
	for (long r = blockIdx.x; r < nrows; r += gridDim.x)
	{
		const long a = off[r] * wpe, n = (off[r + 1] - off[r]) * wpe;
		for (long i = threadIdx.x; i < n; i += blockDim.x) dst[a + i] = src[r * rowlen * wpe + i];
	}
}

// Persistent pageable host staging (pages stay touched between calls). Host cost: at most 12 B per BP voxel (about half
// the packed data + weight); released after a call when larger than RELION_I93_VOLPACK_KEEPMB (default 1024 MB).
static std::vector<unsigned long long> g_stage;
static unsigned long long *stage(size_t words) { if (g_stage.size() < words) g_stage.resize(words + words / 8); return g_stage.data(); }
static void stageTrim()
{
	static const size_t keep = [] { const char *e = std::getenv("RELION_I93_VOLPACK_KEEPMB"); return (size_t)((e != nullptr && *e) ? std::atol(e) : 1024) << 20; }();
	if (g_stage.size() * sizeof(unsigned long long) > keep) std::vector<unsigned long long>().swap(g_stage);
}

// Upload data (double2) + weight (double) rows packed by `off`; d_off receives the offsets; d_pk is a device scratch of
// at least 3 * off.back() words. The destination arrays are zero-filled first.
static cudaError_t packedUpload(double2 *d_data, double *d_w, const MultidimArray<Complex> &data, const MultidimArray<RFLOAT> &weight,
                                const std::vector<long> &off, long *d_off, unsigned long long *d_pk, cudaStream_t st)
{
	const long nrows = (long)off.size() - 1, bx = XSIZE(data), nb = MULTIDIM_SIZE(data), ne = off.back();
	unsigned long long *h = stage((size_t)3 * ne);
	hostPack(h, (const unsigned long long *)MULTIDIM_ARRAY(data), off, bx, 2);
	hostPack(h + 2 * ne, (const unsigned long long *)MULTIDIM_ARRAY(weight), off, bx, 1);
	cudaError_t e;
	if ((e = cudaMemsetAsync(d_data, 0, nb * sizeof(double2), st)) != cudaSuccess) return e;
	if ((e = cudaMemsetAsync(d_w, 0, nb * sizeof(double), st)) != cudaSuccess) return e;
	if ((e = cudaMemcpyAsync(d_off, off.data(), off.size() * sizeof(long), cudaMemcpyHostToDevice, st)) != cudaSuccess) return e;
	if ((e = cudaMemcpyAsync(d_pk, h, (size_t)3 * ne * 8, cudaMemcpyHostToDevice, st)) != cudaSuccess) return e;
	const int g = (int)std::min<long>(nrows, 65535);
	k_unpack_rows<<<g, 128, 0, st>>>((unsigned long long *)d_data, d_pk, d_off, nrows, bx, 2);
	k_unpack_rows<<<g, 128, 0, st>>>((unsigned long long *)d_w, d_pk + 2 * ne, d_off, nrows, bx, 1);
	g_vp.full_bytes += (unsigned long long)nb * 24; g_vp.moved_bytes += (unsigned long long)ne * 24;
	return cudaGetLastError();
}

// Download data + weight rows packed by `off` (d_off already holds them) into the host arrays; elements beyond each
// row's extent are left untouched (the caller guarantees they are zero on both sides).
static cudaError_t packedDownload(MultidimArray<Complex> &data, MultidimArray<RFLOAT> &weight, const double2 *d_data, const double *d_w,
                                  const std::vector<long> &off, const long *d_off, unsigned long long *d_pk, cudaStream_t st)
{
	const long nrows = (long)off.size() - 1, bx = XSIZE(data), nb = MULTIDIM_SIZE(data), ne = off.back();
	const int g = (int)std::min<long>(nrows, 65535);
	k_pack_rows<<<g, 128, 0, st>>>(d_pk, (const unsigned long long *)d_data, d_off, nrows, bx, 2);
	k_pack_rows<<<g, 128, 0, st>>>(d_pk + 2 * ne, (const unsigned long long *)d_w, d_off, nrows, bx, 1);
	cudaError_t e;
	if ((e = cudaGetLastError()) != cudaSuccess) return e;
	unsigned long long *h = stage((size_t)3 * ne);
	if ((e = cudaMemcpyAsync(h, d_pk, (size_t)3 * ne * 8, cudaMemcpyDeviceToHost, st)) != cudaSuccess) return e;
	if ((e = cudaStreamSynchronize(st)) != cudaSuccess) return e;
	hostUnpack((unsigned long long *)MULTIDIM_ARRAY(data), h, off, bx, 2);
	hostUnpack((unsigned long long *)MULTIDIM_ARRAY(weight), h + 2 * ne, off, bx, 1);
	g_vp.full_bytes += (unsigned long long)nb * 24; g_vp.moved_bytes += (unsigned long long)ne * 24;
	return cudaSuccess;
}

static bool sameBytes(const void *a, const void *b, size_t n) { return std::memcmp(a, b, n) == 0; }

static bool reconstructImpl(const MultidimArray<Complex> &data, const MultidimArray<RFLOAT> &weight,
                            const MultidimArray<RFLOAT> &tau2, const ReconParams &rp,
                            MultidimArray<RFLOAT> &vol_out, double *gpu_ms, bool packed)
{
#ifdef RELION_SINGLE_PRECISION
	return false;
#else
	if (g_device < 0 || rp.ref_dim != 3) return false;
	if (rp.interpolator != 0 && rp.interpolator != 1) return false;          // NEAREST_NEIGHBOUR / TRILINEAR only
	if (ZSIZE(data) != ZSIZE(weight) || YSIZE(data) != YSIZE(weight) || XSIZE(data) != XSIZE(weight) ||
	    STARTINGX(data) != STARTINGX(weight) || STARTINGY(data) != STARTINGY(weight) || STARTINGZ(data) != STARTINGZ(weight))
		return false;
	if (rp.r_max < 1 || (rp.do_map && XSIZE(tau2) < 1) || NSIZE(data) != 1) return false;

	const auto t0 = std::chrono::steady_clock::now();
	bool ok = true;
	const bool tm = i49t::reg().enabled;
	auto tp = t0;
	auto phase = [&](const char *name, cudaStream_t st) {
		if (!tm) return;
		cudaStreamSynchronize(st);
		auto now = std::chrono::steady_clock::now();
		i49t::reg().add(name, std::chrono::duration<double>(now - tp).count());
		tp = now;
	};
	const long R = ROUND(rp.r_max * rp.padding_factor);
	DevParams p;
	p.bz = (int)ZSIZE(data); p.by = (int)YSIZE(data); p.bx = (int)XSIZE(data);
	p.bz0 = STARTINGZ(data); p.by0 = STARTINGY(data); p.bx0 = STARTINGX(data);
	p.max_r2 = (int)(R * R);
	p.round_max_r2 = ROUND(rp.r_max * rp.padding_factor * rp.r_max * rp.padding_factor);
	p.r_max = rp.r_max; p.minres_map = rp.minres_map; p.tau2_n = (int)XSIZE(tau2);
	p.pad = rp.padding_factor;
	p.oversampling_correction = rp.padding_factor * rp.padding_factor * rp.padding_factor;
	p.tau2_fudge = rp.tau2_fudge; p.do_map = rp.do_map;
	int N = ROUND(rp.padding_factor * rp.ori_size); N += N % 2;
	p.N = N; p.Nh = N / 2 + 1;
	// every decentred element must exist in the BP array (CPU: A3D_ELEM without bounds checks)
	if (p.bz0 > -R || p.bz0 + p.bz - 1 < R || p.by0 > -R || p.by0 + p.by - 1 < R || p.bx0 > 0 || p.bx0 + p.bx - 1 < R) return false;
	if (R > N / 2) return false;

	MaskParams m;
	m.N = N; m.ori = rp.ori_size;
	m.firstN = FIRST_XMIPP_INDEX(N); m.firstO = FIRST_XMIPP_INDEX(rp.ori_size);
	m.normfft = (rp.data_dim == 3) ? p.oversampling_correction : p.oversampling_correction * rp.ori_size;
	m.radius = (double)rp.ori_size / 2.; m.cosine_width = 3.; m.radius_p = m.radius + m.cosine_width;
	m.gc_den = rp.ori_size * rp.padding_factor;
	m.gc_mode = (rp.interpolator == 0 && rp.r_min_nn == 0) ? 1 : 2;

	const long nb = (long)p.bz * p.by * p.bx, nF = (long)N * N * p.Nh, nR = (long)N * N * N;
	const long nV = (long)rp.ori_size * rp.ori_size * rp.ori_size;
	const bool alias = (N == rp.ori_size);
	const int nblk1 = 176, nblk3 = 512;
	double2 *d_data = nullptr, *d_F = nullptr; double *d_w = nullptr, *d_tau2 = nullptr, *d_psum = nullptr, *d_radavg = nullptr;
	double *d_R = nullptr, *d_V = nullptr, *d_bgpart = nullptr, *d_bg = nullptr; int *d_pcnt = nullptr, *d_err = nullptr;
	void *d_ws = nullptr; int h_err = 0; size_t mfree = 0, mtot = 0, need = 0;
	int cur = -1;
	// I93-V1: only the rows' prefixes inside the sphere the chain reads (k_shell_sums: r2 < round_max_r2;
	// k_divide_window: r2 <= max_r2) are uploaded; x must start at 0
	std::vector<int> vp_ext; std::vector<long> vp_off; long *d_off = nullptr; unsigned long long *d_pk = nullptr;
	packed = packed && p.bx0 == 0;
	if (packed)
	{
		sphereExtents(vp_ext, p.bz, p.by, p.bx, p.bz0, p.by0, std::max<long>(p.max_r2, (long)p.round_max_r2 - 1));
		rowOffsets(vp_ext, vp_off);
	}

	I49_CK(cudaGetDevice(&cur));
	if (cur != g_device) I49_CK(cudaSetDevice(g_device));
	if (g_plan.N != N)
	{
		if (g_plan.plan) { cufftDestroy(g_plan.plan); g_plan.plan = 0; g_plan.N = 0; }
		if (!g_plan.stream) I49_CK(cudaStreamCreateWithFlags(&g_plan.stream, cudaStreamNonBlocking));
		I49_CF(cufftCreate(&g_plan.plan));
		I49_CF(cufftSetAutoAllocation(g_plan.plan, 0));
		I49_CF(cufftMakePlan3d(g_plan.plan, N, N, N, CUFFT_Z2D, &g_plan.ws));
		I49_CF(cufftSetStream(g_plan.plan, g_plan.stream));
		g_plan.N = N;
	}
	need = (packed ? (size_t)vp_off.back() * 24 + vp_off.size() * sizeof(long) : 0) + nb * (sizeof(double2) + sizeof(double)) + nF * sizeof(double2) + nR * sizeof(double) + (alias ? 0 : nV * sizeof(double)) + g_plan.ws + ((size_t)64 << 20);
	I49_CK(cudaMemGetInfo(&mfree, &mtot));
	if (mfree < need + ((size_t)256 << 20))
	{
		static int warned = 0;
		if (warned++ < 3) std::fprintf(stderr, "I49: not enough device memory (free %zu MB, need %zu MB), CPU reconstruct\n", mfree >> 20, need >> 20);
		ok = false; goto done;
	}
	phase("i49: device set-up, plan, memory check", g_plan.stream);
	{
		cudaStream_t st = g_plan.stream;
		I49_CK(cudaMalloc(&d_data, nb * sizeof(double2)));
		I49_CK(cudaMalloc(&d_w, nb * sizeof(double)));
		I49_CK(cudaMalloc(&d_tau2, std::max((long)XSIZE(tau2), 1L) * sizeof(double)));
		I49_CK(cudaMalloc(&d_psum, (size_t)nblk1 * p.r_max * sizeof(double)));
		I49_CK(cudaMalloc(&d_pcnt, (size_t)nblk1 * p.r_max * sizeof(int)));
		I49_CK(cudaMalloc(&d_radavg, p.r_max * sizeof(double)));
		I49_CK(cudaMalloc(&d_err, sizeof(int)));
		I49_CK(cudaMalloc(&d_F, nF * sizeof(double2)));
		I49_CK(cudaMalloc(&d_R, nR * sizeof(double)));
		if (alias) d_V = d_R; else I49_CK(cudaMalloc(&d_V, nV * sizeof(double)));
		I49_CK(cudaMalloc(&d_bgpart, 2 * nblk3 * sizeof(double)));
		I49_CK(cudaMalloc(&d_bg, sizeof(double)));
		if (g_plan.ws) I49_CK(cudaMalloc(&d_ws, g_plan.ws));
		I49_CF(cufftSetWorkArea(g_plan.plan, d_ws));
		phase("i49: cudaMalloc", st);

		I49_CK(cudaMemsetAsync(d_err, 0, sizeof(int), st));
		if (packed)
		{
			I49_CK(cudaMalloc(&d_off, vp_off.size() * sizeof(long)));
			I49_CK(cudaMalloc(&d_pk, std::max<long>(1, 3 * vp_off.back()) * 8));
			I49_CK(packedUpload(d_data, d_w, data, weight, vp_off, d_off, d_pk, st));
			g_vp.calls[1]++;
		}
		else
		{
			I49_CK(cudaMemcpyAsync(d_data, MULTIDIM_ARRAY(data), nb * sizeof(double2), cudaMemcpyHostToDevice, st));
			I49_CK(cudaMemcpyAsync(d_w, MULTIDIM_ARRAY(weight), nb * sizeof(double), cudaMemcpyHostToDevice, st));
		}
		if (XSIZE(tau2) > 0) I49_CK(cudaMemcpyAsync(d_tau2, MULTIDIM_ARRAY(tau2), XSIZE(tau2) * sizeof(double), cudaMemcpyHostToDevice, st));

		phase("i49: H2D (data, weight, tau2)", st);
		const size_t shm = (size_t)HIST_WARPS * p.r_max * (sizeof(double) + sizeof(int));
		if (shm > 48 * 1024) { ok = false; goto done; }
		k_shell_sums<<<nblk1, HIST_WARPS * 32, shm, st>>>(p, d_w, d_tau2, d_psum, d_pcnt, d_err);
		k_shell_final<<<(p.r_max + 127) / 128, 128, 0, st>>>(nblk1, p.r_max, d_psum, d_pcnt, d_radavg, d_err);
		k_divide_window<<<1024, 256, 0, st>>>(p, d_data, d_w, d_tau2, d_radavg, d_F, d_err);
		I49_CK(cudaGetLastError());
		I49_CF(cufftExecZ2D(g_plan.plan, (cufftDoubleComplex *)d_F, (cufftDoubleReal *)d_R));
		k_window_norm_bg<<<nblk3, RED_THREADS, 0, st>>>(m, d_R, d_V, d_bgpart);
		k_bg_final<<<1, 32, 0, st>>>(nblk3, d_bgpart, d_bg);
		k_mask_grid<<<1024, 256, 0, st>>>(m, d_bg, d_V);
		I49_CK(cudaGetLastError());
		I49_CK(cudaMemcpyAsync(&h_err, d_err, sizeof(int), cudaMemcpyDeviceToHost, st));
		I49_CK(cudaStreamSynchronize(st));
		phase("i49: kernels + Z2D", st);
		if (h_err != 0)
		{
			static int warned = 0;
			if (warned++ < 3) std::fprintf(stderr, "I49: device chain flagged error %d, CPU reconstruct\n", h_err);
			ok = false; goto done;
		}
		vol_out.reshape(rp.ori_size, rp.ori_size, rp.ori_size);
		vol_out.setXmippOrigin();
		I49_CK(cudaMemcpyAsync(MULTIDIM_ARRAY(vol_out), d_V, nV * sizeof(double), cudaMemcpyDeviceToHost, st));
		I49_CK(cudaStreamSynchronize(st));
		phase("i49: D2H (map)", st);
	}
done:
	if (packed) stageTrim();
	if (d_off) cudaFree(d_off);
	if (d_pk) cudaFree(d_pk);
	if (d_data) cudaFree(d_data);
	if (d_w) cudaFree(d_w);
	if (d_tau2) cudaFree(d_tau2);
	if (d_psum) cudaFree(d_psum);
	if (d_pcnt) cudaFree(d_pcnt);
	if (d_radavg) cudaFree(d_radavg);
	if (d_err) cudaFree(d_err);
	if (d_F) cudaFree(d_F);
	if (d_R) cudaFree(d_R);
	if (d_V && !alias) cudaFree(d_V);
	if (d_bgpart) cudaFree(d_bgpart);
	if (d_bg) cudaFree(d_bg);
	if (d_ws) cudaFree(d_ws);
	if (ok) phase("i49: cudaFree", g_plan.stream);
	if (cur >= 0 && cur != g_device) cudaSetDevice(cur);
	if (gpu_ms) *gpu_ms = std::chrono::duration<double, std::milli>(std::chrono::steady_clock::now() - t0).count();
	return ok;
#endif
}


bool reconstructGpu(const MultidimArray<Complex> &data, const MultidimArray<RFLOAT> &weight,
                    const MultidimArray<RFLOAT> &tau2, const ReconParams &rp,
                    MultidimArray<RFLOAT> &vol_out, double *gpu_ms)
{
	const int vm = volpackMode();
	announceVolpack();
	if (vm != 2)
		return reconstructImpl(data, weight, tau2, rp, vol_out, gpu_ms, vm == 1);
	// check: packed into a copy, then the stock path into vol_out; bitwise comparison of the two maps
	MultidimArray<RFLOAT> vp;
	const bool okp = reconstructImpl(data, weight, tau2, rp, vp, nullptr, true);
	const bool ok = reconstructImpl(data, weight, tau2, rp, vol_out, gpu_ms, false);
	if (okp && ok)
	{
		g_vp.checks++;
		const bool same = MULTIDIM_SIZE(vp) == MULTIDIM_SIZE(vol_out) && sameBytes(MULTIDIM_ARRAY(vp), MULTIDIM_ARRAY(vol_out), MULTIDIM_SIZE(vp) * sizeof(RFLOAT));
		if (!same) { g_vp.check_bad++; std::fprintf(stderr, "I93_VOLPACK_CHECK reconstruct MISMATCH (map bytes differ)\n"); }
	}
	return ok;
}

// ---------------------------------------------------------------------------------------------------------------
// I49-S3: point-group symmetrisation (BackProjector::applyPointGroupSymmetry), bitwise identical to the host loop:
// sum = data; for each operator: sum += trilinear(data at R*(x,y,z)) (conjugate if the rotated x < 0); same for
// weight. All arithmetic uses round-to-nearest intrinsics so that nvcc cannot contract to FMA (the host build uses
// -ffp-contract=off).
int symmMode()
{
	static const int m = [] { const char *e = std::getenv("RELION_I49_SYMM"); return (e == nullptr) ? 1 : std::atoi(e); }();
	return m;
}
bool symmEnabled() { return symmMode() > 0; }

__device__ __forceinline__ double lerp_rn(double a, double l, double h) { return __dadd_rn(l, __dmul_rn(__dsub_rn(h, l), a)); }
__device__ __forceinline__ int floor_relion(double x) { return (x == (int)x) ? (int)x : ((x > 0) ? (int)x : (int)(x - 1)); }

__global__ void k_symmetrise(const double2 *__restrict__ data, const double *__restrict__ weight,
                             double2 *__restrict__ sdata, double *__restrict__ sweight,
                             int bz, int by, int bx, long bz0, long by0, int rmax2,
                             const double *__restrict__ R, int nops, int *err)
{
	const long n = (long)bz * by * bx;
	for (long idx = (long)blockIdx.x * blockDim.x + threadIdx.x; idx < n; idx += (long)gridDim.x * blockDim.x)
	{
		int jx = (int)(idx % bx); long t = idx / bx; int iy = (int)(t % by); int kz = (int)(t / by);
		double x = (double)jx, y = (double)(iy + by0), z = (double)(kz + bz0);
		double2 sd = data[idx];
		double sw = weight[idx];
		double r2 = __dadd_rn(__dadd_rn(__dmul_rn(x, x), __dmul_rn(y, y)), __dmul_rn(z, z));
		if (r2 <= (double)rmax2)
		{
			for (int o = 0; o < nops; o++)
			{
				const double *M = R + 9 * o;
				double xp = __dadd_rn(__dadd_rn(__dmul_rn(x, M[0]), __dmul_rn(y, M[1])), __dmul_rn(z, M[2]));
				double yp = __dadd_rn(__dadd_rn(__dmul_rn(x, M[3]), __dmul_rn(y, M[4])), __dmul_rn(z, M[5]));
				double zp = __dadd_rn(__dadd_rn(__dmul_rn(x, M[6]), __dmul_rn(y, M[7])), __dmul_rn(z, M[8]));
				bool neg = false;
				if (xp < 0) { xp = -xp; yp = -yp; zp = -zp; neg = true; }
				int x0 = floor_relion(xp); double fx = __dsub_rn(xp, (double)x0); int x1 = x0 + 1;
				int y0 = floor_relion(yp); double fy = __dsub_rn(yp, (double)y0); y0 -= (int)by0; int y1 = y0 + 1;
				int z0 = floor_relion(zp); double fz = __dsub_rn(zp, (double)z0); z0 -= (int)bz0; int z1 = z0 + 1;
				if (x0 < 0 || y0 < 0 || z0 < 0 || x1 >= bx || y1 >= by || z1 >= bz) { *err = 1; continue; }
				const long b000 = ((long)z0 * by + y0) * bx + x0, b001 = b000 + 1;
				const long b010 = ((long)z0 * by + y1) * bx + x0, b011 = b010 + 1;
				const long b100 = ((long)z1 * by + y0) * bx + x0, b101 = b100 + 1;
				const long b110 = ((long)z1 * by + y1) * bx + x0, b111 = b110 + 1;
				double2 d000 = data[b000], d001 = data[b001], d010 = data[b010], d011 = data[b011];
				double2 d100 = data[b100], d101 = data[b101], d110 = data[b110], d111 = data[b111];
				double rx00 = lerp_rn(fx, d000.x, d001.x), ix00 = lerp_rn(fx, d000.y, d001.y);
				double rx01 = lerp_rn(fx, d100.x, d101.x), ix01 = lerp_rn(fx, d100.y, d101.y);
				double rx10 = lerp_rn(fx, d010.x, d011.x), ix10 = lerp_rn(fx, d010.y, d011.y);
				double rx11 = lerp_rn(fx, d110.x, d111.x), ix11 = lerp_rn(fx, d110.y, d111.y);
				double rxy0 = lerp_rn(fy, rx00, rx10), ixy0 = lerp_rn(fy, ix00, ix10);
				double rxy1 = lerp_rn(fy, rx01, rx11), ixy1 = lerp_rn(fy, ix01, ix11);
				double vr = lerp_rn(fz, rxy0, rxy1), vi = lerp_rn(fz, ixy0, ixy1);
				if (neg) vi = -vi;
				sd.x = __dadd_rn(sd.x, vr); sd.y = __dadd_rn(sd.y, vi);
				double w000 = weight[b000], w001 = weight[b001], w010 = weight[b010], w011 = weight[b011];
				double w100 = weight[b100], w101 = weight[b101], w110 = weight[b110], w111 = weight[b111];
				double wx00 = lerp_rn(fx, w000, w001), wx01 = lerp_rn(fx, w100, w101);
				double wx10 = lerp_rn(fx, w010, w011), wx11 = lerp_rn(fx, w110, w111);
				double wxy0 = lerp_rn(fy, wx00, wx10), wxy1 = lerp_rn(fy, wx01, wx11);
				sw = __dadd_rn(sw, lerp_rn(fz, wxy0, wxy1));
			}
		}
		sdata[idx] = sd;
		sweight[idx] = sw;
	}
}

static bool symmetriseImpl(MultidimArray<Complex> &data, MultidimArray<RFLOAT> &weight, const std::vector<double> &Rs, int rmax2, bool packed)
{
#ifdef RELION_SINGLE_PRECISION
	return false;
#else
	if (g_device < 0 || Rs.empty() || Rs.size() % 9 != 0) return false;
	if (ZSIZE(data) != ZSIZE(weight) || YSIZE(data) != YSIZE(weight) || XSIZE(data) != XSIZE(weight) ||
	    STARTINGX(data) != 0 || STARTINGX(weight) != 0 || STARTINGY(data) != STARTINGY(weight) ||
	    STARTINGZ(data) != STARTINGZ(weight) || NSIZE(data) != 1)
		return false;
	bool ok = true;
	const long nb = MULTIDIM_SIZE(data);
	const int nops = (int)(Rs.size() / 9);
	double2 *d_data = nullptr, *d_sdata = nullptr; double *d_w = nullptr, *d_sw = nullptr, *d_R = nullptr; int *d_err = nullptr;
	int h_err = 0, cur = -1; size_t mfree = 0, mtot = 0;
	// I93-V1: upload each row up to its last nonzero (data or weight); download up to max(that, the sphere r2 <= rmax2)
	std::vector<int> ein, eout; std::vector<long> oin, oout; long *d_off = nullptr; unsigned long long *d_pk = nullptr;
	if (packed)
	{
		const long bz = ZSIZE(data), by = YSIZE(data), bx = XSIZE(data), nrows = bz * by;
		ein.assign(nrows, 0);
		const unsigned long long *hd = (const unsigned long long *)MULTIDIM_ARRAY(data), *hw = (const unsigned long long *)MULTIDIM_ARRAY(weight);
		parRows(nrows, [&](long a, long b) {
			for (long r = a; r < b; r++)
			{
				long x = bx;
				while (x > 0 && hd[(r * bx + x - 1) * 2] == 0ull && hd[(r * bx + x - 1) * 2 + 1] == 0ull && hw[r * bx + x - 1] == 0ull) x--;
				ein[r] = (int)x;
			}
		});
		sphereExtents(eout, (int)bz, (int)by, (int)bx, STARTINGZ(data), STARTINGY(data), rmax2);
		for (long r = 0; r < nrows; r++) eout[r] = std::max(eout[r], ein[r]);
		rowOffsets(ein, oin);
		rowOffsets(eout, oout);
	}
	const size_t need = nb * 2 * (sizeof(double2) + sizeof(double)) + (packed ? (size_t)oout.back() * 24 + 2 * oout.size() * sizeof(long) : 0);
	cudaStream_t st = 0;
	I49_CK(cudaGetDevice(&cur));
	if (cur != g_device) I49_CK(cudaSetDevice(g_device));
	if (!g_plan.stream) I49_CK(cudaStreamCreateWithFlags(&g_plan.stream, cudaStreamNonBlocking));
	st = g_plan.stream;
	I49_CK(cudaMemGetInfo(&mfree, &mtot));
	if (mfree < need + ((size_t)256 << 20)) { ok = false; goto done; }
	I49_CK(cudaMalloc(&d_data, nb * sizeof(double2)));
	I49_CK(cudaMalloc(&d_sdata, nb * sizeof(double2)));
	I49_CK(cudaMalloc(&d_w, nb * sizeof(double)));
	I49_CK(cudaMalloc(&d_sw, nb * sizeof(double)));
	I49_CK(cudaMalloc(&d_R, Rs.size() * sizeof(double)));
	I49_CK(cudaMalloc(&d_err, sizeof(int)));
	I49_CK(cudaMemsetAsync(d_err, 0, sizeof(int), st));
	if (packed)
	{
		I49_CK(cudaMalloc(&d_off, 2 * oout.size() * sizeof(long)));
		I49_CK(cudaMalloc(&d_pk, std::max<long>(1, 3 * oout.back()) * 8));
		I49_CK(packedUpload(d_data, d_w, data, weight, oin, d_off, d_pk, st));
		g_vp.calls[0]++;
	}
	else
	{
		I49_CK(cudaMemcpyAsync(d_data, MULTIDIM_ARRAY(data), nb * sizeof(double2), cudaMemcpyHostToDevice, st));
		I49_CK(cudaMemcpyAsync(d_w, MULTIDIM_ARRAY(weight), nb * sizeof(double), cudaMemcpyHostToDevice, st));
	}
	I49_CK(cudaMemcpyAsync(d_R, Rs.data(), Rs.size() * sizeof(double), cudaMemcpyHostToDevice, st));
	k_symmetrise<<<1024, 256, 0, st>>>(d_data, d_w, d_sdata, d_sw, (int)ZSIZE(data), (int)YSIZE(data), (int)XSIZE(data),
	                                   STARTINGZ(data), STARTINGY(data), rmax2, d_R, nops, d_err);
	I49_CK(cudaGetLastError());
	I49_CK(cudaMemcpyAsync(&h_err, d_err, sizeof(int), cudaMemcpyDeviceToHost, st));
	I49_CK(cudaStreamSynchronize(st));
	if (h_err != 0) { ok = false; goto done; }
	if (packed)
	{
		// the second offsets table sits behind the first one in d_off (the upload's table is no longer needed)
		I49_CK(cudaMemcpyAsync(d_off + oout.size(), oout.data(), oout.size() * sizeof(long), cudaMemcpyHostToDevice, st));
		I49_CK(packedDownload(data, weight, d_sdata, d_sw, oout, d_off + oout.size(), d_pk, st));
	}
	else
	{
		I49_CK(cudaMemcpyAsync(MULTIDIM_ARRAY(data), d_sdata, nb * sizeof(double2), cudaMemcpyDeviceToHost, st));
		I49_CK(cudaMemcpyAsync(MULTIDIM_ARRAY(weight), d_sw, nb * sizeof(double), cudaMemcpyDeviceToHost, st));
	}
	I49_CK(cudaStreamSynchronize(st));
done:
	if (packed) stageTrim();
	if (d_off) cudaFree(d_off);
	if (d_pk) cudaFree(d_pk);
	if (d_data) cudaFree(d_data);
	if (d_sdata) cudaFree(d_sdata);
	if (d_w) cudaFree(d_w);
	if (d_sw) cudaFree(d_sw);
	if (d_R) cudaFree(d_R);
	if (d_err) cudaFree(d_err);
	if (cur >= 0 && cur != g_device) cudaSetDevice(cur);
	return ok;
#endif
}

bool symmetriseGpu(MultidimArray<Complex> &data, MultidimArray<RFLOAT> &weight, const std::vector<double> &Rs, int rmax2)
{
	const int vm = volpackMode();
	announceVolpack();
	if (vm != 2)
		return symmetriseImpl(data, weight, Rs, rmax2, vm == 1);
	// check: packed on copies, then the stock path in place; bitwise comparison of data and weight
	MultidimArray<Complex> cd(data);     // copies keep shape and logical origins
	MultidimArray<RFLOAT> cw(weight);
	const bool okp = symmetriseImpl(cd, cw, Rs, rmax2, true);
	const bool ok = symmetriseImpl(data, weight, Rs, rmax2, false);
	if (okp && ok)
	{
		g_vp.checks++;
		const bool same = sameBytes(MULTIDIM_ARRAY(cd), MULTIDIM_ARRAY(data), MULTIDIM_SIZE(data) * sizeof(Complex)) &&
		                  sameBytes(MULTIDIM_ARRAY(cw), MULTIDIM_ARRAY(weight), MULTIDIM_SIZE(weight) * sizeof(RFLOAT));
		if (!same) { g_vp.check_bad++; std::fprintf(stderr, "I93_VOLPACK_CHECK symmetrise MISMATCH (data/weight bytes differ)\n"); }
	}
	else if (okp != ok)
		std::fprintf(stderr, "I93_VOLPACK_CHECK symmetrise served by one path only (packed %d, stock %d)\n", (int)okp, (int)ok);
	return ok;
}

// I93-V1b: RELION_I93_FAUXPACK 0 = full copy, 1 = packed (default), 2 = packed into a copy + full copy, compared bitwise
static int fauxMode()
{
	static const int m = [] { const char *e = std::getenv("RELION_I93_FAUXPACK"); return (e != nullptr && *e) ? std::atoi(e) : 1; }();
	return m;
}
struct FauxStats
{
	unsigned long long calls = 0, full_bytes = 0, moved_bytes = 0, checks = 0, check_bad = 0;
	bool announced = false;
	~FauxStats()
	{
		if (calls == 0) return;
		const char *r = std::getenv("OMPI_COMM_WORLD_RANK");
		std::fprintf(stderr, "I93_FAUXPACK rank=%s mode=%d calls=%llu bytes_full=%llu bytes_moved=%llu (%.1f%%) checks=%llu mismatching=%llu\n",
		             r ? r : "-", fauxMode(), calls, full_bytes, moved_bytes, full_bytes ? 100. * (double)moved_bytes / (double)full_bytes : 0.,
		             checks, check_bad);
	}
};
static FauxStats g_fx;

static bool fauxPacked(unsigned long long *host, const unsigned long long *d_data, int bz, int by, int bx, long max_r2,
                       cudaStream_t st)
{
	std::vector<int> ext;
	sphereExtents(ext, bz, by, bx, -(long)(by / 2), -(long)(by / 2), max_r2);
	std::vector<long> off;
	const long ne = rowOffsets(ext, off), nrows = (long)bz * by;
	long *d_off = nullptr;
	unsigned long long *d_pk = nullptr;
	if (cudaMalloc(&d_off, off.size() * sizeof(long)) != cudaSuccess ||
	    cudaMalloc(&d_pk, std::max<long>(ne, 1) * 2 * sizeof(unsigned long long)) != cudaSuccess)
	{
		cudaGetLastError();
		if (d_off) cudaFree(d_off);
		return false;
	}
	bool ok = cudaMemcpyAsync(d_off, off.data(), off.size() * sizeof(long), cudaMemcpyHostToDevice, st) == cudaSuccess;
	const int g = (int)std::min<long>(nrows, 65535);
	if (ok)
	{
		k_pack_rows<<<g, 128, 0, st>>>(d_pk, d_data, d_off, nrows, bx, 2);
		ok = cudaGetLastError() == cudaSuccess;
	}
	unsigned long long *h = ok ? stage((size_t)2 * ne) : nullptr;
	ok = ok && cudaMemcpyAsync(h, d_pk, (size_t)2 * ne * 8, cudaMemcpyDeviceToHost, st) == cudaSuccess;
	ok = ok && cudaStreamSynchronize(st) == cudaSuccess;
	cudaFree(d_pk);
	cudaFree(d_off);
	if (!ok)
	{
		cudaGetLastError();
		return false;
	}
	parRows(nrows, [&](long a, long b) {
		for (long r = a; r < b; r++)
		{
			const long n = off[r + 1] - off[r];
			std::memcpy(host + r * bx * 2, h + off[r] * 2, (size_t)n * 16);
			std::memset(host + (r * bx + n) * 2, 0, (size_t)(bx - n) * 16);
		}
	});
	g_fx.full_bytes += (unsigned long long)nrows * bx * 16; g_fx.moved_bytes += (unsigned long long)ne * 16;
	return true;
}

bool fauxDownload(Complex *host, const void *d_data, int bz, int by, int bx, long max_r2)
{
	const int vm = fauxMode();
	if (vm <= 0 || sizeof(Complex) != 16 || bz != by || bz <= 0 || bx <= 0)
		return false;
	if (!g_fx.announced)
	{
		g_fx.announced = true;
		const char *r = std::getenv("OMPI_COMM_WORLD_RANK");
		std::fprintf(stderr, "I93_FAUXPACK rank=%s mode=%d: row-packed download of the projector Fourier map%s [opt-out: RELION_I93_FAUXPACK=0]\n",
		             r ? r : "-", vm, vm == 2 ? " (check: packed vs full, bitwise)" : "");
	}
	cudaStream_t st = cudaStreamPerThread;
	if (cudaStreamSynchronize(st) != cudaSuccess) { cudaGetLastError(); return false; }
	const size_t nb = (size_t)bz * by * bx;
	if (vm == 1)
	{
		const bool ok = fauxPacked((unsigned long long *)host, (const unsigned long long *)d_data, bz, by, bx, max_r2, st);
		if (ok) g_fx.calls++;
		stageTrim();
		return ok;
	}
	// check: packed into a copy, then the stock full copy into the destination; bitwise comparison
	std::vector<Complex> cp(nb);
	const bool okp = fauxPacked((unsigned long long *)cp.data(), (const unsigned long long *)d_data, bz, by, bx, max_r2, st);
	if (cudaMemcpy(host, d_data, nb * sizeof(Complex), cudaMemcpyDeviceToHost) != cudaSuccess)
	{
		cudaGetLastError();
		REPORT_ERROR("I93_FAUXPACK: full download of the projector map failed");
	}
	g_fx.calls++;
	if (okp)
	{
		g_fx.checks++;
		if (!sameBytes(cp.data(), host, nb * sizeof(Complex)))
		{
			g_fx.check_bad++;
			std::fprintf(stderr, "I93_FAUXPACK_CHECK projector map MISMATCH (bytes differ)\n");
		}
	}
	stageTrim();
	return true;
}

void reportCheck(const MultidimArray<RFLOAT> &gpu, const MultidimArray<RFLOAT> &cpu,
                 const ReconParams &p, double gpu_ms, double cpu_ms)
{
	double maxd = 0., maxc = 0., ss = 0.;
	bool shape = (MULTIDIM_SIZE(gpu) == MULTIDIM_SIZE(cpu)) && STARTINGX(gpu) == STARTINGX(cpu) && STARTINGZ(gpu) == STARTINGZ(cpu);
	if (shape)
		for (long n = 0; n < MULTIDIM_SIZE(cpu); n++)
		{
			double d = std::fabs(MULTIDIM_ARRAY(gpu)[n] - MULTIDIM_ARRAY(cpu)[n]);
			maxd = std::max(maxd, d); maxc = std::max(maxc, std::fabs(MULTIDIM_ARRAY(cpu)[n])); ss += d * d;
		}
	const char *r = std::getenv("OMPI_COMM_WORLD_RANK");
	std::fprintf(stderr, "I49_CHECK rank=%s ori=%d r_max=%d do_map=%d shape_ok=%d gpu_ms=%.1f cpu_ms=%.1f max_abs_diff=%.3e max_abs_cpu=%.3e rel=%.3e rms_diff=%.3e\n",
	             r ? r : "-", p.ori_size, p.r_max, (int)p.do_map, (int)shape, gpu_ms, cpu_ms, maxd, maxc,
	             maxc > 0 ? maxd / maxc : 0., shape ? std::sqrt(ss / MULTIDIM_SIZE(cpu)) : -1.);
}

} // namespace i49
