#ifndef RELION_CUDA_ARCHITECTURE_POLICY_H
#define RELION_CUDA_ARCHITECTURE_POLICY_H

// Host-side dispatch policy. Device instruction guards still use __CUDA_ARCH__
// for each image independently, including when this is a mixed-target build.
namespace relion_cuda {
#ifdef RELION_CUDA_PROFILE_MAJOR
constexpr int buildMajor = RELION_CUDA_PROFILE_MAJOR;
#else
constexpr int buildMajor = 0;
#endif

constexpr bool allows(int deviceMajor, int minimumMajor)
{
    return (buildMajor == 0 || buildMajor >= minimumMajor) && deviceMajor >= minimumMajor;
}

constexpr bool allowsBatchedScoring(int computeMajor)
{
    // There is no native Pascal evidence that staging, GEMM and rescoring
    // beat the per-particle coarse scorer. Do not stage A2 on pre-Volta GPUs.
    return allows(computeMajor, 7);
}

constexpr bool allowsVoltaPaths(int computeMajor)
{
    return allows(computeMajor, 7);
}

constexpr bool allowsTf32(int computeMajor)
{
    return allows(computeMajor, 8);
}
} // namespace relion_cuda

#endif
