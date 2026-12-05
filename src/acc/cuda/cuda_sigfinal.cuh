#ifndef CUDA_SIGFINAL_CUH_
#define CUDA_SIGFINAL_CUH_
// Q5b slice 1 (design Q5-5): fused significance finalisation.
// Computes, on the device and on the particle's stream, what convertAllSquaredDifferencesToWeights used to read back
// one scalar at a time (sum_weight, threshold index, significant weight, argmax), so the host reads one small struct per
// pass after a single synchronisation. Arithmetic mirrors the host path exactly:
//   sum_w = cumsum[n-1];  thr = (XFLOAT)((1 - adaptive_fraction) * (double)sum_w)   [host: RFLOAT product, converted to T]
//   idx   = the index found by cuda_kernel_find_threshold_idx_in_cumulative (0 when n == 1)
//   nsig  = n - idx, clamped to maximum_significants (> 0) with idx recomputed;  sigw = sorted[idx]
// RELION_SIGFINAL=0 selects the original per-scalar readbacks in the same binary.
#include <cstdlib>
#include <cstring>
#include <cub/cub.cuh>
#include "src/acc/cuda/cuda_settings.h"

struct SigFinalResult
{
	unsigned long long idx;    // threshold index (after the maximum_significants clamp)
	unsigned long long idx0;   // threshold index before the clamp (diagnostics)
	long long nsig;            // number of significant samples (after the clamp)
	cub::KeyValuePair<int, XFLOAT> amax;  // ArgMax over the unsorted weights (key = offset in that array)
	XFLOAT sum_w;              // cumsum[n-1]
	XFLOAT thr;                // threshold used for the search
	XFLOAT sigw;               // sorted[idx] (0 when nsig == 0; the host aborts in that case)
};

static_assert(sizeof(SigFinalResult) <= 64, "SigFinalResult must fit DevScalars::sigfinal");

static inline SigFinalResult *sigfinalSlot(DevScalars *d) { return reinterpret_cast<SigFinalResult *>(d->sigfinal); }

static inline bool sigfinalEnabled()
{
	static const bool on = []() {
		const char *e = std::getenv("RELION_SIGFINAL");
		return !(e != NULL && std::strcmp(e, "0") == 0);
	}();
	return on;
}

// Same search as cuda_kernel_find_threshold_idx_in_cumulative (src/acc/cuda/cuda_kernels/helper.cu), but the threshold is
// formed on the device from cumsum[n-1] instead of being passed by value after a readback.
__global__ void cuda_kernel_sigfinal_find_idx(const XFLOAT *cumsum, size_t size_m1, double one_minus_af,
		SigFinalResult *r, int block_size)
{
	const XFLOAT thr = (XFLOAT) __dmul_rn(one_minus_af, (double) cumsum[size_m1]);
	size_t i = (size_t) blockIdx.x * block_size + threadIdx.x;
	if (i < size_m1 && cumsum[i] <= thr && thr < cumsum[i + 1])
		r->idx = i + 1;
}

__global__ void cuda_kernel_sigfinal_finalise(const XFLOAT *sorted, const XFLOAT *cumsum, size_t n, double one_minus_af,
		long long maximum_significants, SigFinalResult *r)
{
	r->sum_w = cumsum[n - 1];
	r->thr = (XFLOAT) __dmul_rn(one_minus_af, (double) cumsum[n - 1]);
	unsigned long long idx = r->idx;
	r->idx0 = idx;
	long long nsig = (long long) n - (long long) idx;
	if (maximum_significants > 0 && nsig > maximum_significants)
	{
		nsig = maximum_significants;
		idx = n - nsig;
	}
	r->idx = idx;
	r->nsig = nsig;
	r->sigw = (idx < n) ? sorted[idx] : (XFLOAT) 0;
}

template <typename T>
__global__ void cuda_kernel_sigfinal_over_threshold(const T *data, bool *passed, const SigFinalResult *r, size_t size,
		int block_size)
{
	size_t i = (size_t) blockIdx.x * block_size + threadIdx.x;
	if (i < size)
		passed[i] = (data[i] >= r->sigw);
}

// Enqueue threshold search + finalisation (+ optional ArgMax of `unsorted`) on `stream`; no host synchronisation.
template <typename T>
static void sigfinalEnqueue(AccPtr<T> &sorted, AccPtr<T> &cumsum, AccPtr<T> *unsorted, double one_minus_af,
		long long maximum_significants, SigFinalResult *d_r, cudaStream_t stream)
{
	const size_t n = cumsum.getSize();
	DEBUG_HANDLE_ERROR(cudaMemsetAsync(d_r, 0, sizeof(SigFinalResult), stream));
	const int grid = (int) ceil((float)(n - 1) / (float) FIND_IN_CUMULATIVE_BLOCK_SIZE);
	if (grid > 0)
	{
		cuda_kernel_sigfinal_find_idx<<<grid, FIND_IN_CUMULATIVE_BLOCK_SIZE, 0, stream>>>(
				~cumsum, n - 1, one_minus_af, d_r, FIND_IN_CUMULATIVE_BLOCK_SIZE);
		LAUNCH_HANDLE_ERROR(cudaGetLastError());
	}
	cuda_kernel_sigfinal_finalise<<<1, 1, 0, stream>>>(~sorted, ~cumsum, n, one_minus_af, maximum_significants, d_r);
	LAUNCH_HANDLE_ERROR(cudaGetLastError());
	if (unsorted != NULL)
	{
		size_t temp = 0;
		DEBUG_HANDLE_ERROR(cub::DeviceReduce::ArgMax(NULL, temp, ~(*unsorted), &(d_r->amax), unsorted->getSize()));
		if (temp == 0) temp = 1;
		CudaCustomAllocator::Alloc *alloc = unsorted->getAllocator()->allocCached(temp, stream);   // H8-S2
		DEBUG_HANDLE_ERROR(cub::DeviceReduce::ArgMax(alloc->getPtr(), temp, ~(*unsorted), &(d_r->amax),
				unsorted->getSize(), stream));
		unsorted->getAllocator()->deferFreeCached(alloc, stream, false);
	}
}

template <typename T>
static void sigfinalOverThreshold(AccPtr<T> &data, AccPtr<bool> &passed, const SigFinalResult *d_r, cudaStream_t stream)
{
	const int grid = (int) ceil((float) data.getSize() / (float) OVER_THRESHOLD_BLOCK_SIZE);
	cuda_kernel_sigfinal_over_threshold<T><<<grid, OVER_THRESHOLD_BLOCK_SIZE, 0, stream>>>(
			~data, ~passed, d_r, data.getSize(), OVER_THRESHOLD_BLOCK_SIZE);
	LAUNCH_HANDLE_ERROR(cudaGetLastError());
}


// ---- Q5b slice 2: remaining per-particle scalar readbacks.
// RELION_SCALAR_BATCH=0 selects the original code in the same binary.
static inline bool scalarBatchEnabled()
{
	static const bool on = []() {
		const char *e = std::getenv("RELION_SCALAR_BATCH");
		return !(e != NULL && std::strcmp(e, "0") == 0);
	}();
	return on;
}

// H7-S9 diagnostic (RELION_H7_EMPTYPAD=K): K empty single-warp kernels queued on the worker's stream after every
// local-search particle. Measures what one more tiny launch per particle costs the loop (GPU front end vs SMs).
__global__ void cuda_kernel_h7s9_empty() {}
inline int h7s9EmptyPad()
{
	static const int k = (std::getenv("RELION_H7_EMPTYPAD") != NULL) ? std::atoi(std::getenv("RELION_H7_EMPTYPAD")) : 0;
	return k;
}

// Same arithmetic as cuda_kernel_update_min_diff2_byval, with the maximum read from device memory.
__global__ void cuda_kernel_update_min_diff2_ptr(const XFLOAT *wmax, double *min_diff2)
{
	*min_diff2 += (double)((XFLOAT)50 - *wmax);
}

#endif
