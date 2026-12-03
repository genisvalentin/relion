#ifndef BB5_PINNED_H_
#define BB5_PINNED_H_
#include <cuda_runtime.h>
#include <cstring>
#include <cstdlib>
#include "src/acc/cuda/cuda_settings.h"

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

namespace bb5 {
// true if the copy was issued through a staging slot
inline bool h2d(void *d, const void *h, size_t bytes, cudaStream_t stream)
{
	if (bytes < kMin || bytes > kMax || !on() || !pageable(h)) return false;
	Slot *s = slot(bytes);
	if (!s) return false;
	std::memcpy(s->p, h, bytes);
	DEBUG_HANDLE_ERROR(cudaMemcpyAsync(d, s->p, bytes, cudaMemcpyHostToDevice, stream));
	DEBUG_HANDLE_ERROR(cudaEventRecord(s->ev, stream));
	s->pending = true;
	return true;
}
inline bool d2h(void *h, const void *d, size_t bytes, cudaStream_t stream)
{
	if (bytes < kMin || bytes > kMax || !on() || !pageable(h)) return false;
	Slot *s = slot(bytes);
	if (!s) return false;
	DEBUG_HANDLE_ERROR(cudaMemcpyAsync(s->p, d, bytes, cudaMemcpyDeviceToHost, stream));
	DEBUG_HANDLE_ERROR(cudaEventRecord(s->ev, stream));
	DEBUG_HANDLE_ERROR(cudaEventSynchronize(s->ev));
	std::memcpy(h, s->p, bytes);
	return true;
}
} // namespace bb5
#endif
