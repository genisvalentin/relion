#include <cstdio>
#include <fstream>
#include <iterator>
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


// Request real grid reports, not hit recomputation. Fill the key cap on one
// geometry and observe the next geometry without clearing the live store.
int grid_reports_live_outcomes_and_retains_entries_across_iterations(const char *dir)
{
    setenv("RELION_CTF_CACHE", "1", 1);
    setenv("RELION_CTF_CACHE_GRID_STATS_DIR", dir, 1);
    unsigned calls = 0;
    unsigned char out = 0;
    auto produce = [&] { ++calls; out = 77; };
    {
        Job leader(0, false);
        CHECK(!active());
    }
    {
        Job follower(1);
        CHECK(active());
        auto *cache = active();
        for (size_t i = 0; i < max_keys; ++i)
            cache->fill(Key{256, 256, 19, 36, 1, 1, 0, 0, i}, &out, 1, produce);
        drain_grid_stats(1);
        const Key other{256, 256, 54, 106, 1, 1, 0, 0, 0};
        cache->fill(other, &out, 1, produce);
        cache->fill(other, &out, 1, produce);
        out = 0;
        cache->fill(Key{256, 256, 19, 36, 1, 1}, &out, 1, produce);
        cache->exclude(Scope::no_ctf);
        CHECK(out == 77 && calls == max_keys + 2 && cache->stats().compared == 0);
        drain_grid_stats(2);
        follower.flush();
    }
    const std::string prefix(dir);
    CHECK(std::ifstream(prefix + "/cache-grid-rank1.tsv"));
    CHECK(!std::ifstream(prefix + "/cache-grid-rank0.tsv"));
    CHECK(!std::ifstream(prefix + "/cache-rank1.txt"));
    std::ifstream report(prefix + "/cache-grid-rank1.tsv");
    const std::string text((std::istreambuf_iterator<char>(report)), {});
    CHECK(text.find("grid\t1\t256\t256\t19\t36\t1\t1\t0\t1024\t0\t1024\t0\t0\t0\t0\t0\n") != std::string::npos);
    CHECK(text.find("grid\t2\t256\t256\t19\t36\t1\t1\t0\t1\t1\t0\t0\t0\t0\t0\t0\n") != std::string::npos);
    CHECK(text.find("grid\t2\t256\t256\t54\t106\t1\t1\t0\t2\t0\t0\t0\t2\t0\t0\t0\n") != std::string::npos);
    CHECK(text.find("excluded\t2\tno_ctf\t1\n") != std::string::npos);
    CHECK(text.find("iteration\t2\t1024\t1024\t4\t3\t1\t0\t0\t2\t0\t0\t0\n") != std::string::npos);
    CHECK(text.find("complete\t1\n") != std::string::npos);
    return 0;
}


int grid_reports_cap_precedence_races_and_bounded_overflow(const char *dir)
{
    const std::string path = std::string(dir) + "/grid-overflow-test.tsv";
    {
        FILE *file = std::fopen(path.c_str(), "wx");
        CHECK(file);
        GridStats grid(file, 2);
        Store cache(false, &grid);
        const Key key{256, 256, 19, 36, 1, 1};
        std::vector<unsigned char> big(max_payload_bytes);
        cache.fill(key, big.data(), big.size(), [&] { big.back() = 15; });
        unsigned char out = 0;
        cache.fill(key, &out, 1, [&] { out = 1; }); // same key, different payload size
        for (size_t i = 0; i < GridStats::max_grids + 1; ++i)
        {
            auto next = key;
            next[acc_ctf_byte_parity::KeyField::grid_y] = 100 + i;
            cache.fill(next, &out, 1, [&] { out = 2; });
        }
        cache.drain_grid_stats(1);
        CHECK(out == 2 && cache.payload_bytes() == max_payload_bytes);

        Store racing_cache(false, &grid);
        std::atomic<unsigned> entered{0};
        unsigned char outputs[2]{};
        auto run = [&](unsigned i) {
            racing_cache.fill(key, &outputs[i], 1, [&] {
                entered.fetch_add(1);
                while (entered.load() < 2) std::this_thread::yield();
                outputs[i] = 3;
            });
        };
        std::thread a(run, 0), b(run, 1);
        a.join(); b.join();
        racing_cache.drain_grid_stats(2);
        grid.finish();
    }
    std::ifstream report(path);
    const std::string text((std::istreambuf_iterator<char>(report)), {});
    CHECK(text.find("grid_overflow\t1\t2\t0\t0\t0\t0\t2\t0\t0\n") != std::string::npos);
    CHECK(text.find("iteration\t1\t1\t67108864\t35\t35\t0\t1\t0\t0\t33\t0\t1\n") != std::string::npos);
    CHECK(text.find("grid\t2\t256\t256\t19\t36\t1\t1\t0\t2\t0\t1\t1\t0\t0\t0\t0\n") != std::string::npos);
    return 0;
}

// I47: simulate one working grid per expectation, as in the ribosome run, with
// more distinct keys across grids than the key cap.
static uint64_t simulate_grid_churn(Retention retention, uint64_t &produced_out)
{
    Store cache(false, nullptr, retention);
    unsigned char out = 0;
    uint64_t produced = 0, hits = 0;
    const size_t per_grid = 400, grids = 6, repeats = 3;
    for (size_t g = 0; g < grids; ++g)
    {
        for (size_t r = 0; r < repeats; ++r)
            for (size_t i = 0; i < per_grid; ++i)
            {
                bool fresh = false;
                cache.fill(Key{256, 256, 19 + g, 36 + g, 1, 1, 0, 0, i}, &out, 1, [&] { fresh = true; out = uint8_t(g); });
                fresh ? ++produced : ++hits;
                if (out != uint8_t(g)) return ~uint64_t(0);
            }
        cache.end_expectation(int(g + 1));
        if (cache.keys() > max_keys) return ~uint64_t(0);
    }
    produced_out = produced;
    return hits;
}

int active_retention_keeps_working_grid_within_caps()
{
    uint64_t all_produced = 0, active_produced = 0;
    const uint64_t all_hits = simulate_grid_churn(Retention::all, all_produced);
    const uint64_t active_hits = simulate_grid_churn(Retention::active, active_produced);
    // all: grids 1-2 fully cached (800 keys); grid 3 admits 224 of 400 keys; grids 4-6 never cached.
    CHECK(all_produced == 2 * 400 + 400 + 2 * 176 + 3 * 3 * 400);
    CHECK(all_hits == 6 * 3 * 400 - all_produced);
    // active: every grid is admitted once, then hits for the other repeats.
    CHECK(active_produced == 6 * 400 && active_hits == 6 * 2 * 400);
    return 0;
}

int active_retention_retires_only_unused_entries_between_expectations()
{
    Store cache(true, nullptr, Retention::active);
    unsigned char out = 0;
    cache.fill(Key{1}, &out, 1, [&] { out = 1; });
    cache.fill(Key{2}, &out, 2 - 1, [&] { out = 2; });
    cache.end_expectation(1); // both inserted in generation 0: kept
    CHECK(cache.keys() == 2 && cache.payload_bytes() == 2 && cache.stats().retired_keys == 0);
    cache.fill(Key{1}, &out, 1, [&] { out = 1; }); // hit marks key 1 as active
    CHECK(cache.stats().hits == 1 && cache.stats().mismatches == 0);
    cache.end_expectation(2); // key 2 unused in generation 1: retired
    CHECK(cache.keys() == 1 && cache.payload_bytes() == 1);
    CHECK(cache.stats().retired_keys == 1 && cache.stats().retired_bytes == 1);
    unsigned produced = 0;
    cache.fill(Key{2}, &out, 1, [&] { ++produced; out = 2; }); // re-admitted after retirement
    CHECK(produced == 1 && out == 2 && cache.keys() == 2 && cache.stats().inserted == 3);
    cache.end_expectation(3); // key 1 unused in generation 2: retired
    out = 0;
    cache.fill(Key{2}, &out, 1, [&] { out = 2; });
    CHECK(out == 2 && cache.keys() == 1 && cache.stats().retired_keys == 2);

    Store all(true, nullptr, Retention::all);
    all.fill(Key{1}, &out, 1, [&] { out = 1; });
    all.end_expectation(1);
    all.end_expectation(2);
    CHECK(all.keys() == 1 && all.stats().retired_keys == 0);
    return 0;
}

int retention_env_is_explicit_and_reported(const char *dir)
{
    unsetenv("RELION_CTF_CACHE_GRID_STATS_DIR");
    unsetenv("RELION_CTF_BYTE_PARITY_DIR");
    unsetenv("RELION_CTF_TRACE_DIR");
    setenv("RELION_CTF_CACHE", "1", 1);
    unsetenv("RELION_CTF_CACHE_RETENTION");
    CHECK(retention_from_env() == Retention::all);
    setenv("RELION_CTF_CACHE_RETENTION", "all", 1);
    CHECK(retention_from_env() == Retention::all);
    setenv("RELION_CTF_CACHE_RETENTION", "Active", 1);
    CHECK(retention_from_env() == Retention::all);
    setenv("RELION_CTF_CACHE_RETENTION", "active", 1);
    CHECK(retention_from_env() == Retention::active);
    setenv("RELION_CTF_CACHE_DIAGNOSTICS_DIR", dir, 1);
    unsigned char out = 0;
    {
        Job follower(3);
        CHECK(active() && active()->retention_mode() == Retention::active);
        active()->fill(Key{9}, &out, 1, [&] { out = 9; });
        end_expectation(1);
        end_expectation(2);
        CHECK(active()->keys() == 0);
        follower.flush();
    }
    std::ifstream report(std::string(dir) + "/cache-rank3.txt");
    const std::string text((std::istreambuf_iterator<char>(report)), {});
    CHECK(text.find("retention_active 1\nretired_keys 1\nretired_bytes 1\ncomplete 1\n") != std::string::npos);
    unsetenv("RELION_CTF_CACHE_DIAGNOSTICS_DIR");
    unsetenv("RELION_CTF_CACHE_RETENTION");
    unsetenv("RELION_CTF_CACHE");
    return 0;
}

int grid_reports_retirement_rows(const char *dir)
{
    const std::string path = std::string(dir) + "/grid-retired-test.tsv";
    {
        FILE *file = std::fopen(path.c_str(), "wx");
        CHECK(file);
        GridStats grid(file, 1);
        Store cache(false, &grid, Retention::active);
        unsigned char out = 0;
        for (uint64_t i = 0; i < 3; ++i) cache.fill(Key{256, 256, 19, 36, 1, 1, 0, 0, i}, &out, 4 - 3, [&] { out = 1; });
        cache.end_expectation(1);
        cache.fill(Key{256, 256, 54, 106, 1, 1}, &out, 1, [&] { out = 2; });
        cache.end_expectation(2);
        grid.finish();
    }
    std::ifstream report(path);
    const std::string text((std::istreambuf_iterator<char>(report)), {});
    CHECK(text.find("retired\t1\t0\t0\t3\t3\n") != std::string::npos);
    CHECK(text.find("iteration\t2\t4\t4\t1\t1\t0\t1\t0\t0\t0\t0\t0\n") != std::string::npos);
    CHECK(text.find("retired\t2\t3\t3\t1\t1\n") != std::string::npos);
    return 0;
}

int main(int argc, char **argv)
{
    if (argc == 2) return grid_reports_live_outcomes_and_retains_entries_across_iterations(argv[1]) ||
        grid_reports_cap_precedence_races_and_bounded_overflow(argv[1]) ||
        grid_reports_retirement_rows(argv[1]) || retention_env_is_explicit_and_reported(argv[1]);
    const int keys = keeps_existing_keys_at_capacity();
    const int bytes = payload_at_limit_falls_back_without_evicting();
    return copies_immutable_bytes_and_keys_are_exact() || keys || bytes || concurrent_misses_both_run_without_producer_lock() ||
        allocation_failure_leaves_fresh_bytes_and_can_retry() || diagnostic_recomputes_and_prefers_fresh_on_mismatch() ||
        job_is_opt_in_and_releases_all_entries() || active_retention_keeps_working_grid_within_caps() ||
        active_retention_retires_only_unused_entries_between_expectations();
}
