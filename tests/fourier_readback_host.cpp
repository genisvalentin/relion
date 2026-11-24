#include "src/acc/cuda/fourier_readback_slot.h"

#include <cstdlib>
#include <iostream>
#include <cstring>
#include <stdexcept>

namespace q5 = q5_fourier_readback;
static void require(bool ok, const char *message)
{
    if (!ok) { std::cerr << message << '\n'; std::exit(1); }
}
struct HostOps
{
    using Stream = int;
    static int allocations, frees;
    static bool fail;
    static void *allocate(q5::Mode, size_t n) { ++allocations; return fail ? nullptr : std::malloc(n); }
    static void release(q5::Mode, void *p) noexcept { require(p != deferred, "must not free an in-flight destination"); ++frees; std::free(p); }
    static int waits, drains, lastStream;
    static bool failCopy, failWait, failDrain;
    static void *deferred;
    static void copy(void *dst, const void *src, size_t n, Stream s)
    {
        lastStream = s;
        std::memcpy(dst, src, n);
        deferred = dst;
        if (failCopy) throw std::runtime_error("copy error");
    }
    static void wait(Stream s)
    {
        require(lastStream == s, "wait on the submitting stream");
        ++waits;
        if (failWait) throw std::runtime_error("wait error");
        deferred = nullptr;
    }
    static bool drain(Stream s) noexcept
    {
        require(s == lastStream, "drain on the submitting stream");
        ++drains;
        if (failDrain) return false;
        deferred = nullptr;
        return true;
    }
};
bool HostOps::fail = false;
int HostOps::allocations = 0;
int HostOps::frees = 0;
int HostOps::waits = 0;
int HostOps::drains = 0;
int HostOps::lastStream = -1;
bool HostOps::failCopy = false;
bool HostOps::failWait = false;
bool HostOps::failDrain = false;
void *HostOps::deferred = nullptr;

static void reuse()
{
    {
        q5::Slot<HostOps> slot(q5::Mode::Pageable, 128);
        require(HostOps::allocations == 0, "slot must be lazy");
        void *p = slot.acquire(64);
        require(p && slot.acquire(32) == p && HostOps::allocations == 1,
                "same/smaller requests must reuse a single allocation");
    }
    require(HostOps::frees == 1, "worker exit must release the slot");
}

static void admission()
{
    q5::Slot<HostOps> off(q5::Mode::Transient, 128);
    require(!off.acquire(2), "transient mode must never acquire a slot");
    q5::Slot<HostOps> on(q5::Mode::Pinned, 128);
    const int before = HostOps::allocations;
    require(!on.acquire(129) && !on.acquire(0) && HostOps::allocations == before,
            "invalid and over-cap requests must fall back before allocating");
    void *p = on.acquire(64);
    require(p && !on.acquire(129) && on.acquire(64) == p,
            "over-cap requests must not discard an admitted slot");
    HostOps::fail = true;
    require(!on.acquire(128), "allocation failure must select transient path");
    HostOps::fail = false;
    require(on.acquire(128), "exact-cap request can be admitted");
}

static void completion()
{
    const int payload = 23;
    q5::Slot<HostOps> slot(q5::Mode::Pinned, 128);
    void *dest = slot.acquire(sizeof(payload));
    slot.copyAndWait(&payload, sizeof(payload), 4);
    require(!HostOps::deferred && HostOps::waits == 1 &&
            std::memcmp(dest, &payload, sizeof(payload)) == 0,
            "destination must be complete before exposing bytes to conversion");
}

static void errorRetirement(bool copyError, bool drainError)
{
    const int payload = 23, before = HostOps::frees, drained = HostOps::drains;
    HostOps::failCopy = copyError;
    HostOps::failWait = !copyError;
    HostOps::failDrain = drainError;
    {
        q5::Slot<HostOps> slot(q5::Mode::Pinned, 128);
        require(slot.acquire(sizeof(payload)), "allocation must succeed");
        try {
            slot.copyAndWait(&payload, sizeof(payload), 9);
            require(false, "transfer error must escape, not fall back");
        } catch (const std::runtime_error &) {
            require(!slot.acquire(sizeof(payload)) && !slot.acquire(128),
                    "failed copy/wait must not permit reuse or growth");
        }
    }
    require(HostOps::drains == drained + 1, "destructor must attempt completion");
    require(HostOps::frees == before + !drainError, "free only after proven completion");
    if (drainError) std::free(HostOps::deferred); // simulated device now stopped
    HostOps::deferred = nullptr;
}

int main()
{
    reuse(); admission(); completion();
    errorRetirement(true, false); errorRetirement(false, true);
}
