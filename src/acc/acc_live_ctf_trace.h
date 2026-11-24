#ifndef ACC_LIVE_CTF_TRACE_H_
#define ACC_LIVE_CTF_TRACE_H_

// Opt-in diagnostic for the accelerated, non-tomo, single-image 2D CTF producer.
#include <atomic>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <ctime>
#include <new>

namespace acc_live_ctf_trace {

inline const char *directory()
{
    static const char *const dir = std::getenv("RELION_CTF_TRACE_DIR");
    return dir && *dir ? dir : nullptr;
}

inline uint64_t now(clockid_t clock)
{
    timespec ts{};
    if (clock_gettime(clock, &ts) != 0) return 0;
    return uint64_t(ts.tv_sec) * 1000000000 + ts.tv_nsec;
}

inline uint64_t duration(uint64_t start, uint64_t stop)
{
    return start && stop >= start ? stop - start : 0;
}

struct Record
{
    uint64_t particle, elapsed_ns, cpu_ns, bits[7];
    uint32_t iter, full_x, full_y, x, y, z, n, optics, group, flags;
};
static_assert(sizeof(Record) == 120, "Q6 trace record layout");

struct Start { uint64_t elapsed_ns, cpu_ns; };
inline Start &process_start() { static Start start{}; return start; }
inline void start_process()
{
    if (directory()) process_start() = {now(CLOCK_MONOTONIC), now(CLOCK_PROCESS_CPUTIME_ID)};
}

struct Buffer
{
    uint64_t cap = 262144;
    Record *records = nullptr;
    const char *error = nullptr;
    std::atomic<uint64_t> calls{0};
    std::atomic<uint32_t> value_bytes{0};

    Buffer()
    {
        constexpr uint64_t max_cap = 1048576;
        if (const char *env = std::getenv("RELION_CTF_TRACE_MAX_RECORDS"))
        {
            char *end = nullptr;
            const auto requested = std::strtoull(env, &end, 10);
            if (env == end || *end || requested == 0 || requested > max_cap)
            {
                error = "invalid cap (expected 1..1048576)";
                cap = 0;
                return;
            }
            cap = requested;
        }
        records = new (std::nothrow) Record[cap];
        if (!records)
        {
            error = "allocation failed";
            cap = 0;
        }
    }
    ~Buffer() { delete[] records; }
};

// First eligible caller initializes the buffer; flush only after workers have joined.
inline Buffer *&active_buffer() { static Buffer *ptr = nullptr; return ptr; }
inline Buffer &buffer()
{
    static Buffer instance;
    static const bool published = (active_buffer() = &instance, true);
    (void)published;
    return instance;
}

template<class T> uint64_t value_bits(T v)
{
    static_assert(sizeof(T) == 4 || sizeof(T) == 8, "expected RFLOAT");
    // Use a same-width integer before widening, even on big endian hosts.
    if constexpr (sizeof(T) == 4)
    {
        uint32_t bits;
        std::memcpy(&bits, &v, sizeof(bits));
        return bits;
    }
    else
    {
        uint64_t bits;
        std::memcpy(&bits, &v, sizeof(bits));
        return bits;
    }
}

enum Flag : uint32_t {
    PHASE_FLIPPED = 1u, ONLY_FLIP_PHASES = 2u, INTACT_FIRST_PEAK = 4u,
    DAMPING = 8u, PADDING = 16u, PREMULTIPLIED = 32u, INTACT_AFTER_PEAK = 64u
};

struct Sample
{
    Record *record = nullptr;
    uint64_t elapsed_start, cpu_start, elapsed_ns, cpu_ns;
    explicit Sample(bool eligible)
    {
        if (!eligible || !directory()) return;
        auto &b = buffer();
        const uint64_t slot = b.calls.fetch_add(1, std::memory_order_relaxed);
        if (slot >= b.cap) return;
        record = b.records + slot;
        elapsed_start = now(CLOCK_MONOTONIC);
        cpu_start = now(CLOCK_THREAD_CPUTIME_ID);
    }
    explicit operator bool() const { return record != nullptr; }
    void stop()
    {
        cpu_ns = duration(cpu_start, now(CLOCK_THREAD_CPUTIME_ID));
        elapsed_ns = duration(elapsed_start, now(CLOCK_MONOTONIC));
    }
    template<class T>
    void finish(uint64_t particle, uint32_t iter, uint32_t full_x, uint32_t full_y,
                uint32_t x, uint32_t y, uint32_t z, uint32_t n, uint32_t optics,
                uint32_t group, uint32_t flags, T apix, T defu, T defv, T defangle,
                T bfactor, T scale, T phase)
    {
        *record = {particle, elapsed_ns, cpu_ns,
                   {value_bits(apix), value_bits(defu), value_bits(defv), value_bits(defangle),
                    value_bits(bfactor), value_bits(scale), value_bits(phase)},
                   iter, full_x, full_y, x, y, z, n, optics, group, flags};
        auto &width = buffer().value_bytes;
        if (width.load(std::memory_order_relaxed) == 0)
            width.store(sizeof(T), std::memory_order_relaxed);
    }
};

// Header: magic, u32 endian marker/rank/record bytes/RFLOAT bytes, then
// u64 capacity/eligible calls/retained records/iterate elapsed ns/iterate CPU ns.
inline void flush(uint32_t rank)
{
    auto *b = active_buffer();
    if (!b) return;
    if (b->error)
    {
        std::fprintf(stderr, "Q6 CTF trace: %s\n", b->error);
        return;
    }
    const Start start = process_start();
    const uint64_t elapsed = duration(start.elapsed_ns, now(CLOCK_MONOTONIC));
    const uint64_t cpu = duration(start.cpu_ns, now(CLOCK_PROCESS_CPUTIME_ID));
    const uint64_t calls = b->calls.load(std::memory_order_relaxed);
    const uint64_t count = calls < b->cap ? calls : b->cap;
    const uint32_t meta[] = {0x01020304, rank, sizeof(Record), b->value_bytes.load(std::memory_order_relaxed)};
    const uint64_t totals[] = {b->cap, calls, count, elapsed, cpu};
    char path[4096];
    const int len = std::snprintf(path, sizeof(path), "%s/ctf-rank%u.bin", directory(), rank);
    if (len < 0 || size_t(len) >= sizeof(path))
    {
        std::fprintf(stderr, "Q6 CTF trace: output path too long\n");
        return;
    }
    // No disk operations on workers; exclusive create prevents overwriting a previous run.
    FILE *out = std::fopen(path, "wbx");
    if (!out) { std::perror(path); return; }
    const bool ok = std::fwrite("Q6CTF001", 1, 8, out) == 8 &&
                    std::fwrite(meta, sizeof(*meta), 4, out) == 4 &&
                    std::fwrite(totals, sizeof(*totals), 5, out) == 5 &&
                    std::fwrite(b->records, sizeof(Record), count, out) == count;
    if (std::fclose(out) != 0 || !ok)
        std::fprintf(stderr, "Q6 CTF trace: write failed: %s\n", path);
}

} // namespace acc_live_ctf_trace
#endif
