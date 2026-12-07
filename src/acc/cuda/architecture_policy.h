#ifndef RELION_CUDA_ARCHITECTURE_POLICY_H
#define RELION_CUDA_ARCHITECTURE_POLICY_H

// Host-side dispatch policy. Device instruction guards still use __CUDA_ARCH__
// for each image independently, including when this is a mixed-target build.
namespace relion_cuda {
#ifdef RELION_CUDA_PASCAL_ONLY
constexpr bool pascalOnly = true;
#else
constexpr bool pascalOnly = false;
#endif

constexpr bool allowsVoltaPaths(int computeMajor)
{
    return !pascalOnly && computeMajor >= 7;
}

constexpr bool allowsTf32(int computeMajor)
{
    return !pascalOnly && computeMajor >= 8;
}
} // namespace relion_cuda

#endif
