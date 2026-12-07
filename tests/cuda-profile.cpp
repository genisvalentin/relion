// Run with a C++17 compiler, -I., and -DRELION_CUDA_PROFILE_MAJOR={0,6,7,8}.
#include "src/acc/cuda/architecture_policy.h"

static_assert(!relion_cuda::allowsBatchedScoring(0));
static_assert(!relion_cuda::allowsBatchedScoring(6));
static_assert(!relion_cuda::allowsVoltaPaths(6));
static_assert(!relion_cuda::allowsTf32(7));
#if RELION_CUDA_PROFILE_MAJOR == 6
static_assert(!relion_cuda::allowsBatchedScoring(8));
static_assert(!relion_cuda::allowsVoltaPaths(8));
#else
static_assert(relion_cuda::allowsBatchedScoring(7));
static_assert(relion_cuda::allowsVoltaPaths(7));
#endif
#if RELION_CUDA_PROFILE_MAJOR == 6 || RELION_CUDA_PROFILE_MAJOR == 7
static_assert(!relion_cuda::allowsTf32(8));
#else
static_assert(relion_cuda::allowsTf32(8));
#endif
