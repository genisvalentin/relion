// Shared-memory accumulation micro-benchmark (sm_89): float atomicAdd vs int32/int64 fixed-point atomicAdd vs global RED.
// Pattern: each block owns a TILE of NV voxels in shared memory; each thread issues K updates at pseudo-random voxels
// with locality (consecutive updates of a thread hit nearby voxels, like a trilinear scatter of neighbouring pixels).
#include <cstdio>
#include <cstdint>
#include <cuda_runtime.h>
#define NV 4096
__device__ __forceinline__ unsigned hash(unsigned x){x^=x>>16;x*=0x7feb352d;x^=x>>15;x*=0x846ca68b;x^=x>>16;return x;}
template<int MODE> __global__ void k(float* gout, int K, float scale){
  __shared__ float sf[NV]; __shared__ int si[NV]; __shared__ unsigned long long sl[NV];
  for(int i=threadIdx.x;i<NV;i+=blockDim.x){sf[i]=0;si[i]=0;sl[i]=0;}
  __syncthreads();
  unsigned base=hash(blockIdx.x*1024+threadIdx.x)%NV;
  for(int j=0;j<K;j++){
    unsigned v=(base + (hash(j*7919+threadIdx.x)&63))%NV;   // local neighbourhood of 64 voxels
    float val=__int_as_float(0x3f800000 | (hash(j+threadIdx.x)&0x7fff))-1.0f+0.001f;
    if(MODE==0) atomicAdd(&sf[v],val);
    else if(MODE==1) atomicAdd(&si[v],(int)(val*scale));
    else if(MODE==2) atomicAdd(&sl[v],(unsigned long long)(long long)(val*scale));
    else atomicAdd(&gout[(blockIdx.x*NV+v)%(1<<24)],val);   // global RED baseline
  }
  __syncthreads();
  if(MODE<3) for(int i=threadIdx.x;i<NV;i+=blockDim.x){
    float x = MODE==0? sf[i] : MODE==1? si[i]/scale : (float)((long long)sl[i])/scale;
    if(x!=0.f) atomicAdd(&gout[(blockIdx.x*NV+i)%(1<<24)],x);
  }
}
int main(){
  float* g; cudaMalloc(&g,sizeof(float)*(1<<24)); cudaMemset(g,0,sizeof(float)*(1<<24));
  int blocks=22*8, threads=256, K=2048; cudaEvent_t a,b; cudaEventCreate(&a); cudaEventCreate(&b);
  const char* nm[4]={"shared float atomicAdd","shared int32 fixed-point","shared int64 fixed-point","global float RED"};
  for(int m=0;m<4;m++){
    for(int rep=0;rep<2;rep++){
      cudaEventRecord(a);
      if(m==0) k<0><<<blocks,threads>>>(g,K,1e6f); if(m==1) k<1><<<blocks,threads>>>(g,K,1e6f);
      if(m==2) k<2><<<blocks,threads>>>(g,K,1e9f); if(m==3) k<3><<<blocks,threads>>>(g,K,1e6f);
      cudaEventRecord(b); cudaEventSynchronize(b); float ms; cudaEventElapsedTime(&ms,a,b);
      double n=(double)blocks*threads*K;
      if(rep==1) printf("%-28s %8.3f ms  %7.2f Gupd/s\n",nm[m],ms,n/ms/1e6);
    }
  }
  printf("err %s\n",cudaGetErrorString(cudaGetLastError()));
}
