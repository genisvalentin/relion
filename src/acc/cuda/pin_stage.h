#ifndef RELION_CUDA_PIN_STAGE_H_
#define RELION_CUDA_PIN_STAGE_H_
/*
 * I58: opt-in pinned staging for host<->device copies issued through the CUDA copy
 * funnels (CudaShortcuts::cpyHostToDevice/cpyDeviceToHost(...,stream) and
 * cudaCpyHostToDevice/cudaCpyDeviceToHost(...,stream)), i.e. every AccPtr cpToDevice /
 * cpToHost / getAccValueAt on the CUDA path.
 *
 * RELION_PIN_STAGE=1 enables it; unset/0 => the funnels call cudaMemcpyAsync exactly as before.
 *
 * Semantics (must equal the pageable path it replaces):
 *  - H2D: the pageable cudaMemcpyAsync returns once the source has been consumed (copied into a
 *    driver staging buffer), so callers may overwrite or free the source right after the call.
 *    Here: memcpy(source -> pinned slot) on the calling thread, cudaMemcpyAsync(slot -> device)
 *    on the same stream, cudaEventRecord(slot event, stream). The slot is reused only after
 *    that event has completed. The source is never referenced after return.
 *  - D2H into pageable memory: the pageable cudaMemcpyAsync returns only once the copy has
 *    completed (it waits for prior work on the stream). Here: cudaMemcpyAsync(device -> pinned
 *    slot, stream), cudaStreamSynchronize(stream), memcpy(slot -> destination) before return.
 *    The destination is therefore valid exactly when it was valid before (at return).
 * Copies smaller than RELION_PIN_STAGE_MIN (default 32768 B) or larger than RELION_PIN_STAGE_MAX
 * (default 16 MiB, keeps the one-off projector/backprojector transfers on the old path) and any
 * copy for which a pinned slot cannot be allocated take the unchanged pageable path.
 *
 * Arena: one per (host thread, device), held by the thread, registered globally. Slots are
 * cudaHostAlloc'ed on first use, grown on demand (power of two), and freed by releaseAll(),
 * which the optimiser calls at the end of every expectation after the worker threads joined.
 */
#include <cuda_runtime.h>
#include <atomic>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <mutex>
#include <vector>

namespace PinStage
{

inline size_t envSize(const char *name, size_t def)
{
	const char *e = getenv(name);
	if (e == NULL || *e == '\0') return def;
	return (size_t) strtoull(e, NULL, 10);
}

inline bool enabled()
{
	static const bool on = []() { const char *e = getenv("RELION_PIN_STAGE"); return e != NULL && atoi(e) == 1; }();
	return on;
}

inline size_t minBytes() { static const size_t v = envSize("RELION_PIN_STAGE_MIN", 32768); return v; }
inline size_t maxBytes() { static const size_t v = envSize("RELION_PIN_STAGE_MAX", (size_t) 16 << 20); return v; }
inline size_t maxSlots() { static const size_t v = envSize("RELION_PIN_STAGE_SLOTS", 16); return v < 1 ? 1 : v; }

struct Stats
{
	std::atomic<unsigned long long> h2d{0}, h2d_bytes{0}, d2h{0}, d2h_bytes{0},
		waits{0}, allocs{0}, alloc_bytes{0}, fallbacks{0};
};

inline Stats &stats() { static Stats *s = new Stats; return *s; }

struct Slot
{
	char *p = NULL;
	size_t cap = 0;
	cudaEvent_t ev = NULL;
	bool pending = false;
};

struct Arena
{
	int device = -1;
	std::vector<Slot> ring;   // H2D slots, FIFO: ring[next] is the oldest submission
	size_t next = 0;
	Slot d2h;                 // D2H slot, never pending when d2h() returns
	bool broken = false;      // a pinned allocation failed: use the pageable path from now on
};

struct Registry
{
	std::mutex m;
	std::vector<Arena*> arenas;
};

inline Registry &registry() { static Registry *r = new Registry; return *r; }

inline void fatal(cudaError_t err, const char *what)
{
	fprintf(stderr, "PIN_STAGE fatal: %s: %s\n", what, cudaGetErrorString(err));
	fflush(stderr);
	abort();
}

inline Arena *arena()
{
	thread_local std::vector<Arena*> mine;   // indexed by device
	int dev = 0;
	if (cudaGetDevice(&dev) != cudaSuccess) return NULL;
	if ((size_t) dev >= mine.size()) mine.resize(dev + 1, NULL);
	if (mine[dev] == NULL)
	{
		Arena *a = new Arena;   // owned by the registry for the life of the process (tiny)
		a->device = dev;
		Registry &r = registry();
		std::lock_guard<std::mutex> lk(r.m);
		r.arenas.push_back(a);
		mine[dev] = a;
	}
	return mine[dev];
}

inline size_t roundCap(size_t bytes)
{
	size_t c = 65536;
	while (c < bytes) c <<= 1;
	return c;
}

// Ensure s (not pending) holds at least `bytes`; false if the pinned allocation failed.
inline bool ensureCap(Arena *a, Slot &s, size_t bytes)
{
	if (s.cap >= bytes && s.p != NULL) return true;
	if (s.p != NULL) { cudaFreeHost(s.p); s.p = NULL; s.cap = 0; }
	size_t cap = roundCap(bytes);
	void *p = NULL;
	if (cudaHostAlloc(&p, cap, cudaHostAllocPortable) != cudaSuccess || p == NULL)
	{
		cudaGetLastError();
		a->broken = true;
		return false;
	}
	s.p = (char*) p;
	s.cap = cap;
	stats().allocs++;
	stats().alloc_bytes += cap;
	return true;
}

// Returns a free H2D slot of at least `bytes` (ring order), waiting on the oldest if all are busy.
inline Slot *acquireH2D(Arena *a, size_t bytes)
{
	size_t idx = a->next;
	if (!a->ring.empty())
	{
		Slot &old = a->ring[idx];
		if (old.pending)
		{
			cudaError_t q = cudaEventQuery(old.ev);
			if (q == cudaSuccess) old.pending = false;
			else if (q != cudaErrorNotReady) fatal(q, "cudaEventQuery");
		}
	}
	if (a->ring.empty() || (a->ring[idx].pending && a->ring.size() < maxSlots()))
	{
		// insert a new slot just before the oldest one; it becomes the newest after use
		Slot s;
		cudaError_t e = cudaEventCreateWithFlags(&s.ev, cudaEventDisableTiming);
		if (e != cudaSuccess) fatal(e, "cudaEventCreateWithFlags");
		if (a->ring.empty()) idx = 0;
		a->ring.insert(a->ring.begin() + idx, s);
	}
	Slot &s = a->ring[idx];
	if (s.pending)
	{
		stats().waits++;
		cudaError_t e = cudaEventSynchronize(s.ev);
		if (e != cudaSuccess) fatal(e, "cudaEventSynchronize");
		s.pending = false;
	}
	if (!ensureCap(a, s, bytes)) return NULL;
	a->next = (idx + 1) % a->ring.size();
	return &s;
}

// Staged H2D. Returns false if the caller must use the original pageable path.
// static (internal linkage): each TU keeps its own --default-stream mode for the stream-taking
// calls (an inline definition chosen from a .cpp TU would call the legacy-stream entry points).
static inline bool h2d(void *dst, const void *src, size_t bytes, cudaStream_t stream)
{
	if (!enabled() || bytes < minBytes() || bytes > maxBytes()) return false;
	Arena *a = arena();
	if (a == NULL || a->broken) { stats().fallbacks++; return false; }
	Slot *s = acquireH2D(a, bytes);
	if (s == NULL) { stats().fallbacks++; return false; }
	memcpy(s->p, src, bytes);
	cudaError_t e = cudaMemcpyAsync(dst, s->p, bytes, cudaMemcpyHostToDevice, stream);
	if (e != cudaSuccess) fatal(e, "cudaMemcpyAsync H2D (staged)");
	e = cudaEventRecord(s->ev, stream);
	if (e != cudaSuccess) fatal(e, "cudaEventRecord (staged)");
	s->pending = true;
	stats().h2d++;
	stats().h2d_bytes += bytes;
	return true;
}

// Staged D2H into pageable memory, blocking like the pageable cudaMemcpyAsync it replaces.
static inline bool d2h(void *dst, const void *src, size_t bytes, cudaStream_t stream)
{
	if (!enabled() || bytes < minBytes() || bytes > maxBytes()) return false;
	Arena *a = arena();
	if (a == NULL || a->broken) { stats().fallbacks++; return false; }
	if (!ensureCap(a, a->d2h, bytes)) { stats().fallbacks++; return false; }
	cudaError_t e = cudaMemcpyAsync(a->d2h.p, src, bytes, cudaMemcpyDeviceToHost, stream);
	if (e != cudaSuccess) fatal(e, "cudaMemcpyAsync D2H (staged)");
	e = cudaStreamSynchronize(stream);
	if (e != cudaSuccess) fatal(e, "cudaStreamSynchronize (staged D2H)");
	memcpy(dst, a->d2h.p, bytes);
	stats().d2h++;
	stats().d2h_bytes += bytes;
	return true;
}

// Free every arena's pinned memory. Call only while no thread issues staged copies
// (end of expectation, after the worker threads joined). Arena objects stay registered
// (empty) so the threads' cached pointers remain valid and re-grow on next use.
inline void releaseAll(const char *where)
{
	if (!enabled()) return;
	Registry &r = registry();
	std::lock_guard<std::mutex> lk(r.m);
	int cur = 0;
	cudaGetDevice(&cur);
	size_t freed = 0;
	for (Arena *a : r.arenas)
	{
		if (a->ring.empty() && a->d2h.p == NULL) continue;
		cudaSetDevice(a->device);
		for (Slot &s : a->ring)
		{
			if (s.pending) cudaEventSynchronize(s.ev);
			if (s.p) { cudaFreeHost(s.p); freed += s.cap; }
			if (s.ev) cudaEventDestroy(s.ev);
		}
		a->ring.clear();
		a->next = 0;
		if (a->d2h.p) { cudaFreeHost(a->d2h.p); freed += a->d2h.cap; }
		a->d2h = Slot();
	}
	cudaSetDevice(cur);
	cudaGetLastError();
	Stats &st = stats();
	fprintf(stderr, "PIN_STAGE_STATS where=%s arenas=%zu h2d=%llu h2d_bytes=%llu d2h=%llu d2h_bytes=%llu waits=%llu allocs=%llu alloc_bytes=%llu fallbacks=%llu freed_bytes=%zu min=%zu max=%zu slots=%zu\n",
		where, r.arenas.size(), st.h2d.load(), st.h2d_bytes.load(), st.d2h.load(), st.d2h_bytes.load(),
		st.waits.load(), st.allocs.load(), st.alloc_bytes.load(), st.fallbacks.load(), freed,
		minBytes(), maxBytes(), maxSlots());
	fflush(stderr);
}

} // namespace PinStage

#endif
