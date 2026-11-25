#ifndef A2_BATCH_CUH_
#define A2_BATCH_CUH_
// A2 slice 1: opt-in batched global coarse scoring (RELION_A2_BATCH=B, default 0 = off).
//
// For a block of B particles handed to one thread, the coarse (ipass 0) diff2 of all members that share the
// same orientation set (count + device hash of the Euler buffer), translation count and pixel table is
// computed as
//     diff2_b(o,t) = seed_b(o,t) + R_b(o) + I_b(t) - 2 X_b(o,t)
//     X = RHS^T Proj   (FP32 SGEMM, K = 2P, N = T*B; RHS column b*T+t = f_b[p] * img_t_b[p][t])
//     R = W^T Q        (FP32 SGEMM, K = P; W[b][p] = f_b[p]^2, Q[o][p] = |proj_o(p)|^2)
//     I_b(t) = sum_p |img_t_b[p][t]|^2
// with img_t/f from the production prep kernel (d2c_tiled::prepare, direct form) and proj_o(p) from the production
// projection device function (d2c_tiled::project3D_bf_deferred), i.e. the same factors the v3 kernel multiplies.
// The projection matrix [Proj | Q] is built once per (device bundle = iteration, class, P/pixel table, O, Euler
// hash), shared by the rank's threads behind a mutex, and lives in the bundle's custom allocator until the bundle
// is destroyed at the end of the expectation. Every failure path falls back to the production v3 kernel.
// Prototype and numerics: wp/A3-gemm-screen tests/a3_gemm_screen.cu (layout 0).
#include <cublas_v2.h>
#include <atomic>
#include <mutex>
#include <vector>
#include <memory>
#include <chrono>
#include <cstdio>
#include <cstdlib>
#include "src/acc/cuda/cuda_kernels/diff2_coarse_tiled.cuh"
#include "src/acc/cuda/custom_allocator.cuh"

namespace a2 {

inline int envInt(const char *name, int dflt)
{
	const char *s = getenv(name);
	return (s && *s) ? atoi(s) : dflt;
}
inline int batchSize()   { static const int v = envInt("RELION_A2_BATCH", 0); return v; }
inline int minGroup()    { static const int v = envInt("RELION_A2_MIN_GROUP", 2); return v; }
inline size_t keepFreeBytes() { static const size_t v = (size_t)envInt("RELION_A2_KEEP_FREE_MB", 1024) * (size_t)1048576; return v; }
inline int verbose()     { static const int v = envInt("RELION_A2_VERBOSE", 0); return v; }

// Process-wide counters (printed at exit when batching was enabled)
struct Stats
{
	std::atomic<unsigned long long> particles_batched{0}, particles_v3_in_block{0}, particles_full_fallback{0};
	std::atomic<unsigned long long> groups{0}, gemm_calls{0}, blocks{0};
	std::atomic<unsigned long long> fb_mismatch{0}, fb_small_group{0}, fb_no_proj{0}, fb_workspace{0}, fb_cublas{0}, fb_ineligible{0};
	std::atomic<unsigned long long> proj_builds{0}, proj_bytes{0}, proj_build_us{0}, proj_alloc_fail{0};
	~Stats()
	{
		if (batchSize() <= 1) return;
		std::fprintf(stderr, "A2_STATS B=%d blocks=%llu particles_batched=%llu particles_v3_in_block=%llu particles_full_fallback=%llu "
				"groups=%llu gemm_calls=%llu fallback{mismatch=%llu small_group=%llu no_proj=%llu workspace=%llu cublas=%llu ineligible=%llu} "
				"proj_builds=%llu proj_bytes_total=%llu proj_build_ms_total=%.3f proj_alloc_fail=%llu\n",
				batchSize(), (unsigned long long)blocks, (unsigned long long)particles_batched, (unsigned long long)particles_v3_in_block,
				(unsigned long long)particles_full_fallback, (unsigned long long)groups, (unsigned long long)gemm_calls,
				(unsigned long long)fb_mismatch, (unsigned long long)fb_small_group, (unsigned long long)fb_no_proj,
				(unsigned long long)fb_workspace, (unsigned long long)fb_cublas, (unsigned long long)fb_ineligible,
				(unsigned long long)proj_builds, (unsigned long long)proj_bytes, proj_build_us * 1e-3, (unsigned long long)proj_alloc_fail);
	}
};
inline Stats &stats() { static Stats s; return s; }

inline void logOnce(std::atomic<int> &flag, const char *msg)
{
	int expected = 0;
	if (flag.compare_exchange_strong(expected, 1))
		std::fprintf(stderr, "A2: %s\n", msg);
}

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
__global__ void build_proj_kernel(AccProjectorKernel pk, const XFLOAT *__restrict__ eulers,
		float2 *__restrict__ proj, XFLOAT *__restrict__ q, int O, int P)
{
	const int p = blockIdx.x * blockDim.x + threadIdx.x;
	const int o = blockIdx.y;
	if (p >= P || o >= O) return;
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

// out_b[o*T+t] (holds the seed) += R[o*B+b] + I[b*T+t] - 2 X[o*N + b*T + t]   (X column-major N x O, layout 0)
__global__ void combine_kernel(const XFLOAT *__restrict__ X, const XFLOAT *__restrict__ R, const XFLOAT *__restrict__ inorm,
		XFLOAT *__restrict__ out, int O, int T, int B, int b)
{
	const size_t i = (size_t)blockIdx.x * blockDim.x + threadIdx.x;
	if (i >= (size_t)O * T) return;
	const int o = (int)(i / T), t = (int)(i % T);
	const size_t N = (size_t)T * B;
	const size_t n = (size_t)b * T + t;
	out[i] = out[i] + R[(size_t)o * B + b] + inorm[n] - 2.f * X[(size_t)o * N + n];
}

// ---------------------------------------------------------------- device memory from the custom allocator
// RAII slice of the bundle allocator, freed deferred (after the work queued on `stream` completes), like AccPtr.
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
		{
			a->markReadyEvent(stream);
			a->doFreeWhenReady();
		}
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

// Thread state: cuBLAS handle bound to cudaStreamPerThread, workspace from the bundle allocator.
struct ThreadState
{
	cublasHandle_t h = nullptr;
	CudaCustomAllocator::Alloc *ws = nullptr;
	CudaCustomAllocator *allocator = nullptr;
	bool failed = false;
};

} // namespace a2

#endif
