#ifndef ACC_CTF_CACHE_H_
#define ACC_CTF_CACHE_H_

#include "src/acc/acc_ctf_cache_key.h"
#include <array>
#include <cstdint>
#include <cstring>
#include <map>
#include <memory>
#include <mutex>
#include <new>

namespace acc_ctf_cache {

using acc_ctf_cache_key::Key;
using acc_ctf_cache_key::Scope;
using acc_ctf_cache_key::max_keys;
using acc_ctf_cache_key::max_payload_bytes;

struct Stats
{
    std::array<uint64_t, size_t(Scope::count)> calls{};
    uint64_t hits = 0, inserted = 0, raced = 0, key_cap = 0, byte_cap = 0;
    uint64_t allocation = 0, different_size = 0, compared = 0, mismatches = 0;
};

class Store
{
    struct Entry
    {
        std::unique_ptr<const unsigned char[]> data;
        size_t bytes;
    };
    const bool verify;
    Stats s;
    std::map<Key, Entry> entries;
    std::mutex mutex;
    size_t payload = 0;

public:
    explicit Store(bool verify = false) : verify(verify) {}
    // Inspect only after workers have joined.
    size_t payload_bytes() const { return payload; }
    const Stats &stats() const { return s; }

    void exclude(Scope scope)
    {
        if (!verify) return;
        const std::lock_guard<std::mutex> lock(mutex);
        ++s.calls[size_t(scope)];
    }

    template<class Producer>
    void fill(const Key &key, void *out, size_t bytes, Producer produce)
    {
        const Entry *hit = nullptr;
        {
            const std::lock_guard<std::mutex> lock(mutex);
            if (verify) ++s.calls[size_t(Scope::eligible)];
            const auto it = entries.find(key);
            if (it != entries.end() && it->second.bytes == bytes) hit = &it->second;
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
            if (verify)
            {
                if (it->second.bytes == bytes) ++s.raced;
                else ++s.different_size;
            }
            return;
        }
        if (entries.size() >= max_keys)
        {
            if (verify) ++s.key_cap;
            return;
        }
        if (bytes > max_payload_bytes - payload)
        {
            if (verify) ++s.byte_cap;
            return;
        }
        try
        {
            std::unique_ptr<unsigned char[]> copy(new unsigned char[bytes]);
            std::memcpy(copy.get(), out, bytes);
            entries.emplace_hint(it, key, Entry{std::move(copy), bytes});
            payload += bytes;
            if (verify) ++s.inserted;
        }
        catch (const std::bad_alloc &)
        {
            if (verify) ++s.allocation;
        }
    }
};

} // namespace acc_ctf_cache
#endif
