#ifndef CUDA_DEVICE_MEM_UTILS_H_
#define CUDA_DEVICE_MEM_UTILS_H_

#ifdef _CUDA_ENABLED
#include <cuda_runtime.h>
#include <curand.h>
#include "src/acc/cuda/cuda_settings.h"
#include "src/acc/cuda/custom_allocator.cuh"
#include "src/acc/cuda/h8_lockstep.h"
#endif


#include <signal.h>
#include <fstream>
#include <iostream>
#include <vector>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

#include "src/complex.h"

// Forward definition
template <typename T>  class AccPtr;

/**
 * Print cuda device memory info
 */
static void cudaPrintMemInfo()
{
	size_t free;
	size_t total;
	DEBUG_HANDLE_ERROR(cudaMemGetInfo( &free, &total ));
	float free_hr(free/(1024.*1024.));
	float total_hr(total/(1024.*1024.));
    printf( "free %.2fMiB, total %.2fMiB, used %.2fMiB\n",
    		free_hr, total_hr, total_hr - free_hr);
}

template< typename T>
static inline
void cudaCpyHostToDevice( T *h_ptr, T *d_ptr, size_t size)
{
	DEBUG_HANDLE_ERROR(cudaMemcpy( d_ptr, h_ptr, size * sizeof(T), cudaMemcpyHostToDevice));
};

template< typename T>
static inline
void cudaCpyHostToDevice( T *h_ptr, T *d_ptr, size_t size, cudaStream_t &stream)
{
	DEBUG_HANDLE_ERROR(h8::h2dAsync( d_ptr, h_ptr, size * sizeof(T), stream));   // H7-S8: pinned staging in a fiber
};

template< typename T>
static inline
void cudaCpyDeviceToHost( T *d_ptr, T *h_ptr, size_t size)
{
	if (h8::Fiber *f = h8::current())   // H7-S8: shared round trip in a lockstep group
	{
		DEBUG_HANDLE_ERROR(h8::d2hDeferred(f, h_ptr, d_ptr, size * sizeof(T), cudaStreamPerThread));
		return;
	}
	DEBUG_HANDLE_ERROR(cudaMemcpy( h_ptr, d_ptr, size * sizeof(T), cudaMemcpyDeviceToHost));
};

// H7-S7 slice b: device-to-host copies into pageable memory go through a per-thread pinned staging buffer.
// A D2H cudaMemcpyAsync into pageable memory returns only after the copy (and all earlier work on the stream) has
// completed, and it stages through the driver's shared pinned pool under a context-wide mutex: at --j 8 the eight
// workers of a follower wait about 1 ms per particle on that mutex. Here the copy lands in this thread's own pinned
// buffer, the stream is synchronised and the bytes are copied to the destination: the same data with the same
// blocking semantics, without the shared staging. Copies above 4 MB keep the direct call.
// RELION_H7_S7_D2H=0 restores the direct calls.
namespace h7s7
{
static inline bool pinnedD2HOn()
{
	static const bool on = !(getenv("RELION_H7_S7_D2H") != NULL && getenv("RELION_H7_S7_D2H")[0] == '0');
	return on;
}
static inline void *d2hStaging(size_t n)
{
	static thread_local void *p = NULL;
	static thread_local size_t cap = 0;
	if (n > cap)
	{
		if (p != NULL)
			cudaFreeHost(p);
		size_t c = 4096;
		while (c < n)
			c <<= 1;
		if (cudaHostAlloc(&p, c, cudaHostAllocPortable) != cudaSuccess)
		{
			cudaGetLastError();   // clear the sticky-free error state of a failed pinned allocation
			p = NULL; cap = 0;
			return NULL;
		}
		cap = c;
	}
	return p;
}
static inline cudaError_t d2h(void *h, const void *d, size_t n, cudaStream_t stream)
{
	if (n == 0)
		return cudaSuccess;
	if (h8::Fiber *f = h8::current())   // H7-S8: deferred into the fiber's pinned slot, one sync for the group
		return h8::d2hDeferred(f, h, d, n, stream);
	if (n <= ((size_t)4 << 20) && pinnedD2HOn())
	{
		void *s = d2hStaging(n);
		if (s != NULL)
		{
			cudaError_t e = cudaMemcpyAsync(s, d, n, cudaMemcpyDeviceToHost, stream);
			if (e == cudaSuccess)
				e = cudaStreamSynchronize(stream);
			if (e == cudaSuccess)
				memcpy(h, s, n);
			return e;
		}
	}
	return cudaMemcpyAsync(h, d, n, cudaMemcpyDeviceToHost, stream);
}
}

template< typename T>
static inline
void cudaCpyDeviceToHost( T *d_ptr, T *h_ptr, size_t size, cudaStream_t &stream)
{
	DEBUG_HANDLE_ERROR(h7s7::d2h( h_ptr, d_ptr, size * sizeof(T), stream));
};

template< typename T>
static inline
void cudaCpyDeviceToDevice( T *src, T *des, size_t size, cudaStream_t stream)
{
	DEBUG_HANDLE_ERROR(cudaMemcpyAsync( des, src, size * sizeof(T), cudaMemcpyDeviceToDevice, stream));
};

template< typename T>
static inline
void cudaMemInit( T *ptr, T value, size_t size)
{
	DEBUG_HANDLE_ERROR(cudaMemset( ptr, value, size * sizeof(T)));
};

template< typename T>
static inline
void cudaMemInit( T *ptr, T value, size_t size, cudaStream_t &stream)
{
	DEBUG_HANDLE_ERROR(cudaMemsetAsync( ptr, value, size * sizeof(T), stream));
};

#endif
