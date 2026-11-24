#include <cstdio>
#include <cstdlib>
#include <new>
#include <utility>
#include <algorithm>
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
    for (size_t i = 0; i < max_keys; ++i)
    {
        Key key{i};
        cache.fill(key, &out, 1, produce);
    }
    const auto before = produced;
    Key excess{max_keys};
    cache.fill(excess, &out, 1, produce);
    cache.fill(excess, &out, 1, produce);
    CHECK(produced == before + 2 && out == 77);
    cache.fill(Key{}, &out, 1, produce);
    CHECK(produced == before + 2 && out == 77);
    return 0;
}

int payload_at_limit_falls_back_without_evicting_current_generation()
{
    Store cache;
    unsigned char small = 0;
    std::vector<unsigned char> out(max_payload_bytes);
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

// Payload chunk: four fill the byte cap exactly.
static const size_t quarter = max_payload_bytes / 4;

int evicts_stale_generations_oldest_first_and_keeps_used_entries()
{
    Store cache;
    std::vector<unsigned char> out(quarter);
    unsigned produced = 0;
    // Producer writes the key number; out[0] == k after either a hit or a rebuild.
    auto put = [&](uint64_t k) {
        std::fill(out.begin(), out.end(), 0);
        cache.fill(Key{k}, out.data(), out.size(), [&] { ++produced; std::fill(out.begin(), out.end(), uint8_t(k)); });
        return out[0] == k && out.back() == k;
    };
    CHECK(put(1)); CHECK(put(2));              // generation 0
    cache.end_expectation();
    CHECK(put(3));                          // generation 1
    CHECK(put(2));      // hit: key 2 now used in generation 1
    cache.end_expectation();
    CHECK(put(3));      // generation 2: key 3 used
    CHECK(cache.payload_bytes() == 3 * quarter && produced == 3);
    CHECK(put(4)); CHECK(cache.stats().evicted == 0); // fits exactly (4 quarters)
    CHECK(put(5));                          // must evict exactly one: key 1 (generation 0) only
    CHECK(cache.stats().evicted == 1 && cache.stats().evicted_bytes == quarter && cache.size() == 4);
    CHECK(put(1)); CHECK(produced == 6); // key 1 was evicted and is rebuilt...
    // ...which forces key 2 (generation 1, oldest remaining) out, not key 3 (generation 2).
    CHECK(cache.stats().evicted == 2);
    const auto before = produced;
    CHECK(put(3)); CHECK(produced == before);
    CHECK(put(2)); CHECK(produced == before + 1);
    CHECK(cache.stats().byte_cap == 1 && cache.stats().evicted == 2); // all current: fallback, no eviction
    CHECK(put(2)); CHECK(produced == before + 2);
    CHECK(cache.payload_bytes() == 4 * quarter);
    return 0;
}

int key_cap_evicts_stale_entries()
{
    Store cache;
    unsigned char out = 0;
    unsigned produced = 0;
    auto produce = [&] { ++produced; out = 9; };
    for (size_t i = 0; i < max_keys; ++i) cache.fill(Key{i}, &out, 1, produce);
    cache.fill(Key{max_keys}, &out, 1, produce);
    CHECK(cache.stats().key_cap == 1 && cache.stats().evicted == 0);
    cache.end_expectation();
    cache.fill(Key{0}, &out, 1, produce);            // hit, now current
    CHECK(produced == max_keys + 1);
    cache.fill(Key{max_keys}, &out, 1, produce);     // evicts one stale key (not key 0)
    CHECK(cache.stats().evicted == 1 && cache.size() == max_keys);
    cache.fill(Key{0}, &out, 1, produce);
    CHECK(produced == max_keys + 2);
    return 0;
}

int readers_survive_concurrent_eviction()
{
    Store cache;
    const size_t n = quarter;
    std::vector<unsigned char> seed(n, 7);
    cache.fill(Key{0}, seed.data(), n, [] {});
    cache.end_expectation(); // key 0 is stale and the first eviction victim
    std::atomic<bool> stop{false};
    std::atomic<unsigned> bad{0}, reads{0};
    auto reader = [&] {
        std::vector<unsigned char> out(n);
        while (!stop.load())
        {
            cache.fill(Key{0}, out.data(), n, [&] { std::fill(out.begin(), out.end(), 7); });
            if (out.front() != 7 || out.back() != 7) ++bad;
            ++reads;
        }
    };
    std::thread r1(reader), r2(reader);
    while (reads.load() < 4) std::this_thread::yield();
    std::vector<unsigned char> big(n, 1);
    // Fill the cap with current entries until key 0 is evicted, while readers run.
    for (uint64_t k = 1; k <= 8 && cache.stats().evicted == 0; ++k)
    {
        cache.end_expectation();
        cache.fill(Key{k}, big.data(), n, [] {});
    }
    for (unsigned i = 0; i < 200; ++i) std::this_thread::yield();
    stop = true;
    r1.join(); r2.join();
    CHECK(bad == 0 && reads > 4 && cache.stats().evicted > 0);
    return 0;
}

int hit_reference_outlives_eviction_of_its_entry()
{
    // Verify mode runs the producer between taking the hit reference and reading it.
    // The producer evicts that very entry; ASan reports a use-after-free if the
    // reference does not keep the bytes alive.
    Store cache(true);
    std::vector<unsigned char> out(quarter, 5), big(quarter, 1);
    cache.fill(Key{0}, out.data(), quarter, [] {});
    uint64_t next = 1;
    cache.fill(Key{0}, out.data(), quarter, [&] {
        while (cache.size() && cache.stats().evicted == 0)
        {
            cache.end_expectation();
            cache.fill(Key{next++}, big.data(), quarter, [] {});
        }
        std::fill(out.begin(), out.end(), 5);
    });
    const auto &st = cache.stats();
    CHECK(st.evicted >= 1 && st.compared == 1 && st.mismatches == 0);
    unsigned produced = 0;
    cache.fill(Key{0}, out.data(), quarter, [&] { ++produced; });
    CHECK(produced == 1); // key 0 really was evicted (miss + verify-mode insert)
    return 0;
}

int ribosome_like_grid_churn_has_no_cap_bypass()
{
    // 30 iterations; the working grid (308 keys/follower) changes most iterations and
    // grows to ~67 MB, mimicking EXP-I47. Two full grids must fit across a change.
    Store cache;
    const size_t keys = 308;
    std::vector<unsigned char> out;
    unsigned grid = 0;
    for (int iter = 0; iter < 30; ++iter)
    {
        if (iter < 4 || iter % 2 == 1) ++grid;              // frequent grid changes
        const size_t bytes = std::min<size_t>(217600, 2048 + iter * 7600); // up to ~67 MB per grid
        out.assign(bytes, 0);
        for (int pass = 0; pass < 3; ++pass)                 // several particles share a key
            for (size_t k = 0; k < keys; ++k)
                cache.fill(Key{grid, k, bytes}, out.data(), bytes, [&] { out[0] = uint8_t(k); });
        cache.end_expectation();
    }
    const auto &st = cache.stats();
    CHECK(st.byte_cap == 0 && st.key_cap == 0 && st.allocation == 0);
    CHECK(st.hits == 2 * st.inserted && st.evicted > 0);
    CHECK(cache.payload_bytes() <= max_payload_bytes);
    return 0;
}

// Linker wraps only the cache's allocation calls; arm inside the producer.
static bool fail_array = false, fail_node = false;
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
    Store cache;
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
    unsigned char out = 0;
    cache.fill(Key{}, &out, 1, [&] { ++entered; });
    CHECK(entered == 2 && out == 23);
    return 0;
}


int job_is_opt_in_and_releases_all_entries()
{
    unsetenv("RELION_CTF_CACHE");
    unsetenv("RELION_CTF_CACHE_DIAGNOSTICS_DIR");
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
    const int bytes = payload_at_limit_falls_back_without_evicting_current_generation();
    return copies_immutable_bytes_and_keys_are_exact() || keys || bytes || concurrent_misses_both_run_without_producer_lock() ||
        allocation_failure_leaves_fresh_bytes_and_can_retry() ||
        job_is_opt_in_and_releases_all_entries() || evicts_stale_generations_oldest_first_and_keeps_used_entries() ||
        key_cap_evicts_stale_entries() || readers_survive_concurrent_eviction() || hit_reference_outlives_eviction_of_its_entry() || ribosome_like_grid_churn_has_no_cap_bypass();
}
