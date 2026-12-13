// X10 microbenchmark: per-particle CUDA submission patterns (census-shaped) — stream launches vs CUDA graphs vs
// readback removal. One "particle" = SEG segments x (NH2D tiny pageable H2D + KPS tiny kernels + 1 tiny pageable D2H
// readback that the host waits on). Census (BG v7 rank 1): 58.5 launches, ~11 D2H (7.5 tiny), ~20 tiny H2D per particle.
#include <cstdio>
#include <cstdlib>
#include <thread>
#include <vector>
#include <chrono>
#include <cuda_runtime.h>
#define CK(x) do{cudaError_t e=(x); if(e!=cudaSuccess){printf("CUDA %s @%d\n",cudaGetErrorString(e),__LINE__);exit(1);}}while(0)
__global__ void tiny(float* a, int n, float s){ int i=blockIdx.x*blockDim.x+threadIdx.x; if(i<n) a[i]=a[i]*s+1.f; }
const int SEG=11, KPS=5, NH2D=2, N=4096;
enum Mode {STREAM=0, GRAPH_SEG=1, GRAPH_PARTICLE=2, STREAM_NOREADBACK=3};
const char* names[]={"stream launches + 11 readbacks (today)","graph per segment + 11 readbacks","one graph per particle, 1 readback","stream launches, 1 readback"};
void worker(int mode, int P, double* us){
  cudaStream_t st; CK(cudaStreamCreateWithFlags(&st,cudaStreamNonBlocking));
  float *d; CK(cudaMalloc(&d,N*sizeof(float)*4)); float* h=(float*)malloc(4096); float r;
  cudaGraphExec_t gseg=nullptr, gpart=nullptr;
  auto seg_kernels=[&](){ for(int k=0;k<KPS;k++) tiny<<<N/256,256,0,st>>>(d+(k%4)*N,N,1.0001f); };
  if(mode==GRAPH_SEG||mode==GRAPH_PARTICLE){
    cudaGraph_t g; CK(cudaStreamBeginCapture(st,cudaStreamCaptureModeThreadLocal));
    int reps = mode==GRAPH_SEG?1:SEG; for(int s=0;s<reps;s++) seg_kernels();
    CK(cudaStreamEndCapture(st,&g)); CK(cudaGraphInstantiate(mode==GRAPH_SEG?&gseg:&gpart,g,0)); CK(cudaGraphDestroy(g));
  }
  auto t0=std::chrono::steady_clock::now();
  for(int p=0;p<P;p++){
    if(mode==GRAPH_PARTICLE){
      for(int s=0;s<SEG;s++) for(int u=0;u<NH2D;u++) CK(cudaMemcpyAsync(d+3*N,h,256,cudaMemcpyHostToDevice,st));
      CK(cudaGraphLaunch(gpart,st));
      CK(cudaMemcpyAsync(&r,d,4,cudaMemcpyDeviceToHost,st)); CK(cudaStreamSynchronize(st));
      continue;
    }
    for(int s=0;s<SEG;s++){
      for(int u=0;u<NH2D;u++) CK(cudaMemcpyAsync(d+3*N,h,256,cudaMemcpyHostToDevice,st));
      if(mode==GRAPH_SEG) CK(cudaGraphLaunch(gseg,st)); else seg_kernels();
      if(mode!=STREAM_NOREADBACK || s==SEG-1){ CK(cudaMemcpyAsync(&r,d,4,cudaMemcpyDeviceToHost,st)); CK(cudaStreamSynchronize(st)); }
    }
  }
  CK(cudaStreamSynchronize(st));
  *us=std::chrono::duration<double,std::micro>(std::chrono::steady_clock::now()-t0).count()/P;
  if(gseg) cudaGraphExecDestroy(gseg); if(gpart) cudaGraphExecDestroy(gpart);
  cudaFree(d); free(h); cudaStreamDestroy(st);
}
int main(int argc,char**argv){ int TT=argc>1?atoi(argv[1]):4;
  CK(cudaFree(0));
  for(int T: {TT}) for(int m=0;m<4;m++){
    int P=1500; std::vector<std::thread> th; std::vector<double> us(T);
    auto t0=std::chrono::steady_clock::now();
    for(int t=0;t<T;t++) th.emplace_back(worker,m,P,&us[t]);
    for(auto&x:th) x.join();
    double wall=std::chrono::duration<double>(std::chrono::steady_clock::now()-t0).count();
    double mean=0; for(double u:us) mean+=u/T;
    printf("threads %d | %-42s | %7.1f us/particle per thread | %8.0f particles/s\n",T,names[m],mean,T*P/wall);
  }
  printf("err %s\n",cudaGetErrorString(cudaGetLastError()));
}
