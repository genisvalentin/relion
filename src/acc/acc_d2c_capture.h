#pragma once
#ifdef _CUDA_ENABLED
#include "src/acc/i21_capture_format.h"
#include <cuda_runtime.h>
#include <algorithm>
#include <cstring>
#include <stdexcept>
#include <atomic>
#include <cstdlib>
#include <fstream>
#include <sstream>
#include <vector>
#include <sys/stat.h>
#include <unistd.h>
#include <pthread.h>
namespace relion_d2c_capture {
inline const char* dir(){return std::getenv("RELION_D2C_CAPTURE_DIR");}
inline int maxCalls(){const char*s=std::getenv("RELION_D2C_CAPTURE_MAX");return s?std::max(0,atoi(s)):8;}
inline std::atomic<int>& counter(){static std::atomic<int> n{0};return n;}
inline std::atomic<uint64_t>& reserved(){static std::atomic<uint64_t> n{0};return n;}
inline uint64_t byteCap(){const char*s=std::getenv("RELION_D2C_CAPTURE_BYTE_CAP");return s?strtoull(s,nullptr,10):i21::default_cap;}
struct Counts { std::atomic<unsigned long> captured{0},unsupported{0},cc{0},multi_image{0},multi_class{0},cap{0}; ~Counts(){const char*d=dir();if(!d||!*d)return;std::ofstream f(std::string(d)+"/rank"+(std::getenv("OMPI_COMM_WORLD_RANK")?std::getenv("OMPI_COMM_WORLD_RANK"):"0")+"-summary.txt");f<<"captured="<<captured<<" unsupported="<<unsupported<<" cc="<<cc<<" multi_image="<<multi_image<<" multi_class="<<multi_class<<" cap="<<cap<<"\n";} };
inline Counts& counts(){static Counts c;return c;}
inline void add(std::vector<uint8_t>& b,const void* p,size_t n){size_t old=b.size();b.resize(old+n);if(n)memcpy(b.data()+old,p,n);}
inline void floats(std::vector<uint8_t>& b,const XFLOAT* p,size_t n,cudaStream_t s){size_t old=b.size();b.resize(old+n*sizeof(XFLOAT));if(n&&cudaMemcpyAsync(b.data()+old,p,n*sizeof(XFLOAT),cudaMemcpyDeviceToHost,s)!=cudaSuccess)throw std::runtime_error("I21 D2H failed");if(cudaStreamSynchronize(s)!=cudaSuccess)throw std::runtime_error("I21 copy sync failed");}
inline void model(std::vector<uint8_t>& b,cudaTextureObject_t t,int x,int y,int z,cudaStream_t s){cudaResourceDesc r{};if(cudaGetTextureObjectResourceDesc(&r,t)!=cudaSuccess||r.resType!=cudaResourceTypeArray)throw std::runtime_error("I21 unsupported projector texture");cudaArray_t a=r.res.array.array;size_t old=b.size(),n=(size_t)x*y*z*sizeof(XFLOAT);b.resize(old+n);cudaMemcpy3DParms cp{};cp.srcArray=a;cp.dstPtr=make_cudaPitchedPtr(b.data()+old,x*sizeof(XFLOAT),x,y);cp.extent=make_cudaExtent(x,y,z);cp.kind=cudaMemcpyDeviceToHost;if(cudaMemcpy3DAsync(&cp,s)!=cudaSuccess)throw std::runtime_error("I21 model copy failed");if(cudaStreamSynchronize(s)!=cudaSuccess)throw std::runtime_error("I21 model sync failed");}
struct Meta{uint32_t o,t,p;int impl,cfg;int mdlX,mdlY,mdlZ,imgX,imgY,imgZ,maxR,initY,initZ;float pad;int hasCplx;};
inline void modelCplx(std::vector<uint8_t>& b,cudaTextureObject_t t,int x,int y,int z,cudaStream_t s){if(!t)return;cudaResourceDesc r{};if(cudaGetTextureObjectResourceDesc(&r,t)!=cudaSuccess||r.resType!=cudaResourceTypeArray)throw std::runtime_error("I21 unsupported complex projector texture");size_t old=b.size();b.resize(old+(size_t)x*y*z*sizeof(float2));cudaMemcpy3DParms cp{};cp.srcArray=r.res.array.array;cp.dstPtr=make_cudaPitchedPtr(b.data()+old,x*sizeof(float2),x,y);cp.extent=make_cudaExtent(x,y,z);cp.kind=cudaMemcpyDeviceToHost;if(cudaMemcpy3DAsync(&cp,s)!=cudaSuccess||cudaStreamSynchronize(s)!=cudaSuccess)throw std::runtime_error("I21 complex model copy failed");}
inline int before(const AccProjectorKernel&p,const XFLOAT*tx,const XFLOAT*ty,const XFLOAT*tz,const XFLOAT*c,const XFLOAT*re,const XFLOAT*im,const XFLOAT*e,XFLOAT*out,unsigned long O,unsigned long T,unsigned long P,cudaStream_t s,int cfg){const char*root=dir();if(!root||!*root)return -1;int id=counter().fetch_add(1);if(id>=maxCalls()){++counts().cap;return -1;}uint64_t vox=(uint64_t)p.mdlX*(p.mdlXY/p.mdlX)*p.mdlZ;uint64_t need=sizeof(Meta)+((3*T+3*P+9*O+2*O*T+2*vox)*sizeof(XFLOAT));
#if !defined(PROJECTOR_NO_TEXTURES)
 need += p.mdlCplx ? 2*vox*sizeof(XFLOAT) : 0;
#endifuint64_t prev=reserved().fetch_add(need);if(need>byteCap()||prev>byteCap()-need){reserved().fetch_sub(need);++counts().cap;return -1;}mkdir(root,0775);std::vector<uint8_t>b;Meta m{(uint32_t)O,(uint32_t)T,(uint32_t)P,d2c_tiled::impl(),cfg,p.mdlX,p.mdlXY/p.mdlX,p.mdlZ,p.imgX,p.imgY,p.imgZ,p.maxR,p.mdlInitY,p.mdlInitZ,(float)p.padding_factor,0};
#if !defined(PROJECTOR_NO_TEXTURES)
 m.hasCplx=(p.mdlCplx!=0);
#endif
 add(b,&m,sizeof m);floats(b,tx,T,s);floats(b,ty,T,s);floats(b,tz,T,s);floats(b,c,P,s);floats(b,re,P,s);floats(b,im,P,s);floats(b,e,O*9,s);floats(b,out,O*T,s);model(b,p.mdlReal,p.mdlX,p.mdlXY/p.mdlX,p.mdlZ,s);model(b,p.mdlImag,p.mdlX,p.mdlXY/p.mdlX,p.mdlZ,s);
#if !defined(PROJECTOR_NO_TEXTURES)
 if(p.mdlCplx)modelCplx(b,p.mdlCplx,p.mdlX,p.mdlXY/p.mdlX,p.mdlZ,s);
#endif
 if(cudaStreamSynchronize(s)!=cudaSuccess)throw std::runtime_error("I21 capture sync failed");std::ostringstream stem;const char*r=std::getenv("OMPI_COMM_WORLD_RANK");stem<<root<<"/rank"<<(r?r:"0")<<"-call"<<id; i21::write(stem.str()+".bin",b);++counts().captured;std::ofstream j(stem.str()+".json");j<<"{\"version\":1,\"call\":"<<id<<",\"rank\":"<<(r?r:"0")<<",\"thread\":"<<pthread_self()<<",\"orientation_num\":"<<O<<",\"translation_num\":"<<T<<",\"image_size\":"<<P<<",\"impl\":"<<m.impl<<",\"cfg\":"<<cfg<<",\"mdl_dims\":["<<m.mdlX<<","<<m.mdlY<<","<<m.mdlZ<<"],\"img_dims\":["<<m.imgX<<","<<m.imgY<<","<<m.imgZ<<"],\"padding_factor\":"<<m.pad<<",\"maxR\":"<<m.maxR<<",\"complex_texture\":"<<(m.hasCplx?"true":"false")<<",\"source_sha\":\""<<(std::getenv("RELION_D2C_CAPTURE_SOURCE_SHA")?std::getenv("RELION_D2C_CAPTURE_SOURCE_SHA"):"unspecified")<<"\",\"iteration\":\""<<(std::getenv("RELION_D2C_CAPTURE_ITERATION")?std::getenv("RELION_D2C_CAPTURE_ITERATION"):"unspecified")<<"\",\"part_id\":\""<<(std::getenv("RELION_D2C_CAPTURE_PART_ID")?std::getenv("RELION_D2C_CAPTURE_PART_ID"):"unspecified")<<"\",\"class_id\":\""<<(std::getenv("RELION_D2C_CAPTURE_CLASS")?std::getenv("RELION_D2C_CAPTURE_CLASS"):"unspecified")<<"\",\"payload\":\"header+inputs+seed+projector+golden-appended\"}\n";return id;}
inline void exclude(i21::Reason r){switch(r){case i21::Reason::Unsupported:++counts().unsupported;break;case i21::Reason::CC:++counts().cc;break;case i21::Reason::MultiImage:++counts().multi_image;break;case i21::Reason::MultiClass:++counts().multi_class;break;case i21::Reason::Cap:++counts().cap;break;}}
inline void after(int id,const AccProjectorKernel&p,XFLOAT*out,size_t n,cudaStream_t s){if(id<0)return;if(cudaStreamSynchronize(s)!=cudaSuccess)throw std::runtime_error("I21 golden sync failed");std::vector<uint8_t>b;floats(b,out,n,s);if(cudaStreamSynchronize(s)!=cudaSuccess)throw std::runtime_error("I21 golden copy failed");const char*r=std::getenv("OMPI_COMM_WORLD_RANK");std::ostringstream stem;stem<<(dir()?dir():"")<<"/rank"<<(r?r:"0")<<"-call"<<id;std::vector<uint8_t> all=i21::read(stem.str()+".bin");all.insert(all.end(),b.begin(),b.end());i21::write(stem.str()+".bin",all);(void)p;}
}
#endif
