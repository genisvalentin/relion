// Isolated CUDA regression for the copy/wait/read ordering, not a helical refinement.
#include <cuda_runtime_api.h>
#include <atomic>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <thread>

static void check(cudaError_t status, const char *operation) {
    if (status != cudaSuccess) {
        std::fprintf(stderr, "%s: %s\n", operation, cudaGetErrorString(status));
        std::exit(2);
    }
}
#define CUDA(expr) check((expr), #expr)

static void CUDART_CB hold_stream(void *arg) {
    auto &released = *static_cast<std::atomic<bool> *>(arg);
    while (!released.load(std::memory_order_acquire)) std::this_thread::yield();
}

int main() {
    constexpr int count = 1024;
    constexpr size_t bytes = count * sizeof(float);
    constexpr float sentinel = -100.f;
    float source[count], snapshot[count];
    for (int i = 0; i < count; ++i) source[i] = 0.25f * i;
    float *pinned = nullptr, *device = nullptr;
    cudaStream_t stream;
    CUDA(cudaMallocHost(reinterpret_cast<void **>(&pinned), bytes));
    CUDA(cudaMalloc(reinterpret_cast<void **>(&device), bytes));
    CUDA(cudaStreamCreateWithFlags(&stream, cudaStreamNonBlocking));
    CUDA(cudaMemcpy(device, source, bytes, cudaMemcpyHostToDevice));
    for (int phase = 0; phase < 2; ++phase) {
        for (int i = 0; i < count; ++i) pinned[i] = sentinel;
        std::atomic<bool> released{false};
        CUDA(cudaLaunchHostFunc(stream, hold_stream, &released));
        CUDA(cudaMemcpyAsync(pinned, device, bytes, cudaMemcpyDeviceToHost, stream));
        if (phase == 0) {
            // The callback prevents a copy/read race within the test itself and guarantees stale data.
            std::memcpy(snapshot, pinned, bytes);
            released.store(true, std::memory_order_release);
            CUDA(cudaStreamSynchronize(stream));
        } else {
            // Permit the transfer, wait for its completion, then consume the buffer.
            released.store(true, std::memory_order_release);
            CUDA(cudaStreamSynchronize(stream));
            std::memcpy(snapshot, pinned, bytes);
        }
        if (std::memcmp(pinned, source, bytes) != 0) return 3;
        int stale = 0;
        for (float x : snapshot) stale += x == sentinel;
        if (phase == 0 && stale != count) return 4;
        if (phase == 1 && std::memcmp(snapshot, source, bytes) != 0) return 5;
        std::printf("%s stale=%d/%d\n", phase ? "GREEN" : "RED", stale, count);
    }
    CUDA(cudaStreamDestroy(stream));
    CUDA(cudaFree(device));
    CUDA(cudaFreeHost(pinned));
}
