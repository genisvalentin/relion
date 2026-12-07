#include "src/acc/cuda/a2_batch.cuh"
#include "src/acc/cuda/architecture_policy.h"
#include <cstdio>

int main()
{
    // TF32 is not allowed even on a newer physical device when the build is
    // explicitly capped to a legacy or Volta/Turing profile (PTX JIT).
    constexpr bool canBuildTf32 = relion_cuda::buildMajor == 0 || relion_cuda::buildMajor >= 8;
    struct Case { int major; bool cc, rescore; int batch; bool likelihood, ccTf32, want; };
    const Case cases[] = {
        {6, false, true, 8, true, true, false},  // Pascal likelihood
        {7, true, false, 8, true, true, false},  // Turing CC override
        {7, false, true, 8, true, true, false},  // Turing likelihood
        {0, true, false, 8, true, true, false},  // unknown device
        {8, false, true, 8, true, false, true},
        {8, false, true, a2::kA0MaxB, true, false, true},
        {8, false, true, a2::kA0MaxB + 1, true, false, false},
        {8, false, false, 8, true, true, false},
        {8, false, true, 8, false, true, false},
        {8, true, true, 8, true, false, false},
        {8, true, false, 8, false, true, true},
    };
    for (unsigned i = 0; i < sizeof(cases) / sizeof(cases[0]); ++i)
    {
        const Case c = cases[i];
        if (a2::requestTf32(c.major, c.cc, c.rescore, c.batch, c.likelihood, c.ccTf32) !=
            (c.want && canBuildTf32))
        {
            std::fprintf(stderr, "TF32 dispatch failed for case %u\n", i);
            return 1;
        }
    }
    std::puts("TF32 dispatch: 11 cases passed");
}
