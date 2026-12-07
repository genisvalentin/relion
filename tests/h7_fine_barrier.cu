// Focused differential test of the two production FD1 kernels, not a refinement benchmark.
#include "src/acc/acc_ptr.h"
#include "src/acc/acc_projector.h"
#include "src/acc/acc_projectorkernel_impl.h"
#include "src/acc/cuda/cuda_kernels/diff2.cuh"
#include <cmath>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <vector>

static void ok(cudaError_t error)
{
    if (error == cudaSuccess) return;
    std::fprintf(stderr,"CUDA: %s\n", cudaGetErrorString(error));
    std::exit(1);
}

template<typename T> struct Device {
    T *data = nullptr;
    explicit Device(const std::vector<T> &host)
    {
        if (host.empty()) return;
        ok(cudaMalloc(&data, host.size() * sizeof(T)));
        ok(cudaMemcpy(data, host.data(), host.size() * sizeof(T), cudaMemcpyHostToDevice));
    }
    Device(const Device &) = delete;
    ~Device() { ok(cudaFree(data)); }
};

static cudaTextureObject_t modelTexture(cudaArray_t &arr)
{
    auto dims = make_cudaExtent(97, 193, 193);
    std::vector<float2> h(dims.width * dims.height * dims.depth);
    for (size_t i=0; i<h.size(); ++i)
        h[i] = make_float2((int(i % 67) - 33) / 40.f, (int(i % 47) - 23) / 30.f);
    auto channels = cudaCreateChannelDesc<float2>();
    ok(cudaMalloc3DArray(&arr, &channels, dims));
    cudaMemcpy3DParms p{};
    p.srcPtr = make_cudaPitchedPtr(h.data(), dims.width * sizeof(float2), dims.width, dims.height);
    p.dstArray = arr; p.extent = dims; p.kind = cudaMemcpyHostToDevice;
    ok(cudaMemcpy3D(&p));
    cudaResourceDesc r{}; r.resType = cudaResourceTypeArray; r.res.array.array = arr;
    cudaTextureDesc t{}; t.filterMode = cudaFilterModeLinear; t.readMode = cudaReadModeElementType;
    for (int i=0; i<3; ++i) t.addressMode[i] = cudaAddressModeClamp;
    cudaTextureObject_t texture;
    ok(cudaCreateTextureObject(&texture, &r, &t, nullptr));
    return texture;
}

template<int Chunk, bool Grouped, bool Elide>
static void launch(int jobs, float *eu, const float *shift, AccProjectorKernel projector, float *corr,
                   float *scores, unsigned pixels, unsigned long *rot, unsigned long *tr,
                   unsigned long *origin, unsigned long *count)
{
    if (Grouped)
        cuda_kernel_diff2_fine_pre_g<256,Chunk,Elide><<<jobs,256>>>(eu,shift,projector,corr,scores,pixels,0.3125f,rot,tr,origin,count);
    else
        cuda_kernel_diff2_fine_pre<256,Chunk,Elide><<<jobs,256>>>(eu,shift,projector,corr,scores,pixels,0.3125f,rot,tr,origin,count);
    ok(cudaGetLastError());
}

template<int Chunk, bool Grouped>
static void compare(cudaTextureObject_t texture, int radius, unsigned pixels, int jobs)
{
    const unsigned stride = 2 * radius, width = radius + 1;
    AccProjectorKernel projector(97,193,193,width,stride,1,-96,-96,1.f,radius,0,0);
    projector.mdlCplxProj = texture;
    std::vector<float> eu(jobs * 9), shift(2 * 84 * pixels), corr(pixels);
    std::vector<unsigned long> rot, tr, origin, count;
    for (int o=0; o<jobs; ++o) {
        const float angle = 0.041f * (o + 1);
        eu[9*o] = std::cos(angle); eu[9*o+1] = -std::sin(angle);
        eu[9*o+3] = std::sin(angle); eu[9*o+4] = std::cos(angle); eu[9*o+8] = 1.f;
        origin.push_back(tr.size());
        unsigned n = 1 + o % Chunk, t0 = (o * 5) % 19;
        count.push_back(n);
        for (unsigned k=0; k<n; ++k) { rot.push_back(o); tr.push_back(t0 + (Grouped ? 2*k : k)); }
    }
    for (size_t i=0; i<shift.size(); ++i) shift[i] = (int(i % 37) - 18) / 29.f;
    for (size_t i=0; i<corr.size(); ++i) corr[i] = (i % 53) * 0.001f;
    std::vector<float> seed(tr.size()), h0(tr.size()), h1(tr.size());
    for (size_t i=0; i<seed.size(); ++i) seed[i] = 0.125f * (i % 3);
    Device<float> dEu(eu), dShift(shift), dCorr(corr), a(seed), b(seed);
    Device<unsigned long> dRot(rot), dTr(tr), dOrig(origin), dN(count);
    auto oldLaunch = [&]{launch<Chunk,Grouped,false>(jobs,dEu.data,dShift.data,projector,dCorr.data,a.data,pixels,dRot.data,dTr.data,dOrig.data,dN.data);};
    auto newLaunch = [&]{launch<Chunk,Grouped,true>(jobs,dEu.data,dShift.data,projector,dCorr.data,b.data,pixels,dRot.data,dTr.data,dOrig.data,dN.data);};
    oldLaunch(); newLaunch();
    ok(cudaDeviceSynchronize());
    ok(cudaMemcpy(h0.data(), a.data, h0.size()*sizeof(float), cudaMemcpyDeviceToHost));
    ok(cudaMemcpy(h1.data(), b.data, h1.size()*sizeof(float), cudaMemcpyDeviceToHost));
    if (std::memcmp(h0.data(), h1.data(), h0.size()*sizeof(float)) != 0) {
        const char *label = Grouped ? "grouped" : "contiguous";
        for (size_t i=0; i<h0.size(); ++i) if (std::memcmp(&h0[i], &h1[i], sizeof(float))) {
            std::fprintf(stderr,"%s P=%u index=%zu %.9g != %.9g\n",label,pixels,i,h0[i],h1[i]);
            break;
        }
        std::exit(2);
    }
    cudaEvent_t start, stop;
    ok(cudaEventCreate(&start)); ok(cudaEventCreate(&stop));
    auto elapsed = [&](bool candidate) {
        ok(cudaEventRecord(start));
        for (int i=0; i<256; ++i) { if (candidate) newLaunch(); else oldLaunch(); }
        ok(cudaEventRecord(stop)); ok(cudaEventSynchronize(stop));
        float ms; ok(cudaEventElapsedTime(&ms,start,stop)); return ms * (1000.f / 256.f);
    };
    float a0 = elapsed(false), b0 = elapsed(true), b1 = elapsed(true), a1 = elapsed(false);
    std::printf("grouped=%d chunk=%d P=%u jobs=%d scores=%zu bitwise=pass old_us=%.3f/%.3f new_us=%.3f/%.3f\n",
                Grouped,Chunk,pixels,jobs,h0.size(),a0,a1,b0,b1);
    ok(cudaEventDestroy(stop)); ok(cudaEventDestroy(start));
}

int main()
{
    cudaArray_t model;
    cudaTextureObject_t t = modelTexture(model);
    compare<7,false>(t,16,256,8);   // exact tile multiple
    compare<7,false>(t,39,39*79,24);   // partial tile, local-sized job set
    compare<7,false>(t,82,83*164,32);
    compare<16,true>(t,16,17*32,32);
    compare<32,true>(t,38,39*76,96);
    compare<32,true>(t,16,0,32);  // a no-pixel job still needs a fully initialized reduction
    ok(cudaDestroyTextureObject(t)); ok(cudaFreeArray(model));
}
