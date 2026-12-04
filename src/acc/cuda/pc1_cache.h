#ifndef PC1_CACHE_H_
#define PC1_CACHE_H_
// PC1: per-thread cache of the fine-pass reference projections of the current particle, reused by the weighted
// average (wavg) of the same particle. Both run on the same class stream of the same worker thread, in that order,
// with the same projector, orientation list (FineProjectionData) and pixel mapping, so a cached value is bitwise the
// value wavg would compute. A per-orientation stamp marks which orientations the current particle's fine pass has
// projected; wavg projects itself for any other orientation. Single class, single image only.
// RELION_PC1=0 disables; RELION_PC1_CHECK=1 makes wavg compute both and count bitwise mismatches;
// RELION_PC1_MAX_MB (default 256) caps the per-thread buffer.
#include <cstdlib>
#include <cstdio>
#include <atomic>
#include <cuda_runtime.h>

struct PC1Ctx
{
	float *proj = nullptr;      // [orientation][pixel][re, im]
	unsigned *stamp = nullptr;  // [orientation]
	size_t cap_floats = 0;
	size_t cap_orient = 0;
	unsigned cur = 0;
	unsigned image_size = 0;
	unsigned norient = 0;
	bool armed = false;
	unsigned long long *d_mism = nullptr;   // RELION_PC1_CHECK counter
};

inline PC1Ctx &pc1() { static thread_local PC1Ctx c; return c; }
inline bool pc1Enabled() { static const bool v = !(std::getenv("RELION_PC1") != nullptr && std::getenv("RELION_PC1")[0] == '0'); return v; }
inline bool pc1Check() { static const bool v = std::getenv("RELION_PC1_CHECK") != nullptr && std::getenv("RELION_PC1_CHECK")[0] == '1'; return v; }
inline size_t pc1MaxBytes() { static const size_t v = (size_t)(std::getenv("RELION_PC1_MAX_MB") ? atol(std::getenv("RELION_PC1_MAX_MB")) : 256) << 20; return v; }

struct PC1Stats
{
	std::atomic<unsigned long long> armed{0}, wavg_used{0}, wavg_skipped{0}, too_big{0}, mismatches{0};
	~PC1Stats()
	{
		if (armed > 0 || too_big > 0)
			std::fprintf(stderr, "PC1 armed=%llu wavg_used=%llu wavg_skipped=%llu too_big=%llu check_mismatches=%llu\n", (unsigned long long)armed,
				(unsigned long long)wavg_used, (unsigned long long)wavg_skipped, (unsigned long long)too_big, (unsigned long long)mismatches);
	}
};
inline PC1Stats &pc1Stats() { static PC1Stats s; return s; }

// Arm the cache for one fine pass of orientation_num orientations x image_size pixels on stream. Returns false (and
// leaves the cache disarmed) when it does not fit the cap.
inline bool pc1Arm(size_t orientation_num, size_t image_size, cudaStream_t stream)
{
	PC1Ctx &c = pc1();
	c.armed = false;
	const size_t nf = orientation_num * image_size * 2;
	if (nf * sizeof(float) > pc1MaxBytes()) { pc1Stats().too_big++; return false; }
	if (nf > c.cap_floats || orientation_num > c.cap_orient)
	{
		cudaStreamSynchronize(stream);   // previous readers of the old buffers are on this stream
		if (c.proj) cudaFree(c.proj);
		if (c.stamp) cudaFree(c.stamp);
		c.cap_floats = nf > c.cap_floats ? nf + nf / 4 : c.cap_floats;
		c.cap_orient = orientation_num > c.cap_orient ? orientation_num + orientation_num / 4 + 64 : c.cap_orient;
		if (cudaMalloc((void **)&c.proj, c.cap_floats * sizeof(float)) != cudaSuccess ||
		    cudaMalloc((void **)&c.stamp, c.cap_orient * sizeof(unsigned)) != cudaSuccess)
		{
			cudaGetLastError();
			if (c.proj) cudaFree(c.proj);
			c.proj = nullptr; c.stamp = nullptr; c.cap_floats = c.cap_orient = 0;
			pc1Stats().too_big++;
			return false;
		}
		cudaMemset(c.stamp, 0, c.cap_orient * sizeof(unsigned));
		c.cur = 0;
	}
	c.cur++;
	if (c.cur == 0) { cudaMemsetAsync(c.stamp, 0, c.cap_orient * sizeof(unsigned), stream); c.cur = 1; }
	c.image_size = (unsigned)image_size;
	c.norient = (unsigned)orientation_num;
	c.armed = true;
	pc1Stats().armed++;
	return true;
}

#endif
