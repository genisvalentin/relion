#include "src/acc/acc_ctf_byte_parity.h"
#include <cstdio>
#include <thread>

using namespace acc_ctf_byte_parity;

#define CHECK(expr) do { if (!(expr)) { std::fprintf(stderr, "line %d: %s\n", __LINE__, #expr); return 1; } } while (false)

int main()
{
    Key key{};
    Store probe(1, 3);
    unsigned char first[] = {1, 2, 3};
    probe.observe(key, 11, 2, first, sizeof(first));
    first[2] = 4; // The probe must own the original bytes, not borrow a live array.
    probe.observe(key, 12, 3, first, sizeof(first));
    const auto &s = probe.stats();
    CHECK(s.mismatches == 1);
    CHECK(s.witness.offset == 2 && s.witness.first_particle == 11 && s.witness.particle == 12);
    CHECK(s.witness.first_iter == 2 && s.witness.iter == 3);
    CHECK(s.other_particle == 1 && s.other_iteration == 1 && s.both == 1);
    CHECK(s.keys_other_particle == 1 && s.keys_other_iteration == 1 && s.keys_both == 1);

    unsigned char equal[] = {1, 2, 3};
    probe.observe(key, 11, 3, equal, sizeof(equal));
    probe.observe(key, 12, 2, equal, sizeof(equal));
    probe.observe(key, 11, 2, equal, sizeof(equal));
    CHECK(s.compared == 4 && s.mismatches == 1);
    CHECK(s.other_particle == 2 && s.other_iteration == 2 && s.both == 1);
    CHECK(s.keys_other_particle == 1 && s.keys_other_iteration == 1 && s.keys_both == 1);
    CHECK(s.keys == 1 && s.payload_bytes == 3);

    auto changed = key;
    ++changed[0];
    probe.observe(changed, 20, 3, equal, sizeof(equal));
    CHECK(s.key_cap_drops == 1 && s.byte_cap_drops == 0 && s.compared == 4);
    probe.observe(key, 21, 4, equal, sizeof(equal));
    CHECK(s.compared == 5 && s.mismatches == 1);
    Store byte_limited(4, 2);
    byte_limited.observe(key, 1, 2, equal, sizeof(equal));
    CHECK(byte_limited.stats().byte_cap_drops == 1 && byte_limited.stats().keys == 0);
    CHECK(scope(true, false, false, true, false, false, false, false, true) == Scope::eligible);
    CHECK(scope(false, false, false, true, false, false, false, false, true) == Scope::no_ctf);
    CHECK(scope(true, true, false, true, false, false, false, false, true) == Scope::volume);
    CHECK(scope(true, false, true, true, false, false, false, false, true) == Scope::tomo);
    CHECK(scope(true, false, false, false, false, false, false, false, true) == Scope::multiple_images);
    CHECK(scope(true, false, false, true, true, true, false, false, true) == Scope::padded);
    CHECK(scope(true, false, false, true, false, true, false, false, true) == Scope::premultiplied);
    CHECK(scope(true, false, false, true, false, false, true, false, true) == Scope::even_zernike);
    CHECK(scope(true, false, false, true, false, false, false, true, true) == Scope::magnification);
    CHECK(scope(true, false, false, true, false, false, false, false, false) == Scope::shape);

    Store threaded;
    const unsigned char plus_zero[] = {0, 0, 0, 0};
    const unsigned char sign_bit[] = {0, 0, 0, 0x80};
    threaded.observe(key, 3, 1, plus_zero, sizeof(plus_zero));
    std::thread a([&] { threaded.observe(key, 4, 2, plus_zero, sizeof(plus_zero)); });
    std::thread b([&] { threaded.observe(key, 5, 2, sign_bit, sizeof(sign_bit)); });
    a.join();
    b.join();
    CHECK(threaded.stats().compared == 2 && threaded.stats().both == 2);
    CHECK(threaded.stats().mismatches == 1 && threaded.stats().witness.offset == 3);
    CHECK(threaded.stats().keys_both == 1);

    {
        Job leader(0, false);
        CHECK(active() == nullptr);
        leader.flush();
    }
    {
        Job job(123);
        if (active())
        {
            active()->observe(key, 3, 1, equal, sizeof(equal));
            active()->observe(key, 4, 2, equal, sizeof(equal));
        }
        job.flush();
    }
    CHECK(active() == nullptr);
    std::puts("Q6 parity host tests passed");
}
