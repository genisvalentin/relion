#ifndef H7_PINNED_H_
#define H7_PINNED_H_
// H7-S3a: per-call pinned host staging for asynchronous readbacks in the particle pipeline. A small process-wide pool
// (one set per concurrently active worker thread, grown on demand, never freed before exit).
// RELION_H7_FTASYNC=0 keeps the blocking readbacks in getFourierTransformsAndCtfs.
#include <cuda_runtime.h>
#include <cstdlib>
#include <mutex>
#include <vector>
#include "src/error.h"

namespace h7 {
struct PinnedSet { char *p = nullptr; size_t cap = 0; };
inline std::mutex &poolMu() { static std::mutex m; return m; }
inline std::vector<PinnedSet *> &pool() { static std::vector<PinnedSet *> v; return v; }
inline PinnedSet *acquire(size_t bytes)
{
	PinnedSet *s = nullptr;
	{
		std::lock_guard<std::mutex> g(poolMu());
		if (!pool().empty()) { s = pool().back(); pool().pop_back(); }
	}
	if (!s) s = new PinnedSet();
	if (s->cap < bytes)
	{
		if (s->p) cudaFreeHost(s->p);
		const size_t nc = bytes + bytes / 4 + 4096;
		if (cudaHostAlloc((void **)&s->p, nc, cudaHostAllocPortable) != cudaSuccess)
			REPORT_ERROR("H7: cudaHostAlloc failed for the pinned staging buffer");
		s->cap = nc;
	}
	return s;
}
inline void release(PinnedSet *s)
{
	std::lock_guard<std::mutex> g(poolMu());
	pool().push_back(s);
}
inline bool ftAsyncOn()
{
	static const bool on = [] { const char *e = std::getenv("RELION_H7_FTASYNC"); return !(e != nullptr && e[0] == '0'); }();
	return on;
}
inline size_t align256(size_t b) { return (b + 255) & ~(size_t)255; }
} // namespace h7
#endif
