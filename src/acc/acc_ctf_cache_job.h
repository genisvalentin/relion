#ifndef ACC_CTF_CACHE_JOB_H_
#define ACC_CTF_CACHE_JOB_H_

#include "src/acc/acc_ctf_cache.h"

namespace acc_ctf_cache {

// Published before iterate(); read by workers; reset only after they join.
inline Store *&active() { static Store *store = nullptr; return store; }

// Called by iterate() on the controlling thread after expectation() has
// joined its particle workers: drains grid stats and applies retention.
inline void end_expectation(int iteration)
{
    if (auto *store = active()) store->end_expectation(iteration);
}
inline void drain_grid_stats(int iteration) { end_expectation(iteration); }

// RELION_CTF_CACHE_RETENTION: unset/empty/"all" keeps every admitted entry
// for the job; "active" retires entries unused in the finished expectation.
// Anything else is reported and keeps the original policy.
inline Retention retention_from_env()
{
    const char *value = std::getenv("RELION_CTF_CACHE_RETENTION");
    if (!value || !*value || std::strcmp(value, "all") == 0) return Retention::all;
    if (std::strcmp(value, "active") == 0) return Retention::active;
    std::fprintf(stderr, "Q6 CTF cache: unknown RELION_CTF_CACHE_RETENTION=%s; keeping all entries\n", value);
    return Retention::all;
}

class Job
{
    const unsigned rank;
    const char *dir = nullptr;
    std::unique_ptr<GridStats> grid;
    std::optional<Store> store;

public:
    explicit Job(unsigned rank, bool worker = true) : rank(rank)
    {
        if (!worker || acc_ctf_byte_parity::active()) return;
        const char *trace = std::getenv("RELION_CTF_TRACE_DIR");
        if (trace && *trace) return; // Preserve real producer timing in the existing trace.
        const char *enabled = std::getenv("RELION_CTF_CACHE");
        if (!enabled || std::strcmp(enabled, "1") != 0) return;
        dir = std::getenv("RELION_CTF_CACHE_DIAGNOSTICS_DIR");
        const char *grid_dir = std::getenv("RELION_CTF_CACHE_GRID_STATS_DIR");
        // Keep recompute-hit mode separate even if both settings are supplied.
        if ((!dir || !*dir) && grid_dir && *grid_dir)
        {
            char path[4096];
            const int len = std::snprintf(path, sizeof(path), "%s/cache-grid-rank%u.tsv", grid_dir, rank);
            if (len < 0 || size_t(len) >= sizeof(path))
                std::fprintf(stderr, "Q6 CTF cache grid stats: output path too long\n");
            else if (FILE *out = std::fopen(path, "wx"))
            {
                grid.reset(new (std::nothrow) GridStats(out, rank));
                if (!grid)
                {
                    std::fclose(out);
                    std::fprintf(stderr, "Q6 CTF cache grid stats: allocation failed\n");
                }
            }
            else std::perror(path);
        }
        try { store.emplace(dir && *dir, grid.get(), retention_from_env()); }
        catch (const std::bad_alloc &) { return; }
        active() = &*store;
    }
    Job(const Job &) = delete;
    Job &operator=(const Job &) = delete;
    ~Job() { if (store) active() = nullptr; }

    void flush()
    {
        if (grid && store) grid->finish();
        if (!store || !dir || !*dir) return;
        char path[4096];
        const int len = std::snprintf(path, sizeof(path), "%s/cache-rank%u.txt", dir, rank);
        if (len < 0 || size_t(len) >= sizeof(path))
        {
            std::fprintf(stderr, "Q6 CTF cache: output path too long\n");
            return;
        }
        FILE *out = std::fopen(path, "wx");
        if (!out) { std::perror(path); return; }
        auto put = [out](const char *name, uint64_t n) {
            std::fprintf(out, "%s %llu\n", name, static_cast<unsigned long long>(n));
        };
        const auto &s = store->stats();
        const char *const scopes[] = {"eligible", "no_ctf", "volume", "tomo", "multiple_images",
                                      "padded", "premultiplied", "even_zernike", "magnification", "shape"};
        static_assert(sizeof(scopes)/sizeof(*scopes) == size_t(Scope::count), "scope labels");
        put("version", 1);
        put("rank", rank);
        for (size_t i = 0; i < s.calls.size(); ++i) put(scopes[i], s.calls[i]);
        put("payload_bytes", store->payload_bytes());
        put("hits", s.hits);
        put("inserted", s.inserted);
        put("raced", s.raced);
        put("key_cap", s.key_cap);
        put("byte_cap", s.byte_cap);
        put("allocation", s.allocation);
        put("different_size", s.different_size);
        put("compared", s.compared);
        put("mismatches", s.mismatches);
        put("retention_active", store->retention_mode() == Retention::active);
        put("retired_keys", s.retired_keys);
        put("retired_bytes", s.retired_bytes);
        put("complete", 1);
        const bool ok = !std::ferror(out);
        if (std::fclose(out) != 0 || !ok)
            std::fprintf(stderr, "Q6 CTF cache: write failed: %s\n", path);
        if (s.mismatches)
            std::fprintf(stderr, "Q6 CTF cache: byte mismatch on rank %u; see %s\n", rank, path);
    }
};

} // namespace acc_ctf_cache
#endif
