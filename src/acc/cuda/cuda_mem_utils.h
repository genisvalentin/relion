#ifndef CUDA_DEVICE_MEM_UTILS_H_
#define CUDA_DEVICE_MEM_UTILS_H_

#ifdef _CUDA_ENABLED
#include <cuda_runtime.h>
#include <curand.h>
#include "src/acc/cuda/cuda_settings.h"
#include "src/acc/cuda/custom_allocator.cuh"
#endif


#include <signal.h>
#include <fstream>
#include <iostream>
#include <vector>
#include <stdio.h>
#include <stdlib.h>
#include <unistd.h>
#include <cstring>
#include <cstdlib>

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

// BB5: large host<->device copies from pageable memory go through per-thread pinned staging slots
// (RELION_BB5_PINNED=0 = original pageable copies). Semantics are those of a pageable cudaMemcpyAsync:
// H2D returns once the host data has been captured (memcpy into a pinned slot; the slot is reused only after its
// copy event completed), D2H returns once the data is in the host buffer. Already pinned host memory and copies
// outside [kBB5Min, kBB5Max] use the original call.
namespace bb5 {
struct Slot { void *p = nullptr; size_t cap = 0; cudaEvent_t ev = nullptr; bool pending = false; };
constexpr size_t kMin = (size_t)128 << 10, kMax = (size_t)64 << 20;
constexpr int kSlots = 8;
inline bool on()
{
	static const bool v = !(std::getenv("RELION_BB5_PINNED") != nullptr && std::getenv("RELION_BB5_PINNED")[0] == '0');
	return v;
}
inline bool pageable(const void *p)
{
	cudaPointerAttributes a;
	if (cudaPointerGetAttributes(&a, p) != cudaSuccess) { cudaGetLastError(); return true; }
	return a.type == cudaMemoryTypeUnregistered;
}
// Returns a free slot with capacity >= bytes, or nullptr (caller falls back to the original copy).
inline Slot *slot(size_t bytes)
{
	thread_local Slot ring[kSlots];
	thread_local int next = 0;
	Slot &s = ring[next];
	next = (next + 1) % kSlots;
	if (s.pending) { DEBUG_HANDLE_ERROR(cudaEventSynchronize(s.ev)); s.pending = false; }
	if (s.ev == nullptr && cudaEventCreateWithFlags(&s.ev, cudaEventDisableTiming) != cudaSuccess) { cudaGetLastError(); s.ev = nullptr; return nullptr; }
	if (s.cap < bytes)
	{
		if (s.p) { cudaFreeHost(s.p); s.p = nullptr; s.cap = 0; }
		size_t c = (bytes + ((size_t)1 << 20) - 1) & ~(((size_t)1 << 20) - 1);
		if (cudaMallocHost(&s.p, c) != cudaSuccess) { cudaGetLastError(); s.p = nullptr; return nullptr; }
		s.cap = c;
	}
	return &s;
}
} // namespace bb5

template< typename T>
static inline
void cudaCpyHostToDevice( T *h_ptr, T *d_ptr, size_t size, cudaStream_t &stream)
{
	const size_t bytes = size * sizeof(T);
	if (bytes >= bb5::kMin && bytes <= bb5::kMax && bb5::on() && bb5::pageable(h_ptr))
	{
		bb5::Slot *s = bb5::slot(bytes);
		if (s)
		{
			std::memcpy(s->p, h_ptr, bytes);
			DEBUG_HANDLE_ERROR(cudaMemcpyAsync( d_ptr, s->p, bytes, cudaMemcpyHostToDevice, stream));
			DEBUG_HANDLE_ERROR(cudaEventRecord(s->ev, stream));
			s->pending = true;
			return;
		}
	}
	DEBUG_HANDLE_ERROR(cudaMemcpyAsync( d_ptr, h_ptr, size * sizeof(T), cudaMemcpyHostToDevice, stream));
};

template< typename T>
static inline
void cudaCpyDeviceToHost( T *d_ptr, T *h_ptr, size_t size)
{
	DEBUG_HANDLE_ERROR(cudaMemcpy( h_ptr, d_ptr, size * sizeof(T), cudaMemcpyDeviceToHost));
};

template< typename T>
static inline
void cudaCpyDeviceToHost( T *d_ptr, T *h_ptr, size_t size, cudaStream_t &stream)
{
	const size_t bytes = size * sizeof(T);
	if (bytes >= bb5::kMin && bytes <= bb5::kMax && bb5::on() && bb5::pageable(h_ptr))
	{
		bb5::Slot *s = bb5::slot(bytes);
		if (s)
		{
			DEBUG_HANDLE_ERROR(cudaMemcpyAsync( s->p, d_ptr, bytes, cudaMemcpyDeviceToHost, stream));
			DEBUG_HANDLE_ERROR(cudaEventRecord(s->ev, stream));
			DEBUG_HANDLE_ERROR(cudaEventSynchronize(s->ev));
			std::memcpy(h_ptr, s->p, bytes);
			return;
		}
	}
	DEBUG_HANDLE_ERROR(cudaMemcpyAsync( h_ptr, d_ptr, size * sizeof(T), cudaMemcpyDeviceToHost, stream));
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
