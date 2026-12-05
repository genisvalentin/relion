#ifndef H8_LOCKSTEP_H_
#define H8_LOCKSTEP_H_
// H7-S8 lockstep particle groups (testbed). Design: vault Issues/H7.md, section "H7-S8".
//
// In local-search iterations every E-step worker thread runs a group of B fibers: stackful ucontext coroutines on the
// worker's own OS thread. Each fiber owns an MlOptimiserCuda instance and runs the unchanged per-particle code, and
// all fibers of a group submit to the worker's per-thread stream. At every blocking point of the per-particle path a
// fiber parks: it yields to the group scheduler instead of waiting. When no fiber of the wave can continue, the
// scheduler synchronises once for the whole group and resumes the parked fibers. Device-to-host copies are deferred
// into a per-fiber pinned slot and completed after that synchronisation, so callers keep blocking semantics while
// B fibers share one host-device round trip.
//
// RELION_H7_LOCKSTEP=B (B >= 2) enables the groups; 0, 1 or unset = off (the per-particle path is unchanged).
// Outside a fiber body every hook below is a single thread-local load.
#include <cuda_runtime.h>
#include <cstddef>

namespace h8 {

struct Fiber;

// Non-null only while a fiber body runs on this thread.
inline thread_local Fiber *tl_fiber = nullptr;

// Fibers per worker from RELION_H7_LOCKSTEP (0 = off).
int groupSize();

void parkSlow(Fiber *f, cudaStream_t s);

// Call before a blocking wait on stream s (stream or event synchronisation). In a fiber this returns after the
// group synchronisation, when all work queued on s so far has completed; the wait that follows returns at once.
inline void park(cudaStream_t s)
{
	Fiber *f = tl_fiber;
	if (f != nullptr)
		parkSlow(f, s);
}

inline Fiber *current() { return tl_fiber; }

// Stream synchronisation. In a fiber: the group's shared round, after which all work queued so far on the worker's
// stream (and on s) has completed; the real call is not made, because a new round may already have gated the
// stream (RELION_H7_GATE). Otherwise: cudaStreamSynchronize.
inline cudaError_t streamSync(cudaStream_t s)
{
	Fiber *f = tl_fiber;
	if (f != nullptr)
	{
		parkSlow(f, s);
		return cudaSuccess;
	}
	return cudaStreamSynchronize(s);
}

// Fiber mode only: device-to-host copy of n bytes with blocking semantics, shared round trip.
cudaError_t d2hDeferred(Fiber *f, void *h, const void *d, size_t n, cudaStream_t s);

// Fiber mode only: a pinned staging buffer of n bytes for a host-to-device copy on the worker's per-thread stream,
// valid until the next group synchronisation (when every copy queued before it has completed).
void *h2dStage(Fiber *f, size_t n);

// Host-to-device copy: in a fiber, through the fiber's pinned staging arena (asynchronous, never waits for the
// driver's pageable staging); otherwise a plain cudaMemcpyAsync.
inline cudaError_t h2dAsync(void *d, const void *h, size_t n, cudaStream_t s)
{
	Fiber *f = tl_fiber;
	if (f != nullptr && n > 0 && (s == 0 || s == cudaStreamPerThread))
	{
		void *p = h2dStage(f, n);
		if (p != nullptr)
		{
			__builtin_memcpy(p, h, n);
			return cudaMemcpyAsync(d, p, n, cudaMemcpyHostToDevice, s);
		}
	}
	return cudaMemcpyAsync(d, h, n, cudaMemcpyHostToDevice, s);
}

// Fiber-local instance of a thread_local object that lives across park points (one per fiber, keyed by the
// thread_local object's address; destroyed with the group). Outside a fiber: the thread_local object itself.
void *flsSlow(Fiber *f, const void *key, void *(*make)(), void (*del)(void *));
template <class T>
inline T &local(T &tl)
{
	Fiber *f = tl_fiber;
	if (f == nullptr)
		return tl;
	return *(T *) flsSlow(f, (const void *) &tl, []() -> void * { return new T(); }, [](void *p) { delete (T *) p; });
}

// H7-S8 slice 2: collective launch sites. At a site every fiber of a wave registers the arguments of the launch it
// would make (a trivially copyable struct of argBytes) and yields. When no fiber can continue, the scheduler calls
// launch(args, n, stream) once for the n registered members, in registration order, on the worker's per-thread
// stream, and resumes them. A member's earlier work is queued before the launch and its later work after it, so
// every member keeps its own stream order. Sites are static objects; checkMode() selects the per-member check.
struct Site
{
	const char *name;
	size_t argBytes;
	void (*launch)(const void *args, int n, cudaStream_t s);
};

int collectivesOn();   // RELION_H7_COLLECTIVE: 0 = off, 1 = on (default when lockstep is on), 2 = on + check mode

bool collectiveSlow(Fiber *f, const Site *site, const void *args);

// Returns true when the launch was taken over by the group (the caller must not launch); false outside a fiber or
// with collectives off (the caller launches as usual).
inline bool collective(const Site *site, const void *args)
{
	Fiber *f = tl_fiber;
	return f != nullptr && collectiveSlow(f, site, args);
}

} // namespace h8
#endif
