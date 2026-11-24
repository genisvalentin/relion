#ifndef ACC_CTF_CACHE_H_
#define ACC_CTF_CACHE_H_

#include "src/acc/acc_ctf_byte_parity.h"
#include <tuple>

namespace acc_ctf_cache {

using acc_ctf_byte_parity::Key;
using acc_ctf_byte_parity::Scope;
using acc_ctf_byte_parity::max_keys;
using acc_ctf_byte_parity::max_payload_bytes;

struct Stats
{
    std::array<uint64_t, size_t(Scope::count)> calls{};
    uint64_t hits = 0, inserted = 0, raced = 0, key_cap = 0, byte_cap = 0;
    uint64_t allocation = 0, different_size = 0, compared = 0, mismatches = 0;
    uint64_t retired_keys = 0, retired_bytes = 0;
};

// all: admitted entries live for the whole job (original Q6 policy).
// active: entries unused during an expectation are retired after it (I47).
enum class Retention { all, active };

// One bounded table per producer rank, drained after each expectation.
// Distinct excess geometries go in an explicit overflow row, never dropped.
class GridStats
{
    using Field = acc_ctf_byte_parity::KeyField;
    struct Grid
    {
        uint64_t full_x, full_y, x, y, z, n, optics_group;
        explicit Grid(const Key &key) : full_x(key[Field::full_x]), full_y(key[Field::full_y]),
            x(key[Field::grid_x]), y(key[Field::grid_y]), z(key[Field::grid_z]), n(key[Field::grid_n]),
            optics_group(key[Field::optics_group]) {}
        Grid() : Grid(Key{}) {}
        auto fields() const { return std::tie(full_x, full_y, x, y, z, n, optics_group); }
    };

public:
    enum Outcome { hit, inserted, raced, key_cap, byte_cap, allocation, different_size, outcome_count };
    static constexpr size_t max_grids = 32;

private:
    using Counts = std::array<uint64_t, outcome_count>;
    struct Row { Grid grid; Counts counts{}; };
    std::array<Row, max_grids> rows;
    size_t used = 0;
    Counts overflow{};
    std::array<uint64_t, size_t(Scope::count)> excluded{};
    FILE *const out;
    bool failed = false;

    static uint64_t sum(const Counts &counts)
    {
        uint64_t n = 0;
        for (auto count : counts) n += count;
        return n;
    }

    void number(uint64_t n) const { std::fprintf(out, "\t%llu", static_cast<unsigned long long>(n)); }
    void counts(const Counts &c) const
    {
        for (auto n : c) number(n);
        std::fputc('\n', out);
    }
    void flush()
    {
        if ((std::fflush(out) != 0 || std::ferror(out)) && !failed)
        {
            failed = true;
            std::fprintf(stderr, "Q6 CTF cache grid stats: write failed\n");
        }
    }

public:
    GridStats(FILE *out, unsigned rank) : out(out)
    {
        std::fprintf(out, "version\t1\nrank\t%u\n", rank);
        std::fputs("# grid: iteration full_x full_y grid_x grid_y grid_z grid_n optics_group eligible outcomes...\n"
                   "# grid_overflow: iteration eligible outcomes...\n"
                   "# excluded: iteration scope calls\n"
                   "# iteration: iteration retained_keys retained_bytes calls eligible outcomes...\n"
                   "# outcomes: hits inserted raced key_cap byte_cap allocation different_size\n"
                   "# retired: iteration retired_keys retired_bytes retained_keys retained_bytes\n", out);
        flush();
    }
    ~GridStats()
    {
        if (std::fclose(out) != 0 && !failed)
            std::fprintf(stderr, "Q6 CTF cache grid stats: close failed\n");
    }
    GridStats(const GridStats &) = delete;
    GridStats &operator=(const GridStats &) = delete;

    // Store calls these under its existing mutex; no allocation or IO here.
    void record(const Key &key, Outcome result)
    {
        const Grid grid(key);
        for (size_t i = 0; i < used; ++i)
            if (rows[i].grid.fields() == grid.fields()) { ++rows[i].counts[result]; return; }
        if (used < rows.size())
        {
            rows[used] = Row{grid, {}};
            ++rows[used++].counts[result];
        }
        else ++overflow[result];
    }
    void exclude(Scope scope) { ++excluded[size_t(scope)]; }

    // Only after expectation's workers have joined/returned. Never resets Store entries.
    void drain(int iteration, size_t keys, size_t bytes)
    {
        if (failed) return;
        Counts total = overflow;
        for (size_t i = 0; i < used; ++i)
        {
            const auto &r = rows[i];
            std::fprintf(out, "grid\t%d", iteration);
            std::apply([&](auto... fields) { (number(fields), ...); }, r.grid.fields());
            number(sum(r.counts));
            counts(r.counts);
            for (size_t j = 0; j < total.size(); ++j) total[j] += r.counts[j];
        }
        if (sum(overflow))
        {
            std::fprintf(out, "grid_overflow\t%d", iteration);
            number(sum(overflow));
            counts(overflow);
        }
        const char *const scopes[] = {"eligible", "no_ctf", "volume", "tomo", "multiple_images",
                                      "padded", "premultiplied", "even_zernike", "magnification", "shape"};
        static_assert(sizeof(scopes)/sizeof(*scopes) == size_t(Scope::count), "scope labels");
        auto calls = sum(total);
        for (size_t i = 1; i < excluded.size(); ++i)
            if (excluded[i])
            {
                std::fprintf(out, "excluded\t%d\t%s", iteration, scopes[i]);
                number(excluded[i]);
                std::fputc('\n', out);
                calls += excluded[i];
            }
        if (calls)
        {
            std::fprintf(out, "iteration\t%d", iteration);
            number(keys); number(bytes); number(calls); number(sum(total));
            counts(total);
        }
        used = 0;
        overflow = {};
        excluded = {};
        flush();
    }
    // Written after drain() when active-grid retention retires entries.
    void retired(int iteration, size_t keys, size_t bytes, size_t kept_keys, size_t kept_bytes)
    {
        if (failed) return;
        std::fprintf(out, "retired\t%d", iteration);
        number(keys); number(bytes); number(kept_keys); number(kept_bytes);
        std::fputc('\n', out);
        flush();
    }
    void finish()
    {
        if (failed) return;
        std::fputs("complete\t1\n", out);
        flush();
    }
};

class Store
{
    struct Entry
    {
        std::unique_ptr<const unsigned char[]> data;
        size_t bytes;
        uint64_t used; // generation of the last expectation that looked it up
    };
    const bool verify;
    const Retention retention;
    uint64_t generation = 0; // changed only between expectations
    GridStats *const grid;
    Stats s;
    std::map<Key, Entry> entries;
    std::mutex mutex;
    size_t payload = 0;

public:
    explicit Store(bool verify = false, GridStats *grid = nullptr, Retention retention = Retention::all)
        : verify(verify), retention(retention), grid(grid) {}
    Retention retention_mode() const { return retention; }
    size_t keys() const { return entries.size(); }
    void drain_grid_stats(int iteration) { if (grid) grid->drain(iteration, entries.size(), payload); }

    // Only between expectations, after all particle workers have joined: no
    // caller can hold a hit pointer. With Retention::active, retire entries
    // that no call looked up or inserted during the expectation just finished,
    // so the caps hold the current working grid rather than stale ones.
    void end_expectation(int iteration)
    {
        drain_grid_stats(iteration);
        if (retention != Retention::active) return;
        const std::lock_guard<std::mutex> lock(mutex);
        size_t keys = 0, bytes = 0;
        for (auto it = entries.begin(); it != entries.end();)
        {
            if (it->second.used == generation) { ++it; continue; }
            ++keys;
            bytes += it->second.bytes;
            payload -= it->second.bytes;
            it = entries.erase(it);
        }
        ++generation;
        s.retired_keys += keys;
        s.retired_bytes += bytes;
        if (grid) grid->retired(iteration, keys, bytes, entries.size(), payload);
    }
    // Inspect only after workers have joined.
    size_t payload_bytes() const { return payload; }
    const Stats &stats() const { return s; }

    void exclude(Scope scope)
    {
        if (!verify && !grid) return;
        const std::lock_guard<std::mutex> lock(mutex);
        if (verify) ++s.calls[size_t(scope)];
        if (grid) grid->exclude(scope);
    }

    template<class Producer>
    void fill(const Key &key, void *out, size_t bytes, Producer produce)
    {
        Entry *hit = nullptr;
        {
            const std::lock_guard<std::mutex> lock(mutex);
            if (verify) ++s.calls[size_t(Scope::eligible)];
            const auto it = entries.find(key);
            if (it != entries.end() && it->second.bytes == bytes)
            {
                hit = &it->second;
                hit->used = generation;
                if (grid) grid->record(key, GridStats::hit);
            }
        }
        if (hit)
        {
            // Entries are immutable; no eviction, and the job outlives workers.
            if (verify)
            {
                // Rebuild independently; if there is a mismatch use the fresh bytes.
                produce();
                const bool mismatch = std::memcmp(out, hit->data.get(), bytes) != 0;
                const std::lock_guard<std::mutex> lock(mutex);
                ++s.hits;
                ++s.compared;
                s.mismatches += mismatch;
            }
            else std::memcpy(out, hit->data.get(), bytes);
            return;
        }

        // Concurrent misses run independently. First insertion wins, other
        // callers keep fresh bytes. No producer runs under the mutex.
        produce();
        const std::lock_guard<std::mutex> lock(mutex);
        const auto it = entries.lower_bound(key);
        if (it != entries.end() && it->first == key)
        {
            it->second.used = generation;
            if (verify)
            {
                if (it->second.bytes == bytes) ++s.raced;
                else ++s.different_size;
            }
            if (grid) grid->record(key, it->second.bytes == bytes ? GridStats::raced : GridStats::different_size);
            return;
        }
        if (entries.size() >= max_keys)
        {
            if (verify) ++s.key_cap;
            if (grid) grid->record(key, GridStats::key_cap);
            return;
        }
        if (bytes > max_payload_bytes - payload)
        {
            if (verify) ++s.byte_cap;
            if (grid) grid->record(key, GridStats::byte_cap);
            return;
        }
        try
        {
            std::unique_ptr<unsigned char[]> copy(new unsigned char[bytes]);
            std::memcpy(copy.get(), out, bytes);
            entries.emplace_hint(it, key, Entry{std::move(copy), bytes, generation});
            payload += bytes;
            if (verify) ++s.inserted;
            if (grid) grid->record(key, GridStats::inserted);
        }
        catch (const std::bad_alloc &)
        {
            if (verify) ++s.allocation;
            if (grid) grid->record(key, GridStats::allocation);
        }
    }
};

} // namespace acc_ctf_cache
#endif
