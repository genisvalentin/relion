#ifndef CUDA_CUSTOM_ALLOCATOR_CUH_
#define CUDA_CUSTOM_ALLOCATOR_CUH_
// This is where custom allocator should be. Commented out for now, to avoid double declaration.

#ifdef _CUDA_ENABLED
#include "src/acc/cuda/cuda_settings.h"
#include <cuda_runtime.h>

// H7-S7 slice b: record events through the per-thread-default-stream entry point in every translation unit.
// This header is also compiled by the host compiler (no --default-stream per-thread), and the linked copy of
// Alloc::markReadyEvent then calls the legacy cudaEventRecord, which takes a context-wide write lock (8 workers at
// --j 8 wait 0.37 ms per particle on it; the _ptsz entry point takes a read lock). For an explicit stream handle
// both entry points record on the same stream; a null stream keeps the original call (its meaning differs).
// RELION_H7_S7_EVPTSZ=0 restores the original calls.
extern "C" cudaError_t CUDARTAPI cudaEventRecord_ptsz(cudaEvent_t event, cudaStream_t stream);
inline bool h7s7EvPtsz()
{
	static const bool on = !(getenv("RELION_H7_S7_EVPTSZ") != NULL && getenv("RELION_H7_S7_EVPTSZ")[0] == '0');
	return on;
}
inline cudaError_t h7s7EventRecord(cudaEvent_t ev, cudaStream_t stream)
{
	if (stream != 0 && h7s7EvPtsz())
		return cudaEventRecord_ptsz(ev, stream);
	return cudaEventRecord(ev, stream);
}
#endif

#include <signal.h>
#include <fstream>
#include <iostream>
#include <vector>
#include <stdio.h>
#include <stdlib.h>
#include <unistd.h>

#include "src/macros.h"
#include "src/error.h"
#include "src/parallel.h"

#ifdef CUSTOM_ALLOCATOR_MEMGUARD
#include "src/acc/cuda/shortcuts.cuh"
#include <execinfo.h>
#include <cxxabi.h>
#endif

#ifdef DUMP_CUSTOM_ALLOCATOR_ACTIVITY
#define CUSTOM_ALLOCATOR_REGION_NAME( name ) (fprintf(stderr, "\n%s", name))
#else
#define CUSTOM_ALLOCATOR_REGION_NAME( name ) //Do nothing
#endif


// H8-S2 (diagnostic): allocator mutex statistics. RELION_H8_LOCKSTATS=1 prints, per process at exit, how often the
// follower-wide allocator mutex was taken, how often a thread found it held, the summed wait and hold times, the
// list walk length of the first-fit search and the event queries issued while holding the mutex.
#include <atomic>
#include <chrono>
struct H8LockStats
{
	bool on;
	std::atomic<unsigned long long> acq, contended, wait_ns, hold_ns, walk_steps, walks, evq, regions_max;
	std::atomic<unsigned long long> tc_hits, tc_misses, tc_pushes, tc_evicts, tc_flushes, tc_bypass;
	H8LockStats() : acq(0), contended(0), wait_ns(0), hold_ns(0), walk_steps(0), walks(0), evq(0), regions_max(0),
		tc_hits(0), tc_misses(0), tc_pushes(0), tc_evicts(0), tc_flushes(0), tc_bypass(0)
	{
		const char *e = std::getenv("RELION_H8_LOCKSTATS");
		on = (e != NULL && e[0] == '1');
	}
	~H8LockStats()
	{
		if (!on || acq == 0) return;
		const char *r = std::getenv("OMPI_COMM_WORLD_RANK");
		fprintf(stderr, "H8_LOCKSTATS rank=%s acquisitions %llu contended %llu (%.1f%%) wait_s %.3f hold_s %.3f "
			"walks %llu mean_walk %.1f max_regions %llu evquery_in_lock %llu\n", r ? r : "-",
			(unsigned long long) acq, (unsigned long long) contended, acq ? 100.0 * contended / acq : 0.0,
			wait_ns * 1e-9, hold_ns * 1e-9, (unsigned long long) walks, walks ? (double) walk_steps / walks : 0.0,
			(unsigned long long) regions_max, (unsigned long long) evq);
		fprintf(stderr, "H8_TCACHE rank=%s hits %llu misses %llu pushes %llu evicts %llu flushes %llu bypass %llu\n", r ? r : "-",
			(unsigned long long) tc_hits, (unsigned long long) tc_misses, (unsigned long long) tc_pushes,
			(unsigned long long) tc_evicts, (unsigned long long) tc_flushes, (unsigned long long) tc_bypass);
	}
	static H8LockStats &get() { static H8LockStats s; return s; }
};
class H8StatLock
{
	omp_lock_t *m; bool on; std::chrono::steady_clock::time_point t1;
public:
	explicit H8StatLock(omp_lock_t *pm) : m(pm), on(H8LockStats::get().on)
	{
		if (!on) { omp_set_lock(m); return; }
		H8LockStats &st = H8LockStats::get();
		if (!omp_test_lock(m))
		{
			auto t0 = std::chrono::steady_clock::now();
			omp_set_lock(m);
			t1 = std::chrono::steady_clock::now();
			st.contended++;
			st.wait_ns += (unsigned long long) std::chrono::duration_cast<std::chrono::nanoseconds>(t1 - t0).count();
		}
		else
			t1 = std::chrono::steady_clock::now();
		st.acq++;
	}
	~H8StatLock()
	{
		if (on)
			H8LockStats::get().hold_ns += (unsigned long long) std::chrono::duration_cast<std::chrono::nanoseconds>(
				std::chrono::steady_clock::now() - t1).count();
		omp_unset_lock(m);
	}
};

// Q0: pool of reusable CUDA events for deferred frees.
// cudaEventCreate/cudaEventDestroy take the CUDA driver's context write lock; RELION created and destroyed
// one event per deferred free (~70 per particle), which serialised all host threads sharing the GPU
// (measured: 72k creates per 1000 particles, 85 us average under contention at --j 4).
// Events are created once with cudaEventDisableTiming and recycled; pools are kept per device.
#include <mutex>
#include <map>
class CudaReadyEventPool
{
	std::mutex m;
	std::map<int, std::vector<cudaEvent_t> > freeEvents;
public:
	static CudaReadyEventPool &instance() { static CudaReadyEventPool p; return p; }
	cudaEvent_t acquire()
	{
		int dev = 0;
		DEBUG_HANDLE_ERROR(cudaGetDevice(&dev));
		{
			std::lock_guard<std::mutex> g(m);
			std::vector<cudaEvent_t> &v = freeEvents[dev];
			if (!v.empty()) { cudaEvent_t e = v.back(); v.pop_back(); return e; }
		}
		cudaEvent_t e = 0;
		// H8-S3: checked in every build. An unchecked failure returned an uninitialised handle, and the next
		// cudaEventRecord segfaulted inside libcuda (seen when CUPTI's device buffers had used up the reserve).
		HANDLE_ERROR(cudaEventCreateWithFlags(&e, cudaEventDisableTiming));
		return e;
	}
	void release(cudaEvent_t e)
	{
		int dev = 0;
		DEBUG_HANDLE_ERROR(cudaGetDevice(&dev));
		std::lock_guard<std::mutex> g(m);
		freeEvents[dev].push_back(e);
	}
};

class CudaCustomAllocator
{

	typedef unsigned char BYTE;

	const static unsigned GUARD_SIZE = 4;
	const static BYTE GUARD_VALUE = 145;
	const static int ALLOC_RETRY = 500;

public:

	class Alloc
	{
		friend class CudaCustomAllocator;

	private:
		Alloc *prev, *next;
		BYTE *ptr;
		size_t size;
		bool free;
		cudaEvent_t readyEvent; //Event record used for auto free
		bool freeWhenReady;
		// H8-S2 thread cache: size class the block was carved with (0 = not cacheable), allocating thread, and
		// whether readyEvent predates the block's latest reuse from a thread cache (then it must be re-recorded).
		size_t h8cls;
		const void *h8tid;
		bool h8stale;


#ifdef CUSTOM_ALLOCATOR_MEMGUARD
		BYTE *guardPtr;
		void *backtrace[20];
		size_t backtraceSize;
#endif

		Alloc():
			prev(NULL), next(NULL),
			ptr(NULL),
			size(0),
			free(0),
			readyEvent(0),
			freeWhenReady(false),
			h8cls(0), h8tid(NULL), h8stale(false)
		{}

		~Alloc()
		{
			prev = NULL;
			next = NULL;
			ptr = NULL;

			if (readyEvent != 0)
				CudaReadyEventPool::instance().release(readyEvent);
		}

	public:
		inline
		BYTE *getPtr() { return ptr; }

		inline
		size_t getSize() { return size; }

		inline
		bool isFree() { return free; }

		inline
		cudaEvent_t getReadyEvent() { return readyEvent; }

		inline
		void markReadyEvent(cudaStream_t stream = 0)
		{
			// Reuse the event if one is already attached (previously leaked one event per repeat call)
			if (readyEvent == 0)
				readyEvent = CudaReadyEventPool::instance().acquire();
			DEBUG_HANDLE_ERROR(h7s7EventRecord(readyEvent, stream));
			h8stale = false;
		}

		inline
		void doFreeWhenReady() { freeWhenReady = true; }
	};

private:

	Alloc *first;
	size_t totalSize;
	size_t alignmentSize;

	bool cache;

	omp_lock_t mutex;

	// H8: lazy reclaim of deferred frees (default on; RELION_H8_LAZY=0 = original full-list scan on every
	// allocation). Deferred frees are kept on their own pending list; the per-allocation path polls only that list,
	// and only every h8PollEvery-th call (RELION_H8_POLL_EVERY, default 16) or when the request cannot be served.
	// tryAlloc/canServe (A2 admission) always reclaim fully, so batching decisions see the same reclaimable memory.
	// The old scan restarted from the list head after every free (~300 cudaEventQuery per particle on FIX-BG-L3).
	bool h8Lazy;
	unsigned h8PollEvery;
	size_t h8Calls;
	std::vector<Alloc*> h8Pending;

	void _h8ReadEnv()
	{
		const char *e = std::getenv("RELION_H8_LAZY");
		h8Lazy = !(e != NULL && e[0] == '0');
		const char *n = std::getenv("RELION_H8_POLL_EVERY");
		h8PollEvery = (n != NULL && atoi(n) > 0) ? (unsigned) atoi(n) : 16u;
		h8Calls = 0;
	}

	void _h8Forget(Alloc *a)
	{
		for (size_t i = 0; i < h8Pending.size(); i++)
			if (h8Pending[i] == a)
			{
				h8Pending[i] = h8Pending.back();
				h8Pending.pop_back();
				return;
			}
	}

	// Free every pending allocation whose ready event has completed (lazy mode).
	bool _h8FreePendingReady()
	{
		bool somethingFreed(false);
		size_t i = 0;
		while (i < h8Pending.size())
		{
			Alloc *curr = h8Pending[i];
			if (H8LockStats::get().on) H8LockStats::get().evq++;
			cudaError_t e = cudaEventQuery(curr->readyEvent);
			if (e == cudaSuccess)
			{
				h8Pending[i] = h8Pending.back();   // remove before _free (which would search the list)
				h8Pending.pop_back();
				curr->freeWhenReady = false;       // _free clears it anyway; avoids a second search
				_free(curr);
				somethingFreed = true;
			}
			else if (e != cudaErrorNotReady)
			{
				_printState();
				HandleError( e, __FILE__, __LINE__ );
			}
			else
				i++;
		}
		return somethingFreed;
	}


	//Look for the first suited space
	Alloc *_getFirstSuitedFree(size_t size)
	{
		Alloc *a = first;
		//If not the last and too small or not free go to next allocation region
		if (H8LockStats::get().on)
		{
			unsigned long long n = 0;
			while (a != NULL && ( a->size < size || ! a->free ) )
				{ a = a->next; n++; }
			H8LockStats &st = H8LockStats::get();
			st.walk_steps += n; st.walks++;
			if (a == NULL)
			{
				unsigned long long r = 0;
				for (Alloc *b = first; b != NULL; b = b->next) r++;
				if (r > st.regions_max) st.regions_max = r;
			}
			else if ((n & 63) == 0)
			{
				unsigned long long r = n;
				for (Alloc *b = a; b != NULL; b = b->next) r++;
				if (r > st.regions_max) st.regions_max = r;
			}
			return a;
		}
		while (a != NULL && ( a->size < size || ! a->free ) )
			a = a->next;

		return a;
	}

	//Free allocs with recorded ready events
	bool _syncReadyEvents()
	{
		bool somethingReady(false);
		Alloc *a = first;

		while (a != NULL)
		{
			if (! a->free && a->freeWhenReady && a->readyEvent != 0)
			{
				DEBUG_HANDLE_ERROR(cudaEventSynchronize(a->readyEvent));
				somethingReady = true;
			}

			a = a->next;
		}

		return somethingReady;
	}

	//Free allocs with recorded ready events
	bool _freeReadyAllocs()
	{
		if (h8Lazy)
			return _h8FreePendingReady();
		bool somethingFreed(false);
		Alloc *next = first;
		Alloc *curr;

		while (next != NULL)
		{
			curr = next;
			next = curr->next;

			if (! curr->free && curr->freeWhenReady && curr->readyEvent != 0)
			{
				cudaError_t e = cudaEventQuery(curr->readyEvent);

				if (e == cudaSuccess)
				{
					_free(curr);
					next = first; //List modified, restart
					somethingFreed = true;
				}
				else if (e != cudaErrorNotReady)
				{
					_printState();
					HandleError( e, __FILE__, __LINE__ );
				}
			}
		}
		return somethingFreed;
	}

	size_t _getTotalFreeSpace()
	{
		if (cache)
		{
			size_t total = 0;
			Alloc *a = first;

			while (a != NULL)
			{
				if (a->free)
					total += a->size;
				a = a->next;
			}

			return total;
		}
		else
		{
			size_t free, total;
			DEBUG_HANDLE_ERROR(cudaMemGetInfo( &free, &total ));
			return free;
		}
	}

	size_t _getTotalUsedSpace()
	{
		size_t total = 0;
		Alloc *a = first;

		while (a != NULL)
		{
			if (!a->free)
				total += a->size;
			a = a->next;
		}

		return total;
	}

	size_t _getNumberOfAllocs()
	{

		size_t total = 0;
		Alloc *a = first;

		while (a != NULL)
		{
			if (!a->free)
				total ++;
			a = a->next;
		}

		return total;
	}

	size_t _getLargestContinuousFreeSpace()
	{
		if (cache)
		{
			size_t largest = 0;
			Alloc *a = first;

			while (a != NULL)
			{
				if (a->free && a->size > largest)
					largest = a->size;
				a = a->next;
			}

			return largest;
		}
		else
			return _getTotalFreeSpace();
	}

	void _printState()
	{
		size_t total = 0;
		Alloc *a = first;

		while (a != NULL)
		{
			total += a->size;
			if (a->free)
				printf("[%luB] ", (unsigned long) a->size);
			else if (a->freeWhenReady)
				printf("<%luB> ", (unsigned long) a->size);
			else
				printf("(%luB) ", (unsigned long) a->size);

			a = a->next;
		}

		printf("= %luB\n", (unsigned long) total);
		fflush(stdout);
	}

	void _free(Alloc* a)
	{
//		printf("free: %u ", a->size);
//		_printState();


#ifdef CUSTOM_ALLOCATOR_MEMGUARD
		size_t guardCount = a->size - (a->guardPtr - a->ptr);
		BYTE *guards = new BYTE[guardCount];
		cudaStream_t stream = 0;
		CudaShortcuts::cpyDeviceToHost<BYTE>( a->guardPtr, guards, guardCount, stream);
		DEBUG_HANDLE_ERROR(cudaStreamSynchronize(stream));
		for (int i = 0; i < guardCount; i ++)
			if (guards[i] != GUARD_VALUE)
			{
				fprintf (stderr, "ERROR: CORRUPTED BYTE GUARDS DETECTED\n");

				char ** messages = backtrace_symbols(a->backtrace, a->backtraceSize);

				// skip first stack frame (points here)
				for (int i = 1; i < a->backtraceSize && messages != NULL; ++i)
				{
					char *mangled_name = 0, *offset_begin = 0, *offset_end = 0;

					// find parantheses and +address offset surrounding mangled name
					for (char *p = messages[i]; *p; ++p)
					{
						if (*p == '(')
						{
							mangled_name = p;
						}
						else if (*p == '+')
						{
							offset_begin = p;
						}
						else if (*p == ')')
						{
							offset_end = p;
							break;
						}
					}

					// if the line could be processed, attempt to demangle the symbol
					if (mangled_name && offset_begin && offset_end &&
						mangled_name < offset_begin)
					{
						*mangled_name++ = '\0';
						*offset_begin++ = '\0';
						*offset_end++ = '\0';

						int status;
						char * real_name = abi::__cxa_demangle(mangled_name, 0, 0, &status);

						// if demangling is successful, output the demangled function name
						if (status == 0)
						{
							std::cerr << "[bt]: (" << i << ") " << messages[i] << " : "
									  << real_name << "+" << offset_begin << offset_end
									  << std::endl;

						}
						// otherwise, output the mangled function name
						else
						{
							std::cerr << "[bt]: (" << i << ") " << messages[i] << " : "
									  << mangled_name << "+" << offset_begin << offset_end
									  << std::endl;
						}
//						free(real_name);
					}
					// otherwise, print the whole line
					else
					{
						std::cerr << "[bt]: (" << i << ") " << messages[i] << std::endl;
					}
				}
				std::cerr << std::endl;

//				free(messages);

				exit(EXIT_FAILURE);
			}
		delete[] guards;
#endif

		a->free = true;

		if (h8Lazy && a->freeWhenReady)
			_h8Forget(a);

		// Clear any deferred-free state: alloc() may hand this record out again as an exact fit,
		// and a stale freeWhenReady/readyEvent would make _freeReadyAllocs() free it under its new owner.
		if (a->readyEvent != 0)
		{
			CudaReadyEventPool::instance().release(a->readyEvent);
			a->readyEvent = 0;
		}
		a->freeWhenReady = false;
		a->h8cls = 0; a->h8tid = NULL; a->h8stale = false;

		if (cache)
		{
			//Previous neighbor is free, concatenate
			if ( a->prev != NULL && a->prev->free)
			{
				//Resize and set pointer
				a->size += a->prev->size;
				a->ptr = a->prev->ptr;

				//Fetch secondary neighbor
				Alloc *ppL = a->prev->prev;

				//Remove primary neighbor
				if (ppL == NULL) //If the previous is first in chain
					first = a;
				else
					ppL->next = a;

				delete a->prev;

				//Attach secondary neighbor
				a->prev = ppL;
			}

			//Next neighbor is free, concatenate
			if ( a->next != NULL && a->next->free)
			{
				//Resize and set pointer
				a->size += a->next->size;

				//Fetch secondary neighbor
				Alloc *nnL = a->next->next;

				//Remove primary neighbor
				if (nnL != NULL)
					nnL->prev = a;
				delete a->next;

				//Attach secondary neighbor
				a->next = nnL;
			}
		}
		else
		{
			DEBUG_HANDLE_ERROR(cudaFree( a->ptr ));
			a->ptr = NULL;

			if ( a->prev != NULL)
				a->prev->next = a->next;
			else
				first = a->next; //This is the first link

			if ( a->next != NULL)
				a->next->prev = a->prev;

			delete a;
		}
	};

	void _setup()
	{
		first = new Alloc();
		first->prev = NULL;
		first->next = NULL;
		first->size = totalSize;
		first->free = true;

		if (totalSize > 0)
		{
			HANDLE_ERROR(cudaMalloc( (void**) &(first->ptr), totalSize));
			cache = true;
		}
		else
			cache = false;
	}

	void _clear()
	{
		h8Pending.clear();
		if (first->ptr != NULL)
			DEBUG_HANDLE_ERROR(cudaFree( first->ptr ));

		first->ptr = NULL;

		Alloc *a = first, *nL;

		while (a != NULL)
		{
			nL = a->next;
			delete a;
			a = nL;
		}
	}

	// ------------------------------------------------------------------------------------------------------------
	// H8-S2: per-thread, stream-ordered block cache (RELION_H8_TCACHE=0 disables).
	// [[EXP-H8-S2]]: the follower-wide mutex is taken ~144 times per particle-iteration (every AccPtr allocation and
	// deferred free), held 2.9 us on average (first-fit walk over ~74 regions plus event queries), and at --j 8 the
	// workers of a follower wait 68 thread-s per run on it (485 thread-s at --j 16). Each deferred free also records
	// an event and every 16th allocation polls the pending events (~160 event calls per particle).
	// A block freed by the thread that allocated it, on stream S, is kept in that thread's cache and handed out again
	// to the same thread for an allocation on the same stream S. Work queued on S after the reuse runs after all work
	// queued on S before the free, so the reuse needs neither the mutex nor a ready event (the deferred-free rule of
	// this allocator already assumes that every use of a block is ordered before the event recorded on S at the
	// free). Blocks are carved in quarter-octave size classes (at most 25% padding) so that varying sizes hit.
	// Bounded per thread (RELION_H8_TCACHE_MB, default 32 MB; blocks up to RELION_H8_TCACHE_MAXBLOCK_MB, default 4 MB;
	// at most 256 blocks, oldest evicted through the normal deferred free). When the pool cannot serve a request,
	// every thread returns its cached blocks to the pool (flush epoch) before the blocking recovery path runs.
	// Only in pooled mode; a cache belongs to one allocator generation (resize/clear/destruction invalidate it).
	struct H8TEntry { size_t cls; cudaStream_t stream; Alloc *a; };
	struct H8TCache
	{
		unsigned long long gen;
		unsigned flushSeen;
		size_t bytes;
		std::vector<H8TEntry> v;
		H8TCache() : gen(0), flushSeen(0), bytes(0) {}
	};
	unsigned long long h8gen;
	std::atomic<unsigned> h8flushEpoch{0};

	static unsigned long long h8NextGen()
	{
		static std::atomic<unsigned long long> g(0);
		return ++g;
	}
	static bool h8TcOn()
	{
		static const bool on = !(getenv("RELION_H8_TCACHE") != NULL && getenv("RELION_H8_TCACHE")[0] == '0');
		return on;
	}
	static size_t h8TcCap()
	{
		static const size_t v = (size_t) ((getenv("RELION_H8_TCACHE_MB") != NULL) ? atoi(getenv("RELION_H8_TCACHE_MB")) : 32) << 20;
		return v;
	}
	static size_t h8TcMaxBlock()
	{
		static const size_t v = (size_t) ((getenv("RELION_H8_TCACHE_MAXBLOCK_MB") != NULL) ? atoi(getenv("RELION_H8_TCACHE_MAXBLOCK_MB")) : 4) << 20;
		return v;
	}
	static const void *h8Tid()
	{
		static thread_local char marker;
		return &marker;
	}
	// Thread-local caches, one per allocator generation in use by this thread (normally one). Generations are unique,
	// so a cache of a destroyed or resized pool is never matched again; its records are never dereferenced.
	H8TCache &h8Mine()
	{
		static thread_local std::vector<H8TCache> caches;
		if (caches.capacity() < 8)
			caches.reserve(8);   // references stay valid (at most 4 caches are kept)
		for (size_t i = 0; i < caches.size(); i++)
			if (caches[i].gen == h8gen)
				return caches[i];
		if (caches.size() >= 4)
			caches.erase(caches.begin());   // oldest generation
		caches.push_back(H8TCache());
		caches.back().gen = h8gen;
		caches.back().flushSeen = h8flushEpoch.load(std::memory_order_relaxed);
		return caches.back();
	}
	size_t h8Class(size_t bytes) const
	{
		size_t c;
		if (bytes <= 8192)
			c = bytes;
		else
		{
			int k = 63 - __builtin_clzll((unsigned long long) bytes);
			size_t step = (size_t) 1 << (k - 2);
			c = ((bytes + step - 1) / step) * step;
		}
		return ((c + alignmentSize - 1) / alignmentSize) * alignmentSize;
	}
	// Return every cached block of this thread to the pool through the normal deferred free (fresh event on the
	// stream it was last used on).
	void h8FlushMine(H8TCache &tc)
	{
		if (tc.v.empty()) return;
		H8StatLock ml(&mutex);
		for (size_t i = 0; i < tc.v.size(); i++)
		{
			Alloc *a = tc.v[i].a;
			a->markReadyEvent(tc.v[i].stream);
			if (h8Lazy && !a->freeWhenReady && !a->free)
				h8Pending.push_back(a);
			a->freeWhenReady = true;
		}
		if (H8LockStats::get().on) H8LockStats::get().tc_flushes += tc.v.size();
		tc.v.clear();
		tc.bytes = 0;
	}
	void h8CheckFlush(H8TCache &tc)
	{
		unsigned e = h8flushEpoch.load(std::memory_order_relaxed);
		if (e != tc.flushSeen)
		{
			h8FlushMine(tc);
			tc.flushSeen = e;
		}
	}

public:

	// AccPtr device allocation on `stream` (H8-S2).
	Alloc* allocCached(size_t requestedSize, cudaStream_t stream)
	{
		if (!h8TcOn() || !cache || requestedSize == 0 || requestedSize > h8TcMaxBlock())
		{
			if (H8LockStats::get().on) H8LockStats::get().tc_bypass++;
			return alloc(requestedSize);
		}
		const size_t cls = h8Class(requestedSize);
		H8TCache &tc = h8Mine();
		h8CheckFlush(tc);
		for (size_t i = tc.v.size(); i-- > 0; )
			if (tc.v[i].cls == cls && tc.v[i].stream == stream)
			{
				Alloc *a = tc.v[i].a;
				tc.v.erase(tc.v.begin() + i);
				tc.bytes -= a->size;
				a->h8stale = (a->readyEvent != 0);
				if (H8LockStats::get().on) H8LockStats::get().tc_hits++;
				return a;
			}
		if (H8LockStats::get().on) H8LockStats::get().tc_misses++;
		Alloc *a = NULL;
		{
			H8StatLock ml(&mutex);
			a = _alloc(cls, false, 0);   // non-fatal: NULL when the pool cannot serve the class size now
		}
		if (a == NULL)
		{
			// pool pressure: every thread returns its cached blocks, then the original (blocking) path runs
			h8flushEpoch.fetch_add(1, std::memory_order_relaxed);
			h8FlushMine(tc);
			tc.flushSeen = h8flushEpoch.load(std::memory_order_relaxed);
			for (int i = 0; i < 20 && a == NULL; i++)
			{
				usleep(1000);   // without the mutex: the other threads flush at their next allocator call
				H8StatLock ml(&mutex);
				a = _alloc(requestedSize, false, 0);
			}
			if (a == NULL)
				return alloc(requestedSize);
			return a;   // exact size, not cacheable
		}
		a->h8cls = cls;
		a->h8tid = h8Tid();
		return a;
	}

	// AccPtr deferred free on `stream` (H8-S2). keepRecorded: keep a ready event the owner recorded explicitly.
	void deferFreeCached(Alloc* a, cudaStream_t stream, bool keepRecorded)
	{
		if (h8TcOn() && cache && a->h8cls != 0 && a->h8tid == h8Tid() && a->size <= h8TcCap())
		{
			H8TCache &tc = h8Mine();
			h8CheckFlush(tc);
			// make room: evict the oldest entries through the normal deferred free
			while (!tc.v.empty() && (tc.bytes + a->size > h8TcCap() || tc.v.size() >= 256))
			{
				H8TEntry e = tc.v.front();
				tc.v.erase(tc.v.begin());
				tc.bytes -= e.a->size;
				if (H8LockStats::get().on) H8LockStats::get().tc_evicts++;
				deferFree(e.a, e.stream, false);
			}
			// An explicitly recorded ready event (keepRecorded) marks the end of the block's use on `stream`; any
			// later reuse is queued after it on the same stream, so the cached block needs no event of its own.
			tc.v.push_back(H8TEntry{a->h8cls, stream, a});
			tc.bytes += a->size;
			if (H8LockStats::get().on) H8LockStats::get().tc_pushes++;
			return;
		}
		deferFree(a, stream, keepRecorded);
	}

public:

	CudaCustomAllocator(size_t size, size_t alignmentSize):
		totalSize(size), alignmentSize(alignmentSize), first(0), cache(true)
	{
		_h8ReadEnv();
		_setup();
		h8gen = h8NextGen();

		omp_init_lock(&mutex);
	}

	void resize(size_t size)
	{
		H8StatLock ml(&mutex);
		_clear();
		totalSize = size;
		_setup();
		h8gen = h8NextGen();
	}


	// Shared allocation path (caller holds the mutex). fatal = true: production behaviour (wait for deferred frees,
	// CRITICAL on OOM). fatal = false (A2 tryAlloc): return NULL instead, and also when serving the request would
	// leave less than keepFree bytes free. Both paths share the guard-byte (CUSTOM_ALLOCATOR_MEMGUARD) and
	// activity-dump bookkeeping.
	Alloc* _alloc(size_t requestedSize, bool fatal, size_t keepFree)
	{
		bool h8Polled = (!h8Lazy || !fatal || (++h8Calls % h8PollEvery) == 0);
		if (h8Polled)
			_freeReadyAllocs();

//		printf("alloc: %u ", size);
//		_printState();

		size_t size = requestedSize;

#ifdef CUSTOM_ALLOCATOR_MEMGUARD
		//Ad byte-guards
		size += alignmentSize * GUARD_SIZE; //Ad an integer multiple of alignment size as byte guard size
#endif

#ifdef DUMP_CUSTOM_ALLOCATOR_ACTIVITY
		fprintf(stderr, " %.4f", 100.*(float)size/(float)totalSize);
#endif

		Alloc *newAlloc(NULL);

		if (cache)
		{
			size = ((size + alignmentSize - 1) / alignmentSize) * alignmentSize; //To prevent miss-aligned memory (integer arithmetic: float rounding returned undersized allocations above 16 MB)

			if (!fatal && (size == 0 || _getTotalFreeSpace() < size + keepFree))
				return NULL;

			Alloc *curAlloc = _getFirstSuitedFree(size);

			// H8 lazy mode: a skipped poll must not push a servable request into the blocking recovery path below.
			if (curAlloc == NULL && !h8Polled && _freeReadyAllocs())
				curAlloc = _getFirstSuitedFree(size);

			if (curAlloc == NULL && !fatal)
				return NULL;

			//If out of memory
			if (curAlloc == NULL)
			{
	#ifdef DEBUG_CUDA
				size_t spaceDiff = _getTotalFreeSpace();
	#endif
				//Try to recover before throwing error
				for (int i = 0; i <= ALLOC_RETRY; i ++)
				{
					if (_syncReadyEvents() && _freeReadyAllocs())
					{
						curAlloc = _getFirstSuitedFree(size); //Is there space now?
						if (curAlloc != NULL)
							break; //Success
					}
					else
						usleep(10000); // 10 ms, Order of magnitude of largest kernels
				}
	#ifdef DEBUG_CUDA
				spaceDiff =  _getTotalFreeSpace() - spaceDiff;
				printf("DEBUG_INFO: Out of memory handled by waiting for unfinished tasks, which freed %lu B.\n", spaceDiff);
	#endif

				//Did we manage to recover?
				if (curAlloc == NULL)
				{
					printf("ERROR: CudaCustomAllocator out of memory\n [requestedSpace:             %lu B]\n [largestContinuousFreeSpace: %lu B]\n [totalFreeSpace:             %lu B]\n",
							(unsigned long) size, (unsigned long) _getLargestContinuousFreeSpace(), (unsigned long) _getTotalFreeSpace());

					_printState();

					fflush(stdout);
					CRITICAL(ERRGPUCAOOM);
				}
			}

			if (curAlloc->size == size)
			{
				curAlloc->free = false;
				newAlloc = curAlloc;
			}
			else //Or curAlloc->size is smaller than size
			{
				//Setup new pointer
				newAlloc = new Alloc();
				newAlloc->next = curAlloc;
				newAlloc->ptr = curAlloc->ptr;
				newAlloc->size = size;
				newAlloc->free = false;

				//Modify old pointer
				curAlloc->ptr = &(curAlloc->ptr[size]);
				curAlloc->size -= size;

				//Insert new allocation region into chain
				if(curAlloc->prev == NULL) //If the first allocation region
					first = newAlloc;
				else
					curAlloc->prev->next = newAlloc;
				newAlloc->prev = curAlloc->prev;
				newAlloc->next = curAlloc;
				curAlloc->prev = newAlloc;
			}
		}
		else
		{
			if (!fatal)
				return NULL;   // tryAlloc only serves the cached pool
			newAlloc = new Alloc();
			newAlloc->size = size;
			newAlloc->free = false;
			DEBUG_HANDLE_ERROR(cudaMalloc( (void**) &(newAlloc->ptr), size));

			//Just add to start by replacing first
			newAlloc->next = first;
			first->prev = newAlloc;
			first = newAlloc;
		}

		newAlloc->h8cls = 0; newAlloc->h8tid = NULL; newAlloc->h8stale = false;

#ifdef CUSTOM_ALLOCATOR_MEMGUARD
		newAlloc->backtraceSize = backtrace(newAlloc->backtrace, 20);
		newAlloc->guardPtr = newAlloc->ptr + requestedSize;
		cudaStream_t stream = 0;
		CudaShortcuts::memInit<BYTE>( newAlloc->guardPtr, GUARD_VALUE, size - requestedSize, stream); //TODO switch to specialized stream
		DEBUG_HANDLE_ERROR(cudaStreamSynchronize(stream));
#endif

		return newAlloc;
	};

	Alloc* alloc(size_t requestedSize)
	{
		H8StatLock ml(&mutex);
		return _alloc(requestedSize, true, 0);
	}

	// A2: non-fatal allocation for optional (opt-in) work. Returns NULL instead of aborting when the pool cannot
	// serve `requestedSize` while keeping at least `keepFree` bytes free afterwards. Only for the cached pool.
	Alloc* tryAlloc(size_t requestedSize, size_t keepFree)
	{
		H8StatLock ml(&mutex);
		return _alloc(requestedSize, false, keepFree);
	}

	// A2: admission check without allocating: true if `bytes` spread over `nAllocs` allocations (each rounded up to
	// the alignment, plus guard bytes) could currently be served while keeping `keepFree` bytes free.
	bool canServe(size_t bytes, size_t nAllocs, size_t keepFree)
	{
		H8StatLock ml(&mutex);
		if (!cache)
			return true;
		_freeReadyAllocs();
		size_t need = bytes + nAllocs * alignmentSize;
#ifdef CUSTOM_ALLOCATOR_MEMGUARD
		need += nAllocs * alignmentSize * GUARD_SIZE;
#endif
		return _getTotalFreeSpace() >= need + keepFree && _getLargestContinuousFreeSpace() >= need;
	}

	// Deferred free published under the allocator mutex: records the ready event on `stream` (or keeps an already
	// recorded one when keepRecorded) and marks the allocation for release once the event has completed.
	// Replaces the unlocked a->markReadyEvent(); a->doFreeWhenReady() pair, whose writes raced with
	// _freeReadyAllocs()/_syncReadyEvents() reading readyEvent/freeWhenReady on other threads.
	void deferFree(Alloc* a, cudaStream_t stream, bool keepRecorded = false)
	{
		H8StatLock ml(&mutex);
		if (!keepRecorded || a->readyEvent == 0 || a->h8stale)
			a->markReadyEvent(stream);
		if (h8Lazy && !a->freeWhenReady && !a->free)
			h8Pending.push_back(a);
		a->freeWhenReady = true;
	}

	size_t getTotalSize() { return totalSize; }
	size_t getAlignmentSize() { return alignmentSize; }

	~CudaCustomAllocator()
	{
		{
			H8StatLock ml(&mutex);
			_clear();
		}
		omp_destroy_lock(&mutex);
	}

	//Thread-safe wrapper functions

	void free(Alloc* a)
	{
		H8StatLock ml(&mutex);
		_free(a);
	}

	void syncReadyEvents()
	{
		H8StatLock ml(&mutex);
		_syncReadyEvents();
	}

	void freeReadyAllocs()
	{
		H8StatLock ml(&mutex);
		_freeReadyAllocs();
	}

	size_t getTotalFreeSpace()
	{
		H8StatLock ml(&mutex);
		size_t size = _getTotalFreeSpace();
		return size;
	}

	size_t getTotalUsedSpace()
	{
		H8StatLock ml(&mutex);
		size_t size = _getTotalUsedSpace();
		return size;
	}

	size_t getNumberOfAllocs()
	{
		H8StatLock ml(&mutex);
		size_t size = _getNumberOfAllocs();
		return size;
	}

	size_t getLargestContinuousFreeSpace()
	{
		H8StatLock ml(&mutex);
		size_t size = _getLargestContinuousFreeSpace();
		return size;
	}

	void printState()
	{
		H8StatLock ml(&mutex);
		_printState();
	}
};
//

#endif
