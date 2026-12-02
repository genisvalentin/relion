#ifndef A2_PRIOR_CACHE_H_
#define A2_PRIOR_CACHE_H_
// A2 slice 2b-1: per-worker cache of the device orientation-prior arrays (pdf_orientation = log pdf, and the zero
// mask) of convertAllSquaredDifferencesToWeights. Without an orientational prior these depend only on the class
// range, the direction/psi index ranges and mymodel.pdf_direction, so every particle and both passes of an
// iteration rebuild identical arrays. The cache keeps the last arrays and the exact inputs they were built from;
// any difference in the key or in a pdf_direction value rebuilds them with the unchanged production code.
// RELION_A2_PRIOR_CACHE=0 disables it.
#include <cuda_runtime.h>
#include <cstdlib>
#include <cstdio>
#include <cstring>
#include <vector>

struct A2PriorCache
{
	unsigned long key[6] = {0, 0, 0, 0, 0, 0};
	std::vector<double> pdfdir;   // pdf_direction values (all classes of the key range) the arrays were built from
	float *d_orient = nullptr;    // XFLOAT (single-precision build)
	bool *d_zeros = nullptr;
	size_t cap = 0, n = 0;
	bool valid = false;
	unsigned long long hits = 0, builds = 0;

	static bool enabled()
	{
		static const bool on = [] { const char *e = std::getenv("RELION_A2_PRIOR_CACHE"); return !(e != nullptr && e[0] == '0'); }();
		return on;
	}
	void release()
	{
		if (d_orient != nullptr) cudaFree(d_orient);
		if (d_zeros != nullptr) cudaFree(d_zeros);
		d_orient = nullptr; d_zeros = nullptr; cap = n = 0; valid = false;
	}
	~A2PriorCache()
	{
		const char *e = std::getenv("RELION_A2_PRIOR_CACHE_STATS");
		if (e != nullptr && e[0] == '1' && (hits + builds) > 0)
			fprintf(stderr, "A2_PRIOR_CACHE hits %llu builds %llu\n", hits, builds);
		release();
	}
};
#endif
