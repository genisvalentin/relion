#ifndef H14_CACHE_H_
#define H14_CACHE_H_
// H14-S1: device-resident particle images.
//
// With --preread_images every follower holds its particles in host RAM (float), and every E-step uploads each
// particle's full-size image again (FIX-BG-L3: 256 KB per particle and iteration, 47 us of the ~6 GB/s link in the
// GPU-bound local loop, plus a float -> double -> float host round trip). Here a follower keeps the float images of its
// preread particles in one device buffer that lives for the whole run: the first E-step that processes a particle
// fills its slot from the uploaded image (device-to-device, before any kernel modifies it), every later E-step copies
// the slot instead of uploading. The values are the uploaded floats themselves, so results are bitwise unchanged.
//
// The buffer is reserved once, before the first E-step's GPU pool is sized, so every pool sizes itself on the memory
// that is left. Budget: RELION_H14_IMGCACHE_MB (MB per follower), default 20% of the device memory share of one
// follower (total / followers on the device); when the preread set does not fit, only the first particles (in
// particle order) get slots. RELION_H14_IMGCACHE=0 disables the cache, =2 also uploads the host image on every hit
// and aborts unless the cached copy is bitwise identical.
//
// Host-only header (included by ml_optimiser_mpi.cpp and the CUDA E-step code).

#include <cuda_runtime.h>
#include <atomic>
#include <cstdio>
#include <cstdlib>
#include <vector>

namespace h14
{

inline int imgCacheMode()
{
	static const int m = [] { const char *e = std::getenv("RELION_H14_IMGCACHE"); return (e != NULL && *e) ? std::atoi(e) : 1; }();
	return m;
}

struct ImageCache
{
	bool decided = false;          // reserve() ran (once per process)
	float *d = NULL;               // nslots x slot_elems floats
	size_t slot_elems = 0;
	size_t nslots = 0;
	std::vector<int> slot;         // per part_id: slot or -1
	std::vector<int> fill_iter;    // per slot: E-step iteration whose fill was enqueued, -1 = empty
	std::atomic<long> hits{0}, fills{0}, other{0};   // per E-step, printed and reset at the next E-step set-up
	bool active() const { return d != NULL; }
};

inline ImageCache &imageCache()
{
	static ImageCache c;
	return c;
}

// Reserve the buffer (once per process). sizes[p] = float elements of particle p's preread image (0 = not preread).
// Returns the number of slots.
inline size_t imageCacheReserve(const std::vector<size_t> &sizes, int followers_on_device, int rank)
{
	ImageCache &c = imageCache();
	if (c.decided)
		return c.nslots;
	c.decided = true;
	if (imgCacheMode() == 0)
		return 0;
	size_t elems = 0, cnt = 0;
	for (size_t p = 0; p < sizes.size(); p++)
	{
		if (sizes[p] == 0)
			continue;
		if (elems == 0)
			elems = sizes[p];
		else if (sizes[p] != elems)
		{
			fprintf(stderr, "H14_IMGCACHE rank=%d off: preread images differ in size\n", rank);
			return 0;
		}
		cnt++;
	}
	if (cnt == 0)
		return 0;
	size_t mem_free = 0, mem_total = 0;
	if (cudaMemGetInfo(&mem_free, &mem_total) != cudaSuccess)
	{
		cudaGetLastError();
		return 0;
	}
	size_t budget = (size_t) (0.2 * (double) mem_total / (double) (followers_on_device > 0 ? followers_on_device : 1));
	const char *e = std::getenv("RELION_H14_IMGCACHE_MB");
	if (e != NULL && *e)
		budget = (size_t) std::atoll(e) * 1048576;
	const size_t slot_bytes = elems * sizeof(float);
	size_t n = budget / slot_bytes;
	if (n > cnt)
		n = cnt;
	if (n == 0)
		return 0;
	if (cudaMalloc((void **) &c.d, n * slot_bytes) != cudaSuccess)
	{
		cudaGetLastError();
		c.d = NULL;
		fprintf(stderr, "H14_IMGCACHE rank=%d off: cudaMalloc of %.0f MB failed\n", rank, n * slot_bytes / 1048576.0);
		return 0;
	}
	c.slot.assign(sizes.size(), -1);
	size_t k = 0;
	for (size_t p = 0; p < sizes.size() && k < n; p++)
		if (sizes[p] != 0)
			c.slot[p] = (int) k++;
	c.fill_iter.assign(n, -1);
	c.slot_elems = elems;
	c.nslots = n;
	fprintf(stderr, "H14_IMGCACHE rank=%d slots %zu of %zu preread particles, %.0f MB (budget %.0f MB, free before %.0f MB)\n",
			rank, n, cnt, n * slot_bytes / 1048576.0, budget / 1048576.0, mem_free / 1048576.0);
	return n;
}

} // namespace h14

#endif
