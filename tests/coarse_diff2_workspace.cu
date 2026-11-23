#include "src/acc/cuda/coarse_diff2_workspace.h"
#include <cstdio>
#include <cstdlib>
#include <limits>

#define REQUIRE(test) do { if (!(test)) { std::fprintf(stderr, "FAIL: %s\n", #test); std::exit(1); } } while (0)
#define CUDA(call) do { auto err = (call); if (err != cudaSuccess) { \
    std::fprintf(stderr, "%s: %s\n", #call, cudaGetErrorString(err)); std::exit(1); } } while (0)

__global__ void fillAndCheck(float2 *slice, int n, float value, int *bad)
{
    const int i = threadIdx.x;
    if (i < n) slice[i] = make_float2(value, -value);
    __syncthreads();
    if (i == 0)
    {
        // Keep a consumer outstanding across the next host-side workspace acquire.
        const auto start = clock64();
        while (clock64() - start < 200000) {}
    }
    __syncthreads();
    if (i < n && (slice[n - 1 - i].x != value || slice[n - 1 - i].y != -value)) atomicAdd(bad, 1);
}

int main(int argc, char **)
{
    int ndev = 0;
    const auto devStatus = cudaGetDeviceCount(&ndev);
    if (devStatus == cudaErrorNoDevice || devStatus == cudaErrorInsufficientDriver || (devStatus == cudaSuccess && ndev == 0))
        return 77;
    CUDA(devStatus);
    CUDA(cudaSetDevice(0));
    std::vector<cudaStream_t> streams(2);
    for (auto &s : streams) CUDA(cudaStreamCreateWithFlags(&s, cudaStreamNonBlocking));
    if (argc > 1)
    {
        {
            CoarseDiff2Workspace workspace(0, streams);
            REQUIRE(!workspace.acquire(256, 1, true).ptr);
        }
        for (auto s : streams) CUDA(cudaStreamDestroy(s));
        return 0;
    }
    cudaEvent_t fork, joins[2], beforeGrowth;
    CUDA(cudaEventCreateWithFlags(&fork, cudaEventDisableTiming));
    CUDA(cudaEventCreateWithFlags(&beforeGrowth, cudaEventDisableTiming));
    for (auto &e : joins) CUDA(cudaEventCreateWithFlags(&e, cudaEventDisableTiming));
    int *bad;
    CUDA(cudaMalloc(&bad, sizeof(int)));
    CUDA(cudaMemsetAsync(bad, 0, sizeof(int), cudaStreamPerThread));
    const std::vector<cudaStream_t> otherStreams;
    {
        CoarseDiff2Workspace workspace(0, streams);
        REQUIRE(!workspace.acquire(1200, 2, false).ptr);
        const auto initial = workspace.acquire(1200, 2, true);
        REQUIRE(initial.ptr && "eligible tiled coarse scratch must be retained");
        {
            CoarseDiff2Workspace other(0, otherStreams);
            const auto independent = other.acquire(1200, 2, true);
            REQUIRE(independent.ptr && independent.ptr != initial.ptr);
            // Production pad-1 L5 shape: T=21, P=13,612 (one class).
            constexpr size_t l5Bytes = (2 * 21 * 13612 + 2 * 13612 + 21 + 8) * sizeof(float);
            REQUIRE(other.acquire(l5Bytes, 1, true).ptr && "pad-1 L5 scratch must fit");
        }
        REQUIRE(workspace.acquire(260, 2, true).ptr == initial.ptr);
        REQUIRE(!workspace.acquire(0, 2, true).ptr);
        REQUIRE(!workspace.acquire(260, 0, true).ptr);
        REQUIRE(!workspace.acquire(CoarseDiff2Workspace::maxBytes, 2, true).ptr);
        REQUIRE(!workspace.acquire(260, std::numeric_limits<size_t>::max(), true).ptr);
        REQUIRE(!workspace.acquire(std::numeric_limits<size_t>::max(), 2, true).ptr);
        for (int it = 0; it < 128; ++it)
        {
            const size_t bytes = (it % 2) ? 260 : 516; // odd number of floats; varying stride
            const auto view = workspace.acquire(bytes, 2, true);
            REQUIRE(view.ptr == initial.ptr && view.stride >= bytes && view.stride % alignof(float2) == 0);
            CUDA(cudaEventRecord(fork, cudaStreamPerThread));
            for (int k = 0; k < 2; ++k)
            {
                auto *slice = reinterpret_cast<float2 *>(static_cast<char *>(view.ptr) + view.stride * (k ^ (it & 1)));
                CUDA(cudaStreamWaitEvent(streams[k], fork, 0));
                fillAndCheck<<<1, 64, 0, streams[k]>>>(slice, bytes / sizeof(float2), 1 + it * 2 + k, bad);
                CUDA(cudaGetLastError());
                CUDA(cudaEventRecord(joins[k], streams[k]));
                CUDA(cudaStreamWaitEvent(cudaStreamPerThread, joins[k], 0));
            }
        }
        CUDA(cudaEventRecord(beforeGrowth, cudaStreamPerThread));
        const auto grown = workspace.acquire(CoarseDiff2Workspace::maxBytes / 2, 2, true);
        REQUIRE(grown.ptr && grown.stride == CoarseDiff2Workspace::maxBytes / 2);
        CUDA(cudaEventQuery(beforeGrowth));
        REQUIRE(!workspace.acquire(grown.stride + 1, 2, true).ptr);
        REQUIRE(workspace.acquire(260, 2, true).ptr == grown.ptr);
        auto *tail = reinterpret_cast<float2 *>(static_cast<char *>(grown.ptr) + CoarseDiff2Workspace::maxBytes - sizeof(float2));
        fillAndCheck<<<1, 1, 0, streams[1]>>>(tail, 1, 999, bad);
        CUDA(cudaGetLastError());
        // No PT join here: teardown must retire the class consumer on the owning device.
        if (ndev > 1) CUDA(cudaSetDevice(1));
    }
    int device = -1;
    CUDA(cudaGetDevice(&device));
    REQUIRE(device == (ndev > 1 ? 1 : 0));
    CUDA(cudaSetDevice(0));
    for (auto s : streams) { CUDA(cudaStreamQuery(s)); CUDA(cudaStreamDestroy(s)); }
    int errors = -1;
    CUDA(cudaMemcpy(&errors, bad, sizeof(int), cudaMemcpyDeviceToHost));
    REQUIRE(errors == 0);
    for (auto e : joins) CUDA(cudaEventDestroy(e));
    CUDA(cudaEventDestroy(fork));
    CUDA(cudaEventDestroy(beforeGrowth));
    CUDA(cudaFree(bad));
    std::puts("PASS: CUDA worker scratch reuse, bounds, growth, stream ordering and teardown");
}
