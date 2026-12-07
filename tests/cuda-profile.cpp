// Run with -std=c++17 -I. -DRELION_CUDA_PROFILE_MAJOR={0,5,6,7,8}
// both with and without -DRELION_PASCAL_FP32_GEMM.
#include "src/acc/cuda/architecture_policy.h"

static_assert(!relion_cuda::allowsBatchedScoring(0));
static_assert(!relion_cuda::allowsBatchedScoring(5));
static_assert(!relion_cuda::allowsVoltaPaths(6));
static_assert(!relion_cuda::allowsTf32(6));
static_assert(!relion_cuda::allowsTf32(7));
#if defined(RELION_PASCAL_FP32_GEMM) && RELION_CUDA_PROFILE_MAJOR != 5
static_assert(relion_cuda::allowsBatchedScoring(6));
#else
static_assert(!relion_cuda::allowsBatchedScoring(6));
#endif
#if RELION_CUDA_PROFILE_MAJOR == 5 || RELION_CUDA_PROFILE_MAJOR == 6
// An explicit legacy profile remains legacy if its PTX is loaded on Ada.
static_assert(relion_cuda::allowsBatchedScoring(8) == relion_cuda::allowsBatchedScoring(6));
static_assert(!relion_cuda::allowsVoltaPaths(8));
#else
static_assert(relion_cuda::allowsBatchedScoring(7));
static_assert(relion_cuda::allowsVoltaPaths(7));
#endif
#if RELION_CUDA_PROFILE_MAJOR >= 5 && RELION_CUDA_PROFILE_MAJOR <= 7
static_assert(!relion_cuda::allowsTf32(8));
#else
static_assert(relion_cuda::allowsTf32(8));
#endif
