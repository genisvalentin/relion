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

// H7-S9 slice a: host-to-device copies from pageable memory go through a per-thread pinned staging ring.
// A pageable cudaMemcpyAsync H2D copies the bytes into the driver's shared pinned staging pool before it returns;
// with eight workers per follower those copies wait on the pool (FIX-BG-L3 local search, opt/int8, traced: 4.8
// copies of 64-256 KB per particle-iteration at 104 us each, 1.7 of 256 KB-1 MB at 118 us). Here the bytes go into
// this thread's own pinned ring and the DMA is queued from there: same bytes, same stream order, and the call returns
// after the host copy, exactly like the pageable call. A ring segment is reused only after events recorded on every
// stream that copied from it have completed. Copies below 16 KB (inlined by the driver) and above 4 MB keep the
// direct call. RELION_H7_S9_H2D=0 restores the direct calls; RELION_H7_S9_RING_MB sets the ring size (default 16).
namespace h7s9
{
static inline bool pinnedH2DOn()
{
	static const bool on = !(getenv("RELION_H7_S9_H2D") != NULL && getenv("RELION_H7_S9_H2D")[0] == '0');
	return on;
}
// One ring per worker thread. Every staged copy re-records the event of its (segment, stream) slot right after the
// copy is queued, so a segment's fence never refers to a stream after the copy was issued (streams are destroyed with
// the E-step's bundles; the ring outlives them). A segment is rewritten only after all its slot events completed.
// Errors from the ring's own calls are cleared, so they can never surface in RELION's launch checks.
struct H2DRing
{
	static const int NSEG = 4;
	struct Slot { cudaStream_t s; cudaEvent_t e; };
	unsigned char *base = NULL;
	size_t segBytes = 0;
	size_t pos = 0;                 // next free byte
	int seg = 0;                    // segment that holds pos
	bool failed = false;
	std::vector<Slot> fence[NSEG];
	std::vector<cudaEvent_t> spare;
	int dev = -1;

	~H2DRing()
	{
		// thread exit: wait for queued copies that still read the ring, then release it (errors ignored: at process
		// exit the context may already be gone)
		if (base == NULL) return;
		for (int k = 0; k < NSEG; k++)
		{
			for (Slot &x : fence[k]) { cudaEventSynchronize(x.e); cudaEventDestroy(x.e); }
			fence[k].clear();
		}
		for (cudaEvent_t e : spare) cudaEventDestroy(e);
		cudaFreeHost(base);
		cudaGetLastError();
		base = NULL;
	}
	bool init()
	{
		if (base != NULL) return true;
		if (failed) return false;
		size_t mb = (getenv("RELION_H7_S9_RING_MB") != NULL) ? (size_t) atoi(getenv("RELION_H7_S9_RING_MB")) : 16;
		if (mb < 4) mb = 4;
		size_t bytes = mb << 20;
		if (cudaHostAlloc((void **) &base, bytes, cudaHostAllocPortable) != cudaSuccess)
		{
			cudaGetLastError();
			base = NULL;
			failed = true;
			return false;
		}
		cudaGetDevice(&dev);
		segBytes = bytes / NSEG;
		pos = 0; seg = 0;
		return true;
	}
	// wait until every copy that read segment k has completed
	void drain(int k)
	{
		for (Slot &x : fence[k])
		{
			cudaEventSynchronize(x.e);
			spare.push_back(x.e);
		}
		fence[k].clear();
		cudaGetLastError();
	}
	// staging space for n bytes (n <= segBytes); NULL if unavailable
	void *take(size_t n)
	{
		if (!init() || n > segBytes) return NULL;
		size_t a = (n + 255) & ~(size_t) 255;
		size_t segEnd = (size_t) (seg + 1) * segBytes;
		if (pos + a > segEnd)
		{
			seg = (seg + 1) % NSEG;
			drain(seg);
			pos = (size_t) seg * segBytes;
		}
		void *p = base + pos;
		pos += a;
		return p;
	}
	// fence the copy just queued on s from the current segment; false if no event could be recorded
	bool fenceCopy(cudaStream_t s)
	{
		for (Slot &x : fence[seg])
			if (x.s == s)
				return cudaEventRecord(x.e, s) == cudaSuccess;
		cudaEvent_t e;
		if (!spare.empty()) { e = spare.back(); spare.pop_back(); }
		else if (cudaEventCreateWithFlags(&e, cudaEventDisableTiming) != cudaSuccess) return false;
		if (cudaEventRecord(e, s) != cudaSuccess) { spare.push_back(e); return false; }
		fence[seg].push_back(Slot{s, e});
		return true;
	}
};
static inline H2DRing &ring()
{
	static thread_local H2DRing r;
	return r;
}
static inline cudaError_t h2d(void *d, const void *h, size_t n, cudaStream_t stream)
{
	if (n >= ((size_t) 16 << 10) && n <= ((size_t) 4 << 20) && pinnedH2DOn())
	{
		H2DRing &r = ring();
		int dev = -1;
		if (r.base != NULL) cudaGetDevice(&dev);
		if (r.base == NULL || dev == r.dev)
		{
			void *p = r.take(n);
			if (p != NULL)
			{
				memcpy(p, h, n);
				cudaError_t err = cudaMemcpyAsync(d, p, n, cudaMemcpyHostToDevice, stream);
				if (err != cudaSuccess) return err;
				if (!r.fenceCopy(stream))
				{
					// cannot fence this copy: finish it now so the segment stays safe to reuse
					cudaGetLastError();
					return cudaStreamSynchronize(stream);
				}
				return cudaSuccess;
			}
		}
	}
	return cudaMemcpyAsync(d, h, n, cudaMemcpyHostToDevice, stream);
}
}

template< typename T>
static inline
void cudaCpyHostToDevice( T *h_ptr, T *d_ptr, size_t size)
{
	DEBUG_HANDLE_ERROR(cudaMemcpy( d_ptr, h_ptr, size * sizeof(T), cudaMemcpyHostToDevice));
};

// H7-S9 slice a: host-to-device copies from pageable memory go through a per-thread pinned staging ring.
// A pageable cudaMemcpyAsync H2D copies the bytes into the driver's shared pinned staging pool before it returns;
// with eight workers per follower those copies wait on the pool (FIX-BG-L3 local search, opt/int8, traced: 4.8
// copies of 64-256 KB per particle-iteration at 104 us each, 1.7 of 256 KB-1 MB at 118 us). Here the bytes go into
// this thread's own pinned ring and the DMA is queued from there: same bytes, same stream order, and the call returns
// after the host copy, exactly like the pageable call. A ring segment is reused only after events recorded on every
// stream that copied from it have completed. Copies below 16 KB (inlined by the driver) and above 4 MB keep the
// direct call. RELION_H7_S9_H2D=0 restores the direct calls; RELION_H7_S9_RING_MB sets the ring size (default 16).
namespace h7s9
{
static inline bool pinnedH2DOn()
{
	static const bool on = !(getenv("RELION_H7_S9_H2D") != NULL && getenv("RELION_H7_S9_H2D")[0] == '0');
	return on;
}
struct H2DRing
{
	static const int NSEG = 4;
	unsigned char *base = NULL;
	size_t segBytes = 0;
	size_t pos = 0;                 // next free byte
	int seg = 0;                    // segment that holds pos
	bool failed = false;
	// streams that staged in each segment since its last fence, and the fence events of each segment
	std::vector<cudaStream_t> used[NSEG];
	std::vector<cudaEvent_t> fence[NSEG];
	std::vector<cudaEvent_t> spare;
	int dev = -1;

	~H2DRing()
	{
		// thread exit: wait for queued copies that still read the ring, then release it (errors ignored: at process
		// exit the context may already be gone)
		if (base == NULL) return;
		for (int k = 0; k < NSEG; k++)
		{
			close(k);
			for (cudaEvent_t e : fence[k]) { cudaEventSynchronize(e); cudaEventDestroy(e); }
			fence[k].clear();
		}
		for (cudaEvent_t e : spare) cudaEventDestroy(e);
		cudaFreeHost(base);
		cudaGetLastError();
		base = NULL;
	}

	bool init()
	{
		if (base != NULL) return true;
		if (failed) return false;
		size_t mb = (getenv("RELION_H7_S9_RING_MB") != NULL) ? (size_t) atoi(getenv("RELION_H7_S9_RING_MB")) : 16;
		if (mb < 4) mb = 4;
		size_t bytes = mb << 20;
		if (cudaHostAlloc((void **) &base, bytes, cudaHostAllocPortable) != cudaSuccess)
		{
			cudaGetLastError();
			base = NULL;
			failed = true;
			return false;
		}
		cudaGetDevice(&dev);
		segBytes = bytes / NSEG;
		pos = 0; seg = 0;
		return true;
	}
	cudaEvent_t event()
	{
		if (!spare.empty()) { cudaEvent_t e = spare.back(); spare.pop_back(); return e; }
		cudaEvent_t e;
		if (cudaEventCreateWithFlags(&e, cudaEventDisableTiming) != cudaSuccess) { cudaGetLastError(); return 0; }
		return e;
	}
	// close segment k: one event on every stream that staged in it
	void close(int k)
	{
		for (cudaStream_t s : used[k])
		{
			cudaEvent_t e = event();
			if (e != 0 && cudaEventRecord(e, s) == cudaSuccess)
				fence[k].push_back(e);
			else
			{
				cudaGetLastError();
				cudaStreamSynchronize(s);   // could not fence: make the segment safe the slow way
				if (e != 0) spare.push_back(e);
			}
		}
		used[k].clear();
	}
	// open segment k for writing: wait until every copy that read it has completed
	void open(int k)
	{
		for (cudaEvent_t e : fence[k])
		{
			cudaEventSynchronize(e);
			spare.push_back(e);
		}
		fence[k].clear();
	}
	// staging space for n bytes (n <= segBytes) whose copy will be queued on s; NULL if unavailable
	void *take(size_t n, cudaStream_t s)
	{
		if (!init() || n > segBytes) return NULL;
		size_t a = (n + 255) & ~(size_t) 255;
		size_t segEnd = (size_t) (seg + 1) * segBytes;
		if (pos + a > segEnd)
		{
			close(seg);
			seg = (seg + 1) % NSEG;
			open(seg);
			pos = (size_t) seg * segBytes;
		}
		void *p = base + pos;
		pos += a;
		bool seen = false;
		for (cudaStream_t u : used[seg]) if (u == s) { seen = true; break; }
		if (!seen) used[seg].push_back(s);
		return p;
	}
};
static inline H2DRing &ring()
{
	static thread_local H2DRing r;
	return r;
}
static inline cudaError_t h2d(void *d, const void *h, size_t n, cudaStream_t stream)
{
	if (n >= ((size_t) 16 << 10) && n <= ((size_t) 4 << 20) && pinnedH2DOn())
	{
		H2DRing &r = ring();
		int dev = -1;
		if (r.base != NULL) cudaGetDevice(&dev);
		if (r.base == NULL || dev == r.dev)
		{
			void *p = r.take(n, stream);
			if (p != NULL)
			{
				memcpy(p, h, n);
				return cudaMemcpyAsync(d, p, n, cudaMemcpyHostToDevice, stream);
			}
		}
	}
	return cudaMemcpyAsync(d, h, n, cudaMemcpyHostToDevice, stream);
}
}

template< typename T>
static inline
void cudaCpyHostToDevice( T *h_ptr, T *d_ptr, size_t size, cudaStream_t &stream)
{
	DEBUG_HANDLE_ERROR(h7s9::h2d( d_ptr, h_ptr, size * sizeof(T), stream));   // H7-S9a
};

template< typename T>
static inline
void cudaCpyDeviceToHost( T *d_ptr, T *h_ptr, size_t size)
{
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
