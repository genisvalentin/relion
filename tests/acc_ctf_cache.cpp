#include <cstdio>
#include "src/acc/acc_ctf_cache.h"
#include <atomic>
#include <thread>
#include <vector>
#include "src/acc/acc_ctf_cache_job.h"

#define CHECK(expr) do { if (!(expr)) { std::fprintf(stderr, "line %d: %s\n", __LINE__, #expr); return 1; } } while (false)
using namespace acc_ctf_cache;

int copies_immutable_bytes_and_keys_are_exact()
{
    Store cache;
    const Key key{};
    unsigned char out[3]{};
    unsigned produced = 0;
    auto produce = [&] { out[0] = ++produced; out[1] = 0; out[2] = 128; };
    cache.fill(key, out, sizeof(out), produce);
    out[0] = 99; out[2] = 0;
    cache.fill(key, out, sizeof(out), produce);
    CHECK(produced == 1);
    CHECK(out[0] == 1 && out[1] == 0 && out[2] == 128);
    for (size_t i = 0; i < key.size(); ++i)
    {
        auto changed = key;
        changed[i] = uint64_t(1) << 63; // Distinguish the sign bit, including signed zero.
        cache.fill(changed, out, sizeof(out), produce);
        CHECK(out[0] == i + 2);
        cache.fill(key, out, sizeof(out), produce);
        CHECK(out[0] == 1 && produced == i + 2);
    }
    return 0;
}

int keeps_existing_keys_at_capacity()
{
    Store cache;
    unsigned char out = 0;
    unsigned produced = 0;
    auto produce = [&] { ++produced; out = 77; };
    for (size_t i = 0; i < acc_ctf_byte_parity::max_keys; ++i)
    {
        Key key{i};
        cache.fill(key, &out, 1, produce);
    }
    const auto before = produced;
    Key excess{acc_ctf_byte_parity::max_keys};
    cache.fill(excess, &out, 1, produce);
    cache.fill(excess, &out, 1, produce);
    CHECK(produced == before + 2 && out == 77);
    cache.fill(Key{}, &out, 1, produce);
    CHECK(produced == before + 2 && out == 77);
    return 0;
}

int payload_at_limit_falls_back_without_evicting()
{
    Store cache;
    unsigned char small = 0;
    std::vector<unsigned char> out(acc_ctf_byte_parity::max_payload_bytes);
    cache.fill(Key{}, out.data(), out.size(), [&] { out.back() = 123; });
    unsigned produced = 0;
    auto produce = [&] { ++produced; small = 42; };
    cache.fill(Key{1}, &small, 1, produce);
    cache.fill(Key{1}, &small, 1, produce);
    CHECK(produced == 2 && small == 42);
    out.back() = 0;
    cache.fill(Key{}, out.data(), out.size(), [&] { ++produced; });
    CHECK(produced == 2 && out.back() == 123);
    return 0;
}

// Linker wraps only the cache's allocation calls; arm inside the producer.
static thread_local bool fail_array = false, fail_node = false;
extern "C" void *__real__Znam(size_t);
extern "C" void *__real__Znwm(size_t);
extern "C" void *__wrap__Znam(size_t n)
{
    if (std::exchange(fail_array, false)) throw std::bad_alloc();
    return __real__Znam(n);
}
extern "C" void *__wrap__Znwm(size_t n)
{
    if (std::exchange(fail_node, false)) throw std::bad_alloc();
    return __real__Znwm(n);
}

int allocation_failure_leaves_fresh_bytes_and_can_retry()
{
    Store cache;
    unsigned char out = 0;
    for (bool *fail : {&fail_array, &fail_node})
    {
        const Key key{uint64_t(fail == &fail_node)};
        try { cache.fill(key, &out, 1, [&] { out = 41; *fail = true; }); }
        catch (const std::bad_alloc &) { CHECK(false && "cache allocation escaped"); }
        CHECK(out == 41 && !*fail);
        cache.fill(key, &out, 1, [&] { out = 42; });
        CHECK(out == 42);
        out = 0;
        cache.fill(key, &out, 1, [&] { out = 43; });
        CHECK(out == 42);
    }
    return 0;
}

int concurrent_misses_both_run_without_producer_lock()
{
    Store cache(true);
    std::atomic<unsigned> entered{0};
    unsigned char outputs[2]{};
    auto run = [&](unsigned index) {
        cache.fill(Key{}, &outputs[index], 1, [&] {
            entered.fetch_add(1);
            while (entered.load() < 2) std::this_thread::yield();
            outputs[index] = 23;
        });
    };
    std::thread a(run, 0), b(run, 1);
    a.join(); b.join();
    CHECK(entered == 2 && outputs[0] == 23 && outputs[1] == 23);
    CHECK(cache.stats().inserted == 1 && cache.stats().raced == 1 && cache.payload_bytes() == 1);
    unsigned char out = 0;
    cache.fill(Key{}, &out, 1, [&] { out = 23; });
    CHECK(cache.stats().hits == 1 && cache.stats().compared == 1 && cache.stats().mismatches == 0);
    return 0;
}

int diagnostic_recomputes_and_prefers_fresh_on_mismatch()
{
    Store cache(true);
    unsigned char out = 0;
    unsigned calls = 0;
    cache.fill(Key{}, &out, 1, [&] { ++calls; out = 0; });
    cache.fill(Key{}, &out, 1, [&] { ++calls; out = 128; });
    CHECK(calls == 2 && out == 128);
    cache.fill(Key{}, &out, 1, [&] { ++calls; out = 0; });
    CHECK(calls == 3 && out == 0);
    CHECK(cache.stats().compared == 2 && cache.stats().mismatches == 1);
    return 0;
}

int job_is_opt_in_and_releases_all_entries()
{
    unsetenv("RELION_CTF_CACHE");
    unsetenv("RELION_CTF_CACHE_DIAGNOSTICS_DIR");
    unsetenv("RELION_CTF_BYTE_PARITY_DIR");
    unsetenv("RELION_CTF_TRACE_DIR");
    {
        Job off(1);
        CHECK(active() == nullptr);
    }
    setenv("RELION_CTF_CACHE", "0", 1);
    {
        Job off(1);
        CHECK(active() == nullptr);
    }
    setenv("RELION_CTF_CACHE", "1", 1);
    {
        Job leader(0, false);
        CHECK(active() == nullptr);
    }
    {
        setenv("RELION_CTF_BYTE_PARITY_DIR", ".", 1);
        acc_ctf_byte_parity::Job audit(1);
        Job forced_fresh(1);
        CHECK(active() == nullptr && acc_ctf_byte_parity::active() != nullptr);
    }
    unsetenv("RELION_CTF_BYTE_PARITY_DIR");
    setenv("RELION_CTF_TRACE_DIR", ".", 1);
    {
        Job trace(1);
        CHECK(active() == nullptr);
    }
    unsetenv("RELION_CTF_TRACE_DIR");
    unsigned char out = 0;
    {
        Job first(1);
        CHECK(active() != nullptr);
        active()->fill(Key{}, &out, 1, [&] { out = 1; });
        active()->fill(Key{}, &out, 1, [&] { out = 2; });
        CHECK(out == 1);
    }
    CHECK(active() == nullptr);
    {
        Job next(1);
        CHECK(active() != nullptr);
        active()->fill(Key{}, &out, 1, [&] { out = 3; });
        CHECK(out == 3);
    }
    CHECK(active() == nullptr);
    unsetenv("RELION_CTF_CACHE");
    return 0;
}

int main()
{
    const int keys = keeps_existing_keys_at_capacity();
    const int bytes = payload_at_limit_falls_back_without_evicting();
    return copies_immutable_bytes_and_keys_are_exact() || keys || bytes || concurrent_misses_both_run_without_producer_lock() ||
        allocation_failure_leaves_fresh_bytes_and_can_retry() || diagnostic_recomputes_and_prefers_fresh_on_mismatch() ||
        job_is_opt_in_and_releases_all_entries();
}
