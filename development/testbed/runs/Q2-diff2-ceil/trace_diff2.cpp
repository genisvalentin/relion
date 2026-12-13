#include <cuda_runtime_api.h>
#include <dlfcn.h>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <map>
#include <mutex>
#include <string>
#include <tuple>
#include <unordered_map>

struct Entry { std::string name; int p_index; };
using Key = std::tuple<std::string,unsigned,unsigned,unsigned,unsigned,unsigned,unsigned,unsigned>;
struct Trace {
    std::mutex m;
    std::unordered_map<cudaKernel_t, Entry> entries;
    std::map<Key, unsigned long> launches;
    ~Trace() {
        const char *out = std::getenv("Q2_TRACE_OUTPUT");
        if (!out || launches.empty()) return;
        FILE *f = std::fopen(out, "w");
        if (!f) std::abort();
        std::fprintf(f,"kernel\tpixels\tgrid_x\tgrid_y\tgrid_z\tblock_x\tblock_y\tblock_z\tcount\n");
        for (const auto &[key,n] : launches) {
            const auto &[name,p,gx,gy,gz,bx,by,bz] = key;
            std::fprintf(f,"%s\t%u\t%u\t%u\t%u\t%u\t%u\t%u\t%lu\n",name.c_str(),p,gx,gy,gz,bx,by,bz,n);
        }
        std::fclose(f);
    }
};
static Trace &trace() { static Trace t; return t; }
extern "C" cudaError_t __cudaGetKernel(cudaKernel_t *kernel, const void *func) {
    using Fn = cudaError_t(*)(cudaKernel_t *, const void *);
    static const auto real = reinterpret_cast<Fn>(dlsym(RTLD_NEXT, "__cudaGetKernel"));
    const auto rc = real(kernel,func);
    const char *name = nullptr;
    if (rc == cudaSuccess && cudaFuncGetName(&name,func) == cudaSuccess && name) {
        int i = -1;
        if (strstr(name,"cuda_kernel_diff2_fine") || strstr(name,"cuda_kernel_diff2_CC_fine")) i = 9;
        else if (strstr(name,"cuda_kernel_diff2_coarse") || strstr(name,"cuda_kernel_diff2_CC_coarse")) i = 10;
        else if (strstr(name,"diff2_coarse_v3_kernel")) i = 9;
        else if (strstr(name,"diff2_coarse_tiled_kernel")) i = 8;
        if (i >= 0) { std::lock_guard<std::mutex> guard(trace().m); trace().entries.emplace(*kernel,Entry{name,i}); }
    }
    return rc;
}
extern "C" cudaError_t __cudaLaunchKernel_ptsz(cudaKernel_t kernel, dim3 grid, dim3 block, void **args, size_t shared, cudaStream_t stream) {
    using Fn = cudaError_t(*)(cudaKernel_t,dim3,dim3,void **,size_t,cudaStream_t);
    static const auto real = reinterpret_cast<Fn>(dlsym(RTLD_NEXT,"__cudaLaunchKernel_ptsz"));
    const auto rc = real(kernel,grid,block,args,shared,stream);
    if (rc == cudaSuccess) {
        auto &t = trace();
        std::lock_guard<std::mutex> guard(t.m);
        auto it = t.entries.find(kernel);
        if (it != t.entries.end()) {
            unsigned p;
            std::memcpy(&p,args[it->second.p_index],sizeof(p));
            ++t.launches[{it->second.name,p,grid.x,grid.y,grid.z,block.x,block.y,block.z}];
        }
    }
    return rc;
}
