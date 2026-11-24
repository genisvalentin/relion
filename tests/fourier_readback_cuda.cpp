#include "src/acc/cuda/fourier_readback.h"

#include <array>
#include <atomic>
#include <chrono>
#include <cstdint>
#include <stdexcept>
#include <thread>

namespace q5 = q5_fourier_readback;
static void require(bool ok, const char *message)
{
    if (!ok) throw std::runtime_error(message);
}
static void CUDART_CB gate(void *arg)
{
    auto &ready = *static_cast<std::atomic<bool> *>(arg);
    while (!ready.load(std::memory_order_acquire)) std::this_thread::yield();
}

int main(int argc, char **argv)
{
    using q5::CudaOps;
    require(q5::parseMode(nullptr) == q5::Mode::Transient &&
            q5::parseMode("1") == q5::Mode::Transient &&
            q5::parseMode("pageable") == q5::Mode::Pageable &&
            q5::parseMode("pinned") == q5::Mode::Pinned, "explicit modes only");
    if (argc == 2 && std::strcmp(argv[1], "--config-only") == 0)
    {
        unsetenv("RELION_Q5_FOURIER_READBACK_CAP_BYTES");
        require(q5::configuredCap() == q5::maxBytes, "default cap");
        setenv("RELION_Q5_FOURIER_READBACK_CAP_BYTES", "1", 1);
        require(q5::configuredCap() == 1, "explicit reduced cap");
        setenv("RELION_Q5_FOURIER_READBACK_CAP_BYTES", "9999999", 1);
        require(q5::configuredCap() == q5::maxBytes, "cap must not exceed hard limit");
        setenv("RELION_Q5_FOURIER_READBACK_CAP_BYTES", "-1", 1);
        require(q5::configuredCap() == 0, "invalid cap disables reuse");
        q5::WorkerSlot slot(q5::Mode::Pageable, 256);
        void *p = slot.acquire(128);
        require(p && reinterpret_cast<std::uintptr_t>(p) % q5::pageableAlignment == 0,
                "reused pageable allocation must match transient alignment");
        std::puts("Q5 Fourier readback modes, caps and pageable alignment passed");
        return 0;
    }
    int count = 0;
    const auto status = cudaGetDeviceCount(&count);
    if (status == cudaErrorNoDevice || (status == cudaSuccess && count == 0)) return 77;
    CudaOps::check(status, "cudaGetDeviceCount");
    CudaOps::check(cudaSetDevice(0), "cudaSetDevice");
    cudaStream_t stream;
    CudaOps::check(cudaStreamCreateWithFlags(&stream, cudaStreamNonBlocking), "cudaStreamCreateWithFlags");
    std::array<unsigned, 513> input;
    for (unsigned i = 0; i < input.size(); ++i) input[i] = i * 0xfedc0123u;
    const size_t bytes = sizeof(input);
    void *device;
    CudaOps::check(cudaMalloc(&device, bytes), "cudaMalloc");

    for (auto mode : {q5::Mode::Pageable, q5::Mode::Pinned})
    {
        q5::WorkerSlot slot(mode, bytes);
        require(!slot.acquire(bytes + 1), "over-cap must not allocate");
        void *dest = slot.acquire(bytes);
        require(dest && slot.acquire(bytes / 2) == dest, "CUDA allocation and slot reuse required");
        for (int rep = 0; rep < 2; ++rep)
        {
            input[7] ^= 0x10203040;
            CudaOps::check(cudaMemcpy(device, input.data(), bytes, cudaMemcpyHostToDevice),
                           "cudaMemcpy H2D test payload");
            std::memset(dest, 0x55, bytes);
            std::atomic<bool> ready{false};
            CudaOps::check(cudaLaunchHostFunc(stream, gate, &ready), "cudaLaunchHostFunc");
            std::thread release([&] {
                std::this_thread::sleep_for(std::chrono::milliseconds(25));
                ready.store(true, std::memory_order_release);
            });
            try {
                slot.copyAndWait(device, bytes, stream);
            } catch (...) { release.join(); throw; }
            const bool producerUngated = ready.load(std::memory_order_acquire);
            release.join();
            require(producerUngated, "readback returned before the stream gate opened");
            require(std::memcmp(input.data(), dest, bytes) == 0, "readback byte mismatch");
            require(slot.acquire(bytes) == dest, "copy completion must permit reuse");
        }
    }
    CudaOps::check(cudaFree(device), "cudaFree");
    CudaOps::check(cudaStreamDestroy(stream), "cudaStreamDestroy");
    std::puts("CUDA pageable/pinned gate, byte parity, reuse and cap passed");
}
