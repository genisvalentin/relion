#include "src/acc/cuda/architecture_policy.h"
#include <cstdio>

// v17 dispatch policy: inline BP8 is on by default for Pascal single precision,
// RELION_PASCAL_BP8=0 restores the scalar tiled kernel, and the Volta warp-matching
// path (BB7) is untouched.
int main()
{
    // buildMajor == 0 (no fixed profile) unless the build pinned one.
    const bool m6 = relion_cuda::buildMajor == 0 || relion_cuda::buildMajor >= 6;
    const bool m7 = relion_cuda::buildMajor == 0 || relion_cuda::buildMajor >= 7;
    struct Case { int major; bool requested, single, want; const char *why; };
    const Case cases[] = {
        {6, true,  true,  true,  "Pascal fp32 default-on"},
        {6, false, true,  false, "RELION_PASCAL_BP8=0 opt-out"},
        {6, true,  false, false, "Pascal fp64 build keeps the scalar kernel"},
        {7, true,  true,  false, "Turing/Volta use allowsVoltaPaths, not this gate"},
        {8, true,  true,  false, "Ada/Ampere use allowsVoltaPaths, not this gate"},
        {5, true,  true,  false, "pre-Pascal is not eligible"},
    };
    for (unsigned i = 0; i < sizeof(cases) / sizeof(cases[0]); ++i)
    {
        const Case c = cases[i];
        const bool want = c.want && m6;
        if (relion_cuda::allowsPascalBp8(c.major, c.requested, c.single) != want)
        {
            std::fprintf(stderr, "Pascal BP8 dispatch failed: %s\n", c.why);
            return 1;
        }
    }
    // BB7 warp matching must stay Volta-only on every profile.
    if (relion_cuda::allowsVoltaPaths(6) && relion_cuda::buildMajor == 0)
    {
        std::fputs("allowsVoltaPaths lowered to Pascal\n", stderr);
        return 1;
    }
    if (!m7 && relion_cuda::allowsVoltaPaths(8))
    {
        std::fputs("allowsVoltaPaths ignores the build floor\n", stderr);
        return 1;
    }
    std::puts("Pascal BP8 dispatch: 6 cases + Volta gate passed");
    return 0;
}
