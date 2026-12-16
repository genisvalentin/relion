#include "src/acc/cuda/i72_obody.cuh"
#include <cstdio>
#include <cstdlib>

// devMode() caches the environment once per process, so the gate runs this
// program in separate processes for the default and each explicit setting.
int main(int argc, char **argv)
{
    const int want = argc > 1 ? std::atoi(argv[1]) : 1;
    const int got = i72g::devMode();
    if (got != want)
    {
        std::fprintf(stderr, "I72_DEV mode %d, expected %d\n", got, want);
        return 1;
    }
    std::printf("I72_DEV mode %d\n", got);
    return 0;
}
