#ifndef A2_BATCH_CUH_
#define A2_BATCH_CUH_
// A2 slice 1: opt-in batched global coarse scoring (RELION_A2_BATCH=B, default 0 = off).
//
// For a block of B particles handed to one thread, the coarse (ipass 0) diff2 of all members that share the
// same orientation set (count + device hash of the Euler buffer), translation count and pixel table is
// computed as
//     diff2_b(o,t) = seed_b + R_b(o) + I_b(t) - 2 X_b(o,t)
//     X = RHS^T Proj   (FP32 SGEMM, K = 2P, N = T*B; RHS column b*T+t = f_b[p] * img_t_b[p][t])
//     R = W^T Q        (FP32 SGEMM, K = P; W[b][p] = f_b[p]^2, Q[o][p] = |proj_o(p)|^2)
//     I_b(t) = sum_p |img_t_b[p][t]|^2
// with img_t/f from the production prep kernel (d2c_tiled::prepare, direct form) and proj_o(p) from the production
// projection device function (d2c_tiled::project3D_bf_deferred), i.e. the same factors the v3 kernel multiplies.
// Entries whose expanded-form rounding bound lets them compete with the per-(particle, class) minimum are then
// rescored with the direct form (rescore_select_kernel / rescore_kernel). The projection matrix [Proj | Q] is built
// once per (device bundle = expectation, class, P/pixel table, O, Euler hash), shared by the rank's threads behind
// a mutex, and released explicitly at the end of the expectation. Every failure path falls back to the production
// v3 kernel.
// Prototype and numerics: wp/A3-gemm-screen tests/a3_gemm_screen.cu (layout 0).
//
// Compiled only when CMake enabled it (RELION_A2_BATCH_ENABLED: cuBLAS found, CUDA >= 11.1 for
// cublasSetWorkspace, single-precision accelerated code: the SGEMMs are CUDA_R_32F). Otherwise A2_COMPILED is 0,
// batchSize() is 0 and the task block size stays 1.
#include <cuda_runtime.h>
#if defined(RELION_A2_BATCH_ENABLED) && !defined(ACC_DOUBLE_PRECISION) && defined(CUDART_VERSION) && CUDART_VERSION >= 11010
#define A2_COMPILED 1
#else
#define A2_COMPILED 0
#endif

#include <atomic>
#include <cstdio>
#include <cstdlib>

namespace a2 {

inline int envInt(const char *name, int dflt)
{
	const char *s = getenv(name);
	return (s && *s) ? atoi(s) : dflt;
}
inline double envDouble(const char *name, double dflt)
{
	const char *s = getenv(name);
	return (s && *s) ? atof(s) : dflt;
}
#if A2_COMPILED
inline int batchSize()   { static const int v = envInt("RELION_A2_BATCH", 8); return v; }
#else
inline int batchSize()   { return 0; }
#endif
inline int minGroup()    { static const int v = envInt("RELION_A2_MIN_GROUP", 2); return v; }
inline size_t keepFreeBytes() { static const size_t v = (size_t)envInt("RELION_A2_KEEP_FREE_MB", 1024) * (size_t)1048576; return v; }
// Headroom that staging one more block member must leave free in the allocator (admission control).
inline size_t stageKeepFreeBytes() { static const size_t v = (size_t)envInt("RELION_A2_STAGE_KEEP_FREE_MB", 256) * (size_t)1048576; return v; }
inline int verbose()     { static const int v = envInt("RELION_A2_VERBOSE", 0); return v; }
// Exact direct-form rescoring of ill-conditioned expanded-form entries (1 = on, default; 0 = off, diagnostics only)
inline int rescoreOn()   { static const int v = envInt("RELION_A2_RESCORE", 1); return v; }
// Extra window (diff2 units) added to the rescoring criterion; 0 = only entries that the rounding bound lets compete.
inline float rescoreWindow() { static const float v = (float)envDouble("RELION_A2_RESCORE_WINDOW", 0.0); return v; }
// Per-member capacity of the rescoring list; beyond it, the member's whole class slice is rescored (direct form).
inline int rescoreCap()  { static const int v = envInt("RELION_A2_RESCORE_CAP", 16384); return v > 0 ? v : 16384; }
// Orientations per projection-build launch (1D grid; tests use small values to exercise the chunking)
inline int projChunk()   { static const int v = envInt("RELION_A2_PROJ_CHUNK", 16384); return v > 0 ? v : 16384; }

// Process-wide counters (printed at exit when batching was enabled). Every particle that reaches the CUDA thread
// loop while B > 1 is counted exactly once in particles_{batched, v3_in_block, full_fallback, singleton_v3}.
struct Stats
{
	std::atomic<unsigned long long> particles_batched{0}, particles_v3_in_block{0}, particles_full_fallback{0}, particles_singleton_v3{0};
	std::atomic<unsigned long long> groups{0}, gemm_calls{0}, blocks{0}, subblocks{0}, admission_splits{0};
	std::atomic<unsigned long long> fb_mismatch{0}, fb_small_group{0}, fb_no_proj{0}, fb_workspace{0}, fb_cublas{0}, fb_ineligible{0}, fb_geometry{0};
	std::atomic<unsigned long long> proj_builds{0}, proj_bytes{0}, proj_build_us{0}, proj_alloc_fail{0};
	std::atomic<unsigned long long> class_slices_gemm{0}, class_slices_v3{0}, members_multiclass{0}, members_total{0};
	std::atomic<unsigned long long> rescore_entries_total{0}, rescore_entries{0}, rescore_overflow{0}, rescore_negative{0};
	~Stats()
	{
		if (batchSize() <= 1) return;
		std::fprintf(stderr, "A2_STATS B=%d blocks=%llu subblocks=%llu admission_splits=%llu particles_batched=%llu particles_v3_in_block=%llu "
				"particles_full_fallback=%llu particles_singleton_v3=%llu particles_total=%llu "
				"groups=%llu gemm_calls=%llu fallback{mismatch=%llu small_group=%llu no_proj=%llu workspace=%llu cublas=%llu ineligible=%llu geometry=%llu} "
				"proj_builds=%llu proj_bytes_total=%llu proj_build_ms_total=%.3f proj_alloc_fail=%llu "
				"class_slices{gemm=%llu v3=%llu} members{total=%llu multiclass=%llu} "
				"rescore{entries_scored_by_gemm=%llu rescored=%llu fraction=%.3g overflow_members=%llu negative=%llu}\n",
				batchSize(), (unsigned long long)blocks, (unsigned long long)subblocks, (unsigned long long)admission_splits,
				(unsigned long long)particles_batched, (unsigned long long)particles_v3_in_block,
				(unsigned long long)particles_full_fallback, (unsigned long long)particles_singleton_v3,
				(unsigned long long)(particles_batched + particles_v3_in_block + particles_full_fallback + particles_singleton_v3),
				(unsigned long long)groups, (unsigned long long)gemm_calls,
				(unsigned long long)fb_mismatch, (unsigned long long)fb_small_group, (unsigned long long)fb_no_proj,
				(unsigned long long)fb_workspace, (unsigned long long)fb_cublas, (unsigned long long)fb_ineligible, (unsigned long long)fb_geometry,
				(unsigned long long)proj_builds, (unsigned long long)proj_bytes, proj_build_us * 1e-3, (unsigned long long)proj_alloc_fail,
				(unsigned long long)class_slices_gemm, (unsigned long long)class_slices_v3,
				(unsigned long long)members_total, (unsigned long long)members_multiclass,
				(unsigned long long)rescore_entries_total, (unsigned long long)rescore_entries,
				rescore_entries_total ? (double)rescore_entries / (double)rescore_entries_total : 0.0,
				(unsigned long long)rescore_overflow, (unsigned long long)rescore_negative);
	}
};
inline Stats &stats() { static Stats s; return s; }

inline void logOnce(std::atomic<int> &flag, const char *msg)
{
	int expected = 0;
	if (flag.compare_exchange_strong(expected, 1))
		std::fprintf(stderr, "A2: %s\n", msg);
}

} // namespace a2

#if A2_COMPILED
#include <cublas_v2.h>
#include <mutex>
#include <vector>
#include <memory>
#include <climits>
#include "src/acc/cuda/cuda_kernels/diff2_coarse_tiled.cuh"
#include "src/acc/cuda/custom_allocator.cuh"

namespace a2 {

// ---------------------------------------------------------------- kernels
__device__ __forceinline__ unsigned long long splitmix64(unsigned long long x)
{
	x += 0x9e3779b97f4a7c15ull;
	x = (x ^ (x >> 30)) * 0xbf58476d1ce4e5b9ull;
	x = (x ^ (x >> 27)) * 0x94d049bb133111ebull;
	return x ^ (x >> 31);
}

// Order-independent 64-bit hash of a float buffer (sum of per-element mixes, exact integer arithmetic).
__global__ void hash_kernel(const XFLOAT *__restrict__ v, size_t n, unsigned long long *__restrict__ out)
{
	unsigned long long h = 0;
	for (size_t i = (size_t)blockIdx.x * blockDim.x + threadIdx.x; i < n; i += (size_t)gridDim.x * blockDim.x)
		h += splitmix64((((unsigned long long)i) << 32) ^ (unsigned long long)__float_as_uint(v[i]));
	for (int off = 16; off > 0; off >>= 1)
		h += __shfl_down_sync(0xffffffff, h, off);
	if ((threadIdx.x & 31) == 0)
		atomicAdd(out, h);
}

// Proj[o][p] = (re, im) exactly as the v3 kernel's projection (before the fp multiply); Q[o][p] = re^2 + im^2.
// Pixel table identical to d2c_tiled::prep_kernel: x = p % imgX, y = p / imgX (wrapped above maxR).
// 1D grid: block = (orientation o0 + blockIdx.x / pBlocks, pixel chunk blockIdx.x % pBlocks); the launcher splits
// the orientation axis into chunks so neither the grid nor any index exceeds the CUDA limits (O > 65535 supported).
__global__ void build_proj_kernel(AccProjectorKernel pk, const XFLOAT *__restrict__ eulers,
		float2 *__restrict__ proj, XFLOAT *__restrict__ q, long o0, int nO, int P, int pBlocks)
{
	const long ol = (long)blockIdx.x / pBlocks;
	const int p = (int)(blockIdx.x % pBlocks) * blockDim.x + threadIdx.x;
	if (p >= P || ol >= nO) return;
	const long o = o0 + ol;
	int x = p % pk.imgX;
	int y = p / pk.imgX;
	if (y > pk.maxR)
		y -= pk.imgY;
	const XFLOAT *e = eulers + (size_t)o * 9;
	float2 raw; XFLOAT sg;
	d2c_tiled::project3D_bf_deferred(pk, (XFLOAT)x, (XFLOAT)y, e[0], e[1], e[3], e[4], e[6], e[7], raw, sg);
	const float2 v = make_float2(raw.x, sg * raw.y);
	proj[(size_t)o * P + p] = v;
	q[(size_t)o * P + p] = v.x * v.x + v.y * v.y;
}

// RHS column n = b*T + t (column-major, ld = 2P): rows 2p, 2p+1 = f_b[p] * img_t_b[p][t]; W[b][p] = f_b[p]^2.
__global__ void build_rhs_kernel(const float2 *__restrict__ img_t, const XFLOAT *__restrict__ fp, float2 *__restrict__ rhs,
		XFLOAT *__restrict__ w, int T, int P, int b)
{
	const int p = blockIdx.x * blockDim.x + threadIdx.x;
	if (p >= P) return;
	const XFLOAT f = fp[p];
	for (int t = 0; t < T; t++)
	{
		const float2 m = img_t[(size_t)p * T + t];
		rhs[(size_t)(b * T + t) * P + p] = make_float2(f * m.x, f * m.y);
	}
	w[(size_t)b * P + p] = f * f;
}

// I[b*T+t] = sum_p |img_t_b[p][t]|^2 ; one block (256 threads) per t.
__global__ void image_norm_kernel(const float2 *__restrict__ img_t, XFLOAT *__restrict__ inorm, int T, int P, int b)
{
	const int t = blockIdx.x;
	XFLOAT s = 0.f;
	for (int p = threadIdx.x; p < P; p += blockDim.x)
	{
		const float2 m = img_t[(size_t)p * T + t];
		s = fmaf(m.x, m.x, fmaf(m.y, m.y, s));
	}
	__shared__ XFLOAT red[32];
	for (int off = 16; off > 0; off >>= 1) s += __shfl_down_sync(0xffffffff, s, off);
	if ((threadIdx.x & 31) == 0) red[threadIdx.x >> 5] = s;
	__syncthreads();
	if (threadIdx.x < 32)
	{
		s = threadIdx.x < (blockDim.x >> 5) ? red[threadIdx.x] : 0.f;
		for (int off = 16; off > 0; off >>= 1) s += __shfl_down_sync(0xffffffff, s, off);
		if (threadIdx.x == 0) inorm[b * T + t] = s;
	}
}

// Rounding-error bound of one expanded-form entry (unit roundoff u = 2^-24, gamma_n ~ n u), valid for any summation
// order (cuBLAS tiling / split-K, CUBLAS_COMPUTE_32F, TF32 disabled):
//   X  = sum over K = 2P products of the rounded RHS (f*img, +u) and Proj : |dX| <= gamma_{2P+1} sum|.| <= gamma_{2P+1} sqrt(R I)
//   R  = sum over P non-negative products of f^2 (+u) and |proj|^2 (+2u)  : |dR| <= gamma_{P+3} R
//   I  = sum over P non-negative terms                                     : |dI| <= gamma_{P+1} I
//   combine: three roundings on magnitudes <= seed + R + I + 2|X|          : gamma_3 (seed + 2 (R + I))
// With 2|dX| <= 2 gamma sqrt(R I) <= gamma (R + I):
//   |d diff2| <= u [ (2P+1) + (P+3) + (P+1) + 6 ] (R + I) + 3 u seed = u [ (4P + 11)(R + I) + 3 seed ],
// times 1.01 to cover gamma_n = n u / (1 - n u) and R, I being computed rather than exact values.
__device__ __forceinline__ float expandedBound(float R, float I, float seed, int P)
{
	return 1.01f * 5.9604645e-8f * (((float)(4 * P + 11)) * (R + I) + 3.f * seed);
}

// Monotonic float <-> uint mapping for atomicMin on floats of either sign.
__device__ __forceinline__ unsigned int fkey(float f)
{
	unsigned int u = __float_as_uint(f);
	return (u & 0x80000000u) ? ~u : (u | 0x80000000u);
}
__device__ __forceinline__ float funkey(unsigned int k)
{
	return __uint_as_float((k & 0x80000000u) ? (k & 0x7fffffffu) : ~k);
}

// out_b[o*T+t] (holds the seed) += R[o*B+b] + I[b*T+t] - 2 X[o*N + b*T + t]   (X column-major N x O, layout 0).
// No clamping: a negative R + I - 2X (impossible in exact arithmetic) is left in place and always rescored.
// With ubound != NULL also folds min over entries of (value + bound) into ubound[b] (as fkey).
__global__ void combine_kernel(const XFLOAT *__restrict__ X, const XFLOAT *__restrict__ R, const XFLOAT *__restrict__ inorm,
		XFLOAT *__restrict__ out, int O, int T, int B, int b, int P, XFLOAT seed, unsigned int *__restrict__ ubound)
{
	const size_t i = (size_t)blockIdx.x * blockDim.x + threadIdx.x;
	float key = __int_as_float(0x7f800000);   // +inf
	if (i < (size_t)O * T)
	{
		const int o = (int)(i / T), t = (int)(i % T);
		const size_t N = (size_t)T * B;
		const size_t n = (size_t)b * T + t;
		const XFLOAT r = R[(size_t)o * B + b], im = inorm[n];
		const XFLOAT v = out[i] + r + im - 2.f * X[(size_t)o * N + n];
		out[i] = v;
		key = v + expandedBound(r, im, seed, P);
	}
	if (ubound != nullptr)
	{
		for (int off = 16; off > 0; off >>= 1) key = fminf(key, __shfl_down_sync(0xffffffff, key, off));
		if ((threadIdx.x & 31) == 0) atomicMin(&ubound[b], fkey(key));
	}
}

// Select entries that may compete with the minimum: value - bound <= min(value + bound) + window, or value < seed
// (negative expanded remainder, also NaN). cnt[b] counts all selected entries (may exceed cap: then the rescoring
// kernel rescores the whole slice).
__global__ void rescore_select_kernel(const XFLOAT *__restrict__ R, const XFLOAT *__restrict__ inorm, const XFLOAT *__restrict__ out,
		int O, int T, int B, int b, int P, XFLOAT seed, float window, const unsigned int *__restrict__ ubound,
		unsigned int *__restrict__ cnt, unsigned int *__restrict__ list, int cap, unsigned long long *__restrict__ dstats)
{
	const size_t i = (size_t)blockIdx.x * blockDim.x + threadIdx.x;
	if (i >= (size_t)O * T) return;
	const int o = (int)(i / T), t = (int)(i % T);
	const XFLOAT v = out[i];
	const float u = funkey(ubound[b]);
	const bool neg = !(v >= seed);
	if (neg || v - expandedBound(R[(size_t)o * B + b], inorm[(size_t)b * T + t], seed, P) <= u + window)
	{
		const unsigned int k = atomicAdd(&cnt[b], 1u);
		if (k < (unsigned int)cap)
			list[(size_t)b * cap + k] = (unsigned int)i;
		if (neg)
			atomicAdd(&dstats[3], 1ull);
	}
}

// Direct-form rescoring with the v3 kernel's arithmetic per (o,t): out = seed + sum_p (fp*proj - img_t)^2 (re, im).
// One warp per entry; the entry count is read on the device (no host sync). If more entries were selected than fit
// the list, the whole O x T slice is rescored. dstats: [0] entries rescored, [1] overflowing members, [2] entries seen.
__global__ void rescore_kernel(const float2 *__restrict__ proj, const float2 *__restrict__ img_t, const XFLOAT *__restrict__ fp,
		XFLOAT *__restrict__ out, int O, int T, int P, int b, XFLOAT seed, const unsigned int *__restrict__ cnt,
		const unsigned int *__restrict__ list, int cap, unsigned long long *__restrict__ dstats)
{
	const unsigned int c = cnt[b];
	const bool all = c > (unsigned int)cap;
	const size_t n = all ? (size_t)O * T : (size_t)c;
	const int lane = threadIdx.x & 31;
	const size_t warp = ((size_t)blockIdx.x * blockDim.x + threadIdx.x) >> 5;
	const size_t nwarps = ((size_t)gridDim.x * blockDim.x) >> 5;
	if (blockIdx.x == 0 && threadIdx.x == 0)
	{
		atomicAdd(&dstats[0], (unsigned long long)n);
		atomicAdd(&dstats[2], (unsigned long long)O * T);
		if (all) atomicAdd(&dstats[1], 1ull);
	}
	for (size_t k = warp; k < n; k += nwarps)
	{
		const size_t i = all ? k : (size_t)list[(size_t)b * cap + k];
		const int o = (int)(i / T), t = (int)(i % T);
		float acc = 0.f;
		for (int p = lane; p < P; p += 32)
		{
			float2 v = proj[(size_t)o * P + p];
			const XFLOAT f = fp[p];
			v.x *= f;
			v.y *= f;
			const float2 m = img_t[(size_t)p * T + t];
			const XFLOAT dx = v.x - m.x;
			const XFLOAT dy = v.y - m.y;
			acc = fmaf(dx, dx, acc);
			acc = fmaf(dy, dy, acc);
		}
		for (int off = 16; off > 0; off >>= 1) acc += __shfl_down_sync(0xffffffff, acc, off);
		if (lane == 0)
			out[i] = seed + acc;
	}
}

// ---------------------------------------------------------------- device memory from the custom allocator
// RAII slice of the bundle allocator, freed deferred (after the work queued on `stream` completes) through the
// allocator-owned deferFree (event record + publication under the allocator mutex).
struct Workspace
{
	CudaCustomAllocator *allocator = nullptr;
	CudaCustomAllocator::Alloc *a = nullptr;
	cudaStream_t stream = 0;
	bool get(CudaCustomAllocator *al, size_t bytes, size_t keepFree, cudaStream_t st)
	{
		allocator = al; stream = st;
		a = al->tryAlloc(bytes, keepFree);
		return a != nullptr;
	}
	template<class T> T *ptr() { return reinterpret_cast<T *>(a->getPtr()); }
	~Workspace()
	{
		if (a)
			allocator->deferFree(a, stream);
	}
};

// ---------------------------------------------------------------- shared projection matrices (one per class)
struct ProjKey
{
	long O = 0, P = 0, imgX = 0, imgY = 0, maxR = 0;
	unsigned long long hash = 0;
	bool operator==(const ProjKey &k) const
	{ return O == k.O && P == k.P && imgX == k.imgX && imgY == k.imgY && maxR == k.maxR && hash == k.hash; }
};

struct ProjEntry
{
	bool valid = false, failed = false;
	ProjKey key;
	CudaCustomAllocator::Alloc *alloc = nullptr;
	float2 *proj = nullptr;
	XFLOAT *q = nullptr;
	size_t bytes = 0;
	double build_ms = 0;
};

struct BundleCache
{
	std::mutex m;
	std::vector<ProjEntry> e;   // indexed by class
};

// Thread state: cuBLAS handle bound to cudaStreamPerThread, workspace + device counters from the bundle allocator.
struct ThreadState
{
	cublasHandle_t h = nullptr;
	CudaCustomAllocator::Alloc *ws = nullptr;
	CudaCustomAllocator *allocator = nullptr;
	unsigned long long *dstats = nullptr;   // [0] rescored [1] overflow members [2] entries [3] negative
	int device = -1;
	bool failed = false;
};

} // namespace a2

#endif // A2_COMPILED
#endif
