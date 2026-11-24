// Host-only test of the production recorder. See tests/test_live_ctf_trace.py.
#include "src/acc/acc_live_ctf_trace.h"
#include <cassert>
#include <thread>

int main(int argc, char **argv)
{
    using namespace acc_live_ctf_trace;
    assert(argc == 2);
    if (argv[1][0] == 'r')
    {
        start_process();
        auto worker = [](unsigned particle) {
            auto sample = Sample(true);
            assert(sample);
            sample.stop();
            sample.finish(particle, 2, 256, 256, 33, 64, 1, 1, 0, 0, 8,
                          1.244, -0., 0., 45., 0., 1., 5.);
        };
        std::thread a(worker, 19), b(worker, 20);
        a.join(); b.join();
        assert(!Sample(true)); // cap is two; this attempt must be counted as dropped.
    }
    else if (argv[1][0] == 'o')
        assert(!Sample(true)); // environment unset
    else
    {
        start_process();
        assert(!Sample(false)); // no eligible call
    }
    flush(7);
}
