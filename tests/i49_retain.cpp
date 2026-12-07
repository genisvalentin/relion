// Regression test for the exact Projector method called at MPI expectation teardown.
#include "src/projector.h"
#include <cstdio>
#include <cstdlib>

static void require(bool v, const char *why)
{
    if (!v) { std::fprintf(stderr, "%s\n", why); std::exit(1); }
}

static void fill(Projector &p, int size)
{
    p.ori_size = 32;
    p.ref_dim = 3;
    p.padding_factor = 1;
    p.initialiseData(size);
    for (long i = 0; i < p.data.nzyxdim; ++i)
        p.data.data[i] = Complex(i + 1, -i - 1);
}

static void testReset(size_t cap, bool expectRetain)
{
    Projector control, trial;
    fill(control, 12); fill(trial, 12);
    auto storage = trial.data.data;
    auto allocation = trial.data.nzyxdimAlloc;
    control.initialiseData(0);
    require(trial.resetDataForNextIteration(cap) == expectRetain, "wrong retention decision");
    require(trial.pad_size == control.pad_size && trial.r_max == control.r_max, "wrong projector shape");
    const auto &c = control.data;
    const auto &a = trial.data;
    require(a.xdim == c.xdim && a.ydim == c.ydim && a.zdim == c.zdim && a.ndim == c.ndim &&
            a.xinit == c.xinit && a.yinit == c.yinit && a.zinit == c.zinit, "wrong reset shape or origin");
    for (long i = 0; i < c.nzyxdim; ++i)
        require(a.data[i].real == c.data[i].real && a.data[i].imag == c.data[i].imag, "placeholder value differs");
    if (!expectRetain) {
        require(a.nzyxdimAlloc == a.nzyxdim, "capacity retained despite cap");
        return;
    }
    require(a.data == storage && a.nzyxdimAlloc == allocation, "backing storage not retained");
    trial.initialiseDataNoInit(12);
    require(a.data == storage && a.nzyxdim == allocation, "next same-size volume did not reuse capacity");
    fill(trial, 12);
    require(trial.resetDataForNextIteration(cap), "second reset did not retain");
    trial.initialiseDataNoInit(20);
    require(a.nzyxdimAlloc == a.nzyxdim && a.nzyxdim > allocation, "changed shape did not allocate correctly");
}

int main()
{
    testReset(0, false);
    testReset(1024, false);
    testReset(2 * 1024 * 1024, true);
    std::puts("I49 projector reset: off, over-cap, same-shape reuse and growth passed");
}
