// Integration regression: main/OpenMP thread 0 owns H8 cache entries on
// class streams, and tears down every optimiser before the allocator.
#include "src/acc/cuda/cuda_ml_optimiser.h"
#include <algorithm>
#include <cstdio>
#include <cstdlib>
#include <memory>
#include <vector>

namespace {
std::vector<cudaStream_t> watched;
unsigned destroyed = 0;
std::vector<cudaStream_t> recorded;
void require(bool ok, const char *message)
{
    if (!ok) {
        std::fprintf(stderr, "H15 FAIL: %s\n", message);
        std::exit(1);
    }
}
}

// Count the real destroy rather than passing a known-dead handle to CUDA.
extern "C" cudaError_t CUDARTAPI __real_cudaStreamDestroy(cudaStream_t);
extern "C" cudaError_t CUDARTAPI __wrap_cudaStreamDestroy(cudaStream_t stream)
{
    if (std::find(watched.begin(), watched.end(), stream) != watched.end())
        ++destroyed;
    return __real_cudaStreamDestroy(stream);
}

extern "C" cudaError_t CUDARTAPI __real_cudaEventRecord_ptsz(cudaEvent_t, cudaStream_t);
extern "C" cudaError_t CUDARTAPI __wrap_cudaEventRecord_ptsz(cudaEvent_t event, cudaStream_t stream)
{
    const auto rc = __real_cudaEventRecord_ptsz(event, stream);
    if (rc == cudaSuccess && std::find(watched.begin(), watched.end(), stream) != watched.end())
        recorded.push_back(stream);
    return rc;
}

int main()
{
    setenv("RELION_H8_TCACHE", "1", 1);
    setenv("RELION_H8_LOCKSTATS", "1", 1);
    setenv("RELION_H8_TCACHE_MB", "32", 1);
    setenv("RELION_PREP_PRIORITY", "1", 1);
    HANDLE_ERROR(cudaSetDevice(0));
    MlOptimiser ml;
    ml.mymodel.nr_classes = 1;
    ml.mymodel.data_dim = 2;
    ml.mymodel.ref_dim = 3;
    auto bundle = std::make_unique<MlDeviceBundle>(&ml);
    bundle->setDevice(0);
    bundle->allocator = new CudaCustomAllocator(8U << 20, 256);
    auto first = std::make_unique<MlOptimiserCuda>(&ml, bundle.get(), "h15");
    auto later = std::make_unique<MlOptimiserCuda>(&ml, bundle.get(), "h15");
    first->resetData();
    later->resetData();
    const auto cls = first->classStreams[0];
    const auto prep = first->prepStream;
    require(prep != cudaStreamPerThread, "priority stream did not engage");
    watched = {cls, prep, later->classStreams[0], later->prepStream};
    auto *allocator = bundle->allocator;

    // Fill one TLS cache before returning the blocks; allocating/freeing each
    // block in turn would just hit the same entry. Alternate both owned streams.
    std::vector<CudaCustomAllocator::Alloc*> blocks;
    for (unsigned i = 0; i < 256; ++i) {
        const auto stream = i % 2 ? prep : cls;
        auto *block = allocator->allocCached(256, stream);
        HANDLE_ERROR(cudaMemsetAsync(block->getPtr(), 7, 256, stream));
        blocks.push_back(block);
    }
    auto *tail1 = allocator->allocCached(256, cudaStreamPerThread);
    auto *tail2 = allocator->allocCached(256, cudaStreamPerThread);
    HANDLE_ERROR(cudaDeviceSynchronize());
    for (unsigned i = 0; i < blocks.size(); ++i)
        allocator->deferFreeCached(blocks[i], i % 2 ? prep : cls, false);
    const auto evictions = H8LockStats::get().tc_evicts.load();
    first.reset();
    require(destroyed == 0, "optimiser destroyed streams while its cached frees were still reachable");
    recorded.clear();
    allocator->deferFreeCached(tail1, cudaStreamPerThread, false);
    allocator->deferFreeCached(tail2, cudaStreamPerThread, false);
    require(H8LockStats::get().tc_evicts.load() == evictions + 2,
            "did not exercise both cached evictions");
    require(recorded == std::vector<cudaStream_t>{cls, prep},
            "CUDA did not record events on both streams of the earlier optimiser");
    later.reset();
    require(destroyed == 0, "stream retired before allocator teardown");
    bundle.reset();
    require(destroyed == watched.size(), "bundle failed to release all four owned streams exactly once");
    std::puts("H15_STREAM_LIFETIME_PASS");
}
