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
    // Pascal SGEMM is experimental and must be enabled at configure time.
    // This does not lower the capability floors of TF32 or Volta paths.
#ifdef RELION_PASCAL_FP32_GEMM
    return allows(computeMajor, 6);
#else
    return allows(computeMajor, 7);
#endif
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
