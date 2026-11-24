#include <cuda_runtime.h>
#include <algorithm>
#include <cmath>
#include <cstdint>
#include <cstring>
#include <fstream>
#include <iostream>
#include <iterator>
#include <string>
#include <vector>
#ifndef _CUDA_ENABLED
#define _CUDA_ENABLED
#endif
#include "src/acc/cuda/cuda_settings.h"
#include "src/acc/cuda/cuda_kernels/diff2_coarse_tiled.cuh"
#include "src/acc/i21_capture_format.h"
#define CK(x) do{cudaError_t e=(x);if(e!=cudaSuccess){std::cerr<<#x<<": "<<cudaGetErrorString(e)<<"\n";return 2;}}while(0)
struct Meta{uint32_t o,t,p;int impl,cfg;int mdlX,mdlY,mdlZ,imgX,imgY,imgZ,maxR,initY,initZ;float pad;int hasCplx;};
struct Reader{const std::vector<uint8_t>&b;size_t at=0;template<class T> T take(){if(at+sizeof(T)>b.size())throw std::runtime_error("short payload");T v;memcpy(&v,b.data()+at,sizeof v);at+=sizeof v;return v;}template<class T>std::vector<T> vec(size_t n){if(n>(b.size()-at)/sizeof(T))throw std::runtime_error("short array");std::vector<T>v(n);memcpy(v.data(),b.data()+at,n*sizeof(T));at+=n*sizeof(T);return v;}};
static cudaArray_t array(const void*src,int x,int y,int z,cudaChannelFormatDesc cd,size_t elem){cudaArray_t a=nullptr;cudaExtent ex=make_cudaExtent(x,y,z);cudaMalloc3DArray(&a,&cd,ex);cudaMemcpy3DParms cp{};cp.srcPtr=make_cudaPitchedPtr((void*)src,x*elem,x,y);cp.dstArray=a;cp.extent=ex;cp.kind=cudaMemcpyHostToDevice;cudaMemcpy3D(&cp);return a;}
static cudaTextureObject_t tex(cudaArray_t a){cudaResourceDesc r{};r.resType=cudaResourceTypeArray;r.res.array.array=a;cudaTextureDesc t{};t.addressMode[0]=t.addressMode[1]=t.addressMode[2]=cudaAddressModeClamp;t.filterMode=cudaFilterModeLinear;t.readMode=cudaReadModeElementType;t.normalizedCoords=0;cudaTextureObject_t o=0;cudaCreateTextureObject(&o,&r,&t,nullptr);return o;}
template<class T>static T* upload(const std::vector<T>&v){T*d=nullptr;cudaMalloc(&d,v.size()*sizeof(T));cudaMemcpy(d,v.data(),v.size()*sizeof(T),cudaMemcpyHostToDevice);return d;}
int main(int argc,char**argv){if(argc!=2){std::cerr<<"usage: i21_replay capture.bin\n";return 2;}try{
 auto b=i21::read(argv[1]);Reader r{b};Meta m=r.take<Meta>();auto tx=r.vec<XFLOAT>(m.t),ty=r.vec<XFLOAT>(m.t),tz=r.vec<XFLOAT>(m.t),corr=r.vec<XFLOAT>(m.p),re=r.vec<XFLOAT>(m.p),im=r.vec<XFLOAT>(m.p),eu=r.vec<XFLOAT>((size_t)m.o*9),seed=r.vec<XFLOAT>((size_t)m.o*m.t);size_t mn=(size_t)m.mdlX*m.mdlY*m.mdlZ;auto mr=r.vec<XFLOAT>(mn),mi=r.vec<XFLOAT>(mn);std::vector<float2> mc;if(m.hasCplx)mc=r.vec<float2>(mn);auto gold=r.vec<XFLOAT>((size_t)m.o*m.t);if(r.at!=b.size())throw std::runtime_error("trailing payload");
 auto ar=array(mr.data(),m.mdlX,m.mdlY,m.mdlZ,cudaCreateChannelDesc<XFLOAT>(),sizeof(XFLOAT));auto ai=array(mi.data(),m.mdlX,m.mdlY,m.mdlZ,cudaCreateChannelDesc<XFLOAT>(),sizeof(XFLOAT));auto tr=tex(ar),ti=tex(ai);AccProjectorKernel pk(m.mdlX,m.mdlY,m.mdlZ,m.imgX,m.imgY,m.imgZ,m.initY,m.initZ,m.pad,m.maxR,tr,ti);
#if !defined(PROJECTOR_NO_TEXTURES)
 if(m.hasCplx){auto ac=array(mc.data(),m.mdlX,m.mdlY,m.mdlZ,cudaCreateChannelDesc(32,32,0,0,cudaChannelFormatKindFloat),sizeof(float2));pk.mdlCplx=tex(ac);}
#endif
 auto dx=upload(tx),dy=upload(ty),dc=upload(corr),dr=upload(re),di=upload(im),de=upload(eu),dseed=upload(seed);size_t no=(size_t)m.o*m.t;XFLOAT *out=nullptr,*scratch=nullptr;cudaMalloc(&out,no*sizeof(XFLOAT));cudaMemcpy(out,dseed,no*sizeof(XFLOAT),cudaMemcpyDeviceToDevice);cudaMalloc(&scratch,d2c_tiled::scratchFloats(m.t,m.p)*sizeof(XFLOAT));d2c_tiled::prepare(scratch,dx,dy,dr,di,dc,m.t,m.p,pk,0,m.impl==2);if(m.impl==2)d2c_tiled::launchAll<true>(m.cfg,de,reinterpret_cast<float2*>(scratch),scratch+2*(size_t)m.t*m.p,scratch+2*(size_t)m.t*m.p+m.p,scratch+2*(size_t)m.t*m.p+2*(size_t)m.p,pk,out,m.o,m.t,m.p,0);else d2c_tiled::launchAll<false>(m.cfg,de,reinterpret_cast<float2*>(scratch),scratch+2*(size_t)m.t*m.p,scratch+2*(size_t)m.t*m.p+m.p,scratch+2*(size_t)m.t*m.p+2*(size_t)m.p,pk,out,m.o,m.t,m.p,0);CK(cudaDeviceSynchronize());std::vector<XFLOAT>got(no);CK(cudaMemcpy(got.data(),out,no*sizeof(XFLOAT),cudaMemcpyDeviceToHost));size_t exact=0;double ma=0,mrerr=0;for(size_t i=0;i<no;i++){exact+=memcmp(&got[i],&gold[i],sizeof(XFLOAT))==0;double d=fabs((double)got[i]-gold[i]);ma=std::max(ma,d);mrerr=std::max(mrerr,d/std::max(1e-30,fabs((double)gold[i])));}std::string receipt=std::string(argv[1])+".receipt.json";std::ofstream f(receipt);f<<"{\"format_version\":1,\"entry_point\":\"d2c_tiled::prepare + launchAll\",\"impl\":"<<m.impl<<",\"cfg\":"<<m.cfg<<",\"outputs\":"<<no<<",\"bitwise_equal\":"<<exact<<",\"max_abs\":"<<ma<<",\"max_rel\":"<<mrerr<<",\"captured_gold\":\"same-call\"}\n";std::cout<<f.tellp()<<" receipt bytes; equal="<<exact<<"/"<<no<<" max_abs="<<ma<<" max_rel="<<mrerr<<"\n";return 0;
 }catch(const std::exception&e){std::cerr<<e.what()<<"\n";return 2;}}
