#ifndef ACC_KERNEL_IMPL_SELECT_H_
#define ACC_KERNEL_IMPL_SELECT_H_
// K2: runtime selection between the original and the pixel-tiled CUDA
// back-projection / weighted-average kernels (A/B in the same binary).
//   RELION_BP_IMPL=orig   -> original cuda_kernel_backproject3D (one block per orientation)
//   RELION_WAVG_IMPL=orig -> original cuda_kernel_wavg
// Unset (or any other value) -> tiled kernels (default). "0" is accepted as "orig".
#include <cstdlib>
#include <cstring>
#include <cstdio>

static inline bool accKernelImplIsOrig(const char *var)
{
	const char *v = std::getenv(var);
	bool orig = v && (!std::strcmp(v, "orig") || !std::strcmp(v, "0"));
	if (v)
		std::fprintf(stderr, " %s=%s -> using %s kernel\n", var, v, orig ? "original" : "tiled");
	return orig;
}

inline bool accUseOrigBackprojectKernel()
{
	static const bool orig = accKernelImplIsOrig("RELION_BP_IMPL");
	return orig;
}

inline bool accUseOrigWavgKernel()
{
	static const bool orig = accKernelImplIsOrig("RELION_WAVG_IMPL");
	return orig;
}

// Limits for the tiled kernels (fall back to the original kernels outside them):
// orientations go to gridDim.y, the compacted translations to dynamic shared memory.
#define ACC_TILED_MAX_ORIENTATIONS 65535ul
#define ACC_TILED_MAX_TRANSLATIONS 4000ul
#define BP_TILED_BLOCK_SIZE 128
#define WAVG_TILED_BLOCK_SIZE 128

#endif
