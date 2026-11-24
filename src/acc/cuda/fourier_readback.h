#ifndef RELION_Q5_FOURIER_READBACK_H
#define RELION_Q5_FOURIER_READBACK_H

#include <cuda_runtime_api.h>
#include <cerrno>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <stdexcept>
#include <string>

#include "src/acc/cuda/fourier_readback_slot.h"

namespace q5_fourier_readback {
inline Mode parseMode(const char *value)
{
    if (value && std::strcmp(value, "pageable") == 0) return Mode::Pageable;
    if (value && std::strcmp(value, "pinned") == 0) return Mode::Pinned;
    return Mode::Transient;
}

// Maximum retained host bytes per submitting worker, not per controller.
constexpr std::size_t maxBytes = 2 * 1024 * 1024;
inline std::size_t configuredCap()
{
    const char *value = std::getenv("RELION_Q5_FOURIER_READBACK_CAP_BYTES");
    if (!value) return maxBytes;
    if (*value < '0' || *value > '9') return 0;
    char *end;
    errno = 0;
    const auto parsed = std::strtoull(value, &end, 10);
    if (errno || *end) return 0;
    return parsed > maxBytes ? maxBytes : static_cast<std::size_t>(parsed);
}

struct Failure : std::runtime_error { using std::runtime_error::runtime_error; };
constexpr std::size_t pageableAlignment = 64; // same alignment as AccPtr

struct CudaOps
{
    using Stream = cudaStream_t;
    static void check(cudaError_t status, const char *operation)
    {
        if (status != cudaSuccess)
            throw Failure(std::string("Q5 Fourier readback: ") + operation +
                                     ": " + cudaGetErrorString(status));
    }
    static void *allocate(Mode mode, std::size_t bytes)
    {
        void *p = nullptr;
        if (mode == Mode::Pageable)
            return posix_memalign(&p, pageableAlignment, bytes) == 0 ? p : nullptr;

        // Do not turn a pending CUDA error into an allocation fallback.
        check(cudaPeekAtLastError(), "before cudaMallocHost");
        const auto status = cudaMallocHost(&p, bytes);
        if (status == cudaErrorMemoryAllocation || status == cudaErrorNotSupported ||
            status == cudaErrorOperatingSystem)
        {
            const auto last = cudaGetLastError();
            if (last != status) check(last, "after cudaMallocHost");
            return nullptr;
        }
        check(status, "cudaMallocHost");
        return p;
    }
    static void release(Mode mode, void *p) noexcept
    {
        if (mode == Mode::Pageable) { std::free(p); return; }
        const auto status = cudaFreeHost(p);
        if (status != cudaSuccess)
        {
            std::fprintf(stderr, "Q5 Fourier readback cudaFreeHost: %s\n", cudaGetErrorString(status));
            std::abort(); // do not silently grow past the one-slot cap
        }
    }
    static void copy(void *dest, const void *source, std::size_t bytes, Stream stream)
    {
        check(cudaMemcpyAsync(dest, source, bytes, cudaMemcpyDeviceToHost, stream), "cudaMemcpyAsync D2H");
    }
    static void wait(Stream stream) { check(cudaStreamSynchronize(stream), "cudaStreamSynchronize"); }
    static bool drain(Stream stream) noexcept
    {
        const auto status = cudaStreamSynchronize(stream);
        if (status == cudaSuccess) return true;
        std::fprintf(stderr, "Q5 Fourier readback: retaining an unconfirmed D2H destination: %s\n",
                     cudaGetErrorString(status));
        return false;
    }
};
class WorkerSlot : public Slot<CudaOps>
{
public:
    WorkerSlot(Mode mode, std::size_t cap, bool verify = false)
        : Slot<CudaOps>(mode, cap), mode(mode), verify(verify) {}
    const Mode mode;
    const bool verify;
};
}
#endif
