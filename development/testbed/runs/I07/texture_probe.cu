// Inspect actual sm_89 texture samples for the archived I07 fine scorer inputs.
#include <cuda_runtime.h>
#include <cstdio>
#include <cstdlib>
#include <fstream>
#include <vector>
#define CK(expr) do { const auto err = (expr); if (err != cudaSuccess) { std::fprintf(stderr, "%s: %s\n", #expr, cudaGetErrorString(err)); std::exit(1); } } while (false)

__global__ void sample(cudaTextureObject_t texture, const float3* coords, float2* out, int n)
{
    const int i = blockIdx.x*blockDim.x + threadIdx.x;
    if (i < n) {
        auto p = coords[i];
        out[i] = tex3D<float2>(texture, p.x + .5f, p.y + .5f, p.z + .5f);
    }
}

template<class T> std::vector<T> read(const char* path, size_t n)
{
    std::vector<T> result(n);
    std::ifstream in(path, std::ios::binary);
    if (!in.read(reinterpret_cast<char*>(result.data()), n*sizeof(T)) || in.peek() != EOF)
        std::exit(2);
    return result;
}

int main(int argc, char** argv)
{
    if (argc != 8) return 2;
    const int x = std::atoi(argv[1]), y = std::atoi(argv[2]), z = std::atoi(argv[3]), n = std::atoi(argv[4]);
    if (x <= 0 || y <= 0 || z <= 0 || n <= 0) return 2;
    const auto grid = read<float2>(argv[5], size_t(x)*y*z);
    const auto points = read<float3>(argv[6], n);
    const auto shape = make_cudaExtent(x, y, z);
    auto desc = cudaCreateChannelDesc<float2>();
    cudaArray_t array;
    CK(cudaMalloc3DArray(&array, &desc, shape));
    cudaMemcpy3DParms copy{};
    copy.srcPtr = make_cudaPitchedPtr(const_cast<float2*>(grid.data()), x*sizeof(float2), x*sizeof(float2), y);
    copy.dstArray = array;
    copy.extent = shape;
    copy.kind = cudaMemcpyHostToDevice;
    CK(cudaMemcpy3D(&copy));
    cudaResourceDesc res{};
    res.resType = cudaResourceTypeArray;
    res.res.array.array = array;
    cudaTextureDesc td{};
    for (auto& a : td.addressMode) a = cudaAddressModeClamp;
    td.filterMode = cudaFilterModeLinear;
    td.readMode = cudaReadModeElementType;
    cudaTextureObject_t tex;
    CK(cudaCreateTextureObject(&tex, &res, &td, nullptr));
    float3 *d_points;
    float2 *d_result;
    CK(cudaMalloc(&d_points, n*sizeof(float3)));
    CK(cudaMalloc(&d_result, n*sizeof(float2)));
    CK(cudaMemcpy(d_points, points.data(), n*sizeof(float3), cudaMemcpyHostToDevice));
    sample<<<(n+255)/256, 256>>>(tex, d_points, d_result, n);
    CK(cudaGetLastError());
    std::vector<float2> result(n);
    CK(cudaMemcpy(result.data(), d_result, n*sizeof(float2), cudaMemcpyDeviceToHost));
    CK(cudaFree(d_result));
    CK(cudaFree(d_points));
    CK(cudaDestroyTextureObject(tex));
    CK(cudaFreeArray(array));
    std::ofstream out(argv[7], std::ios::binary);
    out.write(reinterpret_cast<const char*>(result.data()), n*sizeof(float2));
    out.close();
    return !out;
}
