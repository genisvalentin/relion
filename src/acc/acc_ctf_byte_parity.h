#ifndef ACC_CTF_BYTE_PARITY_H_
#define ACC_CTF_BYTE_PARITY_H_

#include <array>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <map>
#include <memory>
#include <mutex>
#include <new>
#include <optional>
#include <utility>

namespace acc_ctf_byte_parity {

using Key = std::array<uint64_t, 20>;
// Stable key layout; the live producer and grid diagnostics share these fields.
enum KeyField : size_t { full_x, full_y, grid_x, grid_y, grid_z, grid_n, optics_group,
                        data_group, flags, pixel_size, defocus_u, defocus_v, azimuth,
                        bfactor, scale, phase_shift, voltage, cs, amplitude_contrast, dose, key_fields };
static_assert(key_fields == std::tuple_size<Key>::value, "CTF key layout");
constexpr size_t max_keys = 1024;
constexpr size_t max_payload_bytes = 64 * 1024 * 1024;

enum class Scope { eligible, no_ctf, volume, tomo, multiple_images, padded, premultiplied, even_zernike, magnification, shape, count };
inline Scope scope(bool ctf, bool volume, bool tomo, bool single, bool padded,
                   bool premultiplied, bool even_zernike, bool magnification, bool shape)
{
    if (!ctf) return Scope::no_ctf;
    if (volume) return Scope::volume;
    if (tomo) return Scope::tomo;
    if (!single) return Scope::multiple_images;
    if (padded) return Scope::padded;
    if (premultiplied) return Scope::premultiplied;
    if (even_zernike) return Scope::even_zernike;
    if (magnification) return Scope::magnification;
    if (!shape) return Scope::shape;
    return Scope::eligible;
}

struct Witness
{
    uint64_t first_particle, particle;
    int first_iter, iter;
    size_t offset, first_bytes, bytes;
};

struct Stats
{
    std::array<uint64_t, size_t(Scope::count)> calls{};
    size_t keys = 0, payload_bytes = 0;
    uint64_t key_cap_drops = 0, byte_cap_drops = 0, allocation_drops = 0;
    uint64_t compared = 0, other_particle = 0, other_iteration = 0, both = 0, mismatches = 0;
    uint64_t keys_other_particle = 0, keys_other_iteration = 0, keys_both = 0;
    Witness witness{};
};

class Store
{
    struct First
    {
        std::unique_ptr<unsigned char[]> data;
        size_t bytes;
        uint64_t particle;
        int iteration;
        bool other_particle = false, other_iteration = false, both = false;
    };
    const size_t key_cap, byte_cap;
    std::map<Key, First> firsts;
    std::mutex mutex;
    Stats s;

public:
    explicit Store(size_t keys = max_keys, size_t bytes = max_payload_bytes) : key_cap(keys), byte_cap(bytes) {}
    // Read only after the workers have joined.
    const Stats &stats() const { return s; }

    void exclude(Scope reason)
    {
        const std::lock_guard<std::mutex> lock(mutex);
        ++s.calls[size_t(reason)];
    }

    void observe(const Key &key, uint64_t particle, int iteration, const void *data, size_t bytes)
    {
        const std::lock_guard<std::mutex> lock(mutex);
        ++s.calls[size_t(Scope::eligible)];
        const auto *p = static_cast<const unsigned char *>(data);
        auto it = firsts.lower_bound(key);
        if (it == firsts.end() || key < it->first)
        {
            if (s.keys >= key_cap) { ++s.key_cap_drops; return; }
            if (bytes > byte_cap - s.payload_bytes) { ++s.byte_cap_drops; return; }
            try
            {
                std::unique_ptr<unsigned char[]> copy(new unsigned char[bytes]);
                std::memcpy(copy.get(), p, bytes);
                firsts.emplace_hint(it, key, First{std::move(copy), bytes, particle, iteration});
                s.payload_bytes += bytes;
                ++s.keys;
            }
            catch (const std::bad_alloc &) { ++s.allocation_drops; }
            return;
        }

        auto &f = it->second;
        const bool other_particle = particle != f.particle, other_iteration = iteration != f.iteration;
        const bool both = other_particle && other_iteration;
        ++s.compared;
        s.other_particle += other_particle;
        s.other_iteration += other_iteration;
        s.both += both;
        s.keys_other_particle += other_particle && !f.other_particle;
        s.keys_other_iteration += other_iteration && !f.other_iteration;
        s.keys_both += both && !f.both;
        f.other_particle |= other_particle;
        f.other_iteration |= other_iteration;
        f.both |= both;
        if (bytes != f.bytes || std::memcmp(f.data.get(), p, bytes) != 0)
        {
            if (s.mismatches++ == 0)
            {
                size_t offset = 0;
                while (offset < bytes && offset < f.bytes && p[offset] == f.data[offset]) ++offset;
                s.witness = {f.particle, particle, f.iteration, iteration, offset, f.bytes, bytes};
            }
        }
    }
};

// Published by the frontend before iterate(), never changed until all workers join.
inline Store *&active() { static Store *store = nullptr; return store; }

class Job
{
    const char *dir = nullptr;
    const unsigned rank;
    std::optional<Store> store;
public:
    explicit Job(unsigned rank, bool worker = true) : rank(rank)
    {
        if (worker) dir = std::getenv("RELION_CTF_BYTE_PARITY_DIR");
        if (dir && *dir)
        {
            store.emplace();
            active() = &*store;
        }
    }
    Job(const Job &) = delete;
    Job &operator=(const Job &) = delete;
    ~Job() { if (store) active() = nullptr; }

    void flush() const
    {
        if (!store) return;
        char path[4096];
        const int len = std::snprintf(path, sizeof(path), "%s/parity-rank%u.txt", dir, rank);
        if (len < 0 || size_t(len) >= sizeof(path))
        {
            std::fprintf(stderr, "Q6 CTF byte parity: output path too long\n");
            return;
        }
        FILE *out = std::fopen(path, "wx");
        if (!out) { std::perror(path); return; }
        const auto &s = store->stats();
        const char *const scopes[] = {"eligible", "no_ctf", "volume", "tomo", "multiple_images",
                                      "padded", "premultiplied", "even_zernike", "magnification", "shape"};
        static_assert(sizeof(scopes)/sizeof(*scopes) == size_t(Scope::count), "scope labels");
        auto put = [out](const char *name, uint64_t count) {
            std::fprintf(out, "%s %llu\n", name, static_cast<unsigned long long>(count));
        };
        put("version", 1);
        put("rank", rank);
        for (size_t i = 0; i < s.calls.size(); ++i) put(scopes[i], s.calls[i]);
        put("key_cap", max_keys);
        put("byte_cap", max_payload_bytes);
        put("keys", s.keys);
        put("payload_bytes", s.payload_bytes);
        put("key_cap_drops", s.key_cap_drops);
        put("byte_cap_drops", s.byte_cap_drops);
        put("allocation_drops", s.allocation_drops);
        put("compared", s.compared);
        put("other_particle", s.other_particle);
        put("other_iteration", s.other_iteration);
        put("both", s.both);
        put("keys_other_particle", s.keys_other_particle);
        put("keys_other_iteration", s.keys_other_iteration);
        put("keys_both", s.keys_both);
        put("mismatches", s.mismatches);
        if (s.mismatches)
        {
            put("first_particle", s.witness.first_particle);
            put("particle", s.witness.particle);
            put("first_iter", s.witness.first_iter);
            put("iter", s.witness.iter);
            put("offset", s.witness.offset);
            put("first_bytes", s.witness.first_bytes);
            put("bytes", s.witness.bytes);
            std::fprintf(stderr, "Q6 CTF byte parity: mismatch on rank %u; see %s\n", rank, path);
        }
        put("complete", 1);
        const bool ok = !std::ferror(out);
        if (std::fclose(out) != 0 || !ok)
            std::fprintf(stderr, "Q6 CTF byte parity: write failed: %s\n", path);
    }
};

} // namespace acc_ctf_byte_parity
#endif
