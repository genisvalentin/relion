#ifndef I93_ACTPX_CUH_
#define I93_ACTPX_CUH_
/*
 * I93-P1: active-pixel lists. About 21.5% of every 2D half-transform window (N x (N/2+1)) lies outside the resolution
 * circle (Mresol = -1 there, so Minvsigma2 = 0 and the weighted sums of those pixels are never read) or outside the
 * back-projection radius. Kernels that assign one pixel per thread still schedule those pixels as idle lanes. An
 * active list holds only the pixels a kernel can use; the kernel maps thread slot -> list[slot] and computes every
 * pixel exactly as before.
 *
 * RELION_I93_ACTPX: bit mask of the kernels that use the lists (default 1 = BP8). 0 = off (stock pixel grid).
 *
 * Lists are built on the host from the kernel's own coordinate mapping and a conservative predicate, cached per
 * (device, kind, geometry) for the life of the process (a few KB each), and uploaded once with cudaMalloc/cudaMemcpy.
 */
#include <cuda_runtime.h>
#include <cstdlib>
#include <cstdio>
#include <cstring>
#include <cmath>
#include <map>
#include <mutex>
#include <tuple>
#include <vector>

namespace i93 {

inline int actpxMask()
{
	static const int v = [] { const char *e = std::getenv("RELION_I93_ACTPX"); return (e != nullptr && *e) ? std::atoi(e) : 1; }();
	return v;
}
inline bool actpxBP8() { return (actpxMask() & 1) != 0; }

struct ActList { const unsigned *d = nullptr; unsigned n = 0; };

struct ActCache
{
	std::mutex mu;
	std::map<std::tuple<int, int, unsigned, unsigned, long long, unsigned>, ActList> lists;
	unsigned long long builds = 0, pixels_total = 0, active_total = 0;
	~ActCache()
	{
		if (builds > 0)
			std::fprintf(stderr, "I93_ACTPX summary: %llu lists, %llu of %llu pixels active (RELION_I93_ACTPX=%d)\n",
			             builds, active_total, pixels_total, actpxMask());
	}
};
inline ActCache &actCache() { static ActCache c; return c; }

// BP8 (cuda_kernel_backproject3D_bp8): x = px % img_x, y = px / img_x, y > img_y/2 -> y - img_y. A pixel can only pass
// the per-orientation radius test (xp^2 + yp^2 + zp^2 <= max_r2 * pad^2, rotation preserving |(x,y)| up to float
// rounding) if (x^2 + y^2) pad^2 <= max_r2 pad^2. The list keeps every pixel with (x^2 + y^2) pad^2 <=
// 1.01 max_r2 pad^2 + 4 (double), a superset of the kernel's own conservative skip (1.001, + 2), so every pixel that can
// contribute is present, in increasing pixel order.
inline ActList bp8List(unsigned img_x, unsigned img_y, int max_r2, float pad)
{
	int dev = 0;
	cudaGetDevice(&dev);
	unsigned padbits;
	std::memcpy(&padbits, &pad, sizeof(padbits));
	const auto key = std::make_tuple(dev, 1, img_x, img_y, (long long)max_r2, padbits);
	ActCache &c = actCache();
	std::lock_guard<std::mutex> lk(c.mu);
	auto it = c.lists.find(key);
	if (it != c.lists.end())
		return it->second;
	std::vector<unsigned> v;
	const double p2 = (double)pad * (double)pad, lim = 1.01 * (double)max_r2 * p2 + 4.;
	const unsigned np = img_x * img_y;
	for (unsigned px = 0; px < np; px++)
	{
		const long x = px % img_x;
		long y = px / img_x;
		if (y > (long)(img_y / 2))
			y -= img_y;
		if ((double)(x * x + y * y) * p2 <= lim)
			v.push_back(px);
	}
	ActList a;
	a.n = (unsigned)v.size();
	if (a.n > 0)
	{
		unsigned *d = nullptr;
		if (cudaMalloc(&d, a.n * sizeof(unsigned)) != cudaSuccess ||
		    cudaMemcpy(d, v.data(), a.n * sizeof(unsigned), cudaMemcpyHostToDevice) != cudaSuccess)
		{
			cudaGetLastError();
			if (d) cudaFree(d);
			return ActList();   // fall back to the stock pixel grid
		}
		a.d = d;
	}
	c.lists[key] = a;
	if (c.builds == 0)
		std::fprintf(stderr, "I93_ACTPX BP8 active-pixel list on (first: %u of %u pixels, %ux%u, max_r2 %d, pad %g) "
		             "[opt-out: RELION_I93_ACTPX=0]\n", a.n, np, img_x, img_y, max_r2, (double)pad);
	c.builds++; c.pixels_total += np; c.active_total += a.n;
	return a;
}

} // namespace i93
#endif
