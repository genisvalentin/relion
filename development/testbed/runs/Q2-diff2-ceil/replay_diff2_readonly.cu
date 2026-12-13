#include <cuda_runtime.h>
#include <cstdio>
#include <cstdlib>
#include <fstream>
#include <vector>
#include <cstring>
#include <regex>
#include <string>
#ifndef _CUDA_ENABLED
#define _CUDA_ENABLED
#endif
#include "src/acc/cuda/cuda_settings.h"
#include "src/acc/cuda/cuda_kernels/diff2.cuh"
#define CK(call) do { cudaError_t e=(call); if(e!=cudaSuccess){fprintf(stderr,"%s:%d: %s\n",__FILE__,__LINE__,cudaGetErrorString(e)); return 2;} } while(0)
static bool load(const char *p, std::vector<float>&v){std::ifstream f(p,std::ios::binary|std::ios::ate);if(!f)return false;auto n=f.tellg();if(n<0||n%4)return false;v.resize((size_t)n/4);f.seekg(0);f.read((char*)v.data(),n);return(bool)f;}
static cudaTextureObject_t texture(const std::vector<float>&v,int x,int y,int z){cudaArray_t a;cudaChannelFormatDesc cd=cudaCreateChannelDesc<float>();cudaExtent ext=make_cudaExtent(x,y,z);cudaMalloc3DArray(&a,&cd,ext);cudaMemcpy3DParms cp={};cp.srcPtr=make_cudaPitchedPtr((void*)v.data(),x*sizeof(float),x,y);cp.dstArray=a;cp.extent=ext;cp.kind=cudaMemcpyHostToDevice;cudaMemcpy3D(&cp);cudaResourceDesc rd={};rd.resType=cudaResourceTypeArray;rd.res.array.array=a;cudaTextureDesc td={};td.addressMode[0]=td.addressMode[1]=td.addressMode[2]=cudaAddressModeClamp;td.filterMode=cudaFilterModeLinear;td.readMode=cudaReadModeElementType;td.normalizedCoords=0;cudaTextureObject_t t=0;cudaCreateTextureObject(&t,&rd,&td,nullptr);return t;}
static long value(const std::string &s,const char *key){std::regex r(std::string("\\\"")+key+"\\\":([-+]?[0-9]+)");std::smatch m;if(!std::regex_search(s,m,r))return -1;return std::stol(m[1]);}
int main(int argc,char**argv){if(argc!=3){fprintf(stderr,"usage: replay_diff2 capture_dir output_file\n");return 2;}std::string d=argv[1];
 std::ifstream mf(d+"/manifest.json");std::string manifest((std::istreambuf_iterator<char>(mf)),{});
 int O=value(manifest,"orientation_num"),T=value(manifest,"translation_num"),N=value(manifest,"image_size"),mx=value(manifest,"model_x"),my=value(manifest,"model_y"),mz=value(manifest,"model_z"),ix=value(manifest,"img_x"),iy=value(manifest,"img_y"),iz=value(manifest,"img_z"),initY=value(manifest,"mdl_init_y"),initZ=value(manifest,"mdl_init_z"),maxR=value(manifest,"max_r"),block=value(manifest,"block_size"),epb=value(manifest,"eulers_per_block"),pref=value(manifest,"prefetch");
 float pad=1.f;std::regex pr("\\\"padding_factor\\\":([0-9.eE+-]+)");std::smatch pm;if(std::regex_search(manifest,pm,pr))pad=std::stof(pm[1]);
 if(O<=0||T<=0||N<=0||mx<=0||my<=0||mz<=0||block!=128||epb!=16||pref!=4){fprintf(stderr,"unsupported/malformed capture manifest: %s\n",manifest.c_str());return 2;}
 std::vector<float> tx,ty,tz,corr,re,im,eul,mr,mi,gold;
 const char* names[]={"trans_x","trans_y","trans_z","corr_img","Fimg_real","Fimg_imag","eulers","model_real","model_imag","diff2_golden"};
 std::vector<float>*vs[]={&tx,&ty,&tz,&corr,&re,&im,&eul,&mr,&mi,&gold};for(int i=0;i<10;i++){std::string p=d+"/"+names[i]+".f32";if(!load(p.c_str(),*vs[i])){fprintf(stderr,"failed to read %s\n",p.c_str());return 2;}}
 if(tx.size()!=T||corr.size()!=N||re.size()!=N||im.size()!=N||eul.size()!=(size_t)O*9||gold.size()!=(size_t)O*T||mr.size()!=(size_t)mx*my*mz||mi.size()!=mr.size()){fprintf(stderr,"capture dimensions do not match manifest\n");return 2;}
 float *dt[8]={};size_t sz[]={tx.size(),ty.size(),tz.size(),corr.size(),re.size(),im.size(),eul.size(),gold.size()};float*hs[]={tx.data(),ty.data(),tz.data(),corr.data(),re.data(),im.data(),eul.data(),gold.data()};
 for(int i=0;i<8;i++){CK(cudaMalloc(&dt[i],sz[i]*sizeof(float)));CK(cudaMemcpy(dt[i],hs[i],sz[i]*sizeof(float),cudaMemcpyHostToDevice));}
 cudaTextureObject_t tr=texture(mr,mx,my,mz),ti=texture(mi,mx,my,mz);
 AccProjectorKernel proj(mx,my,mz,ix,iy,iz,initY,initZ,pad,maxR,tr,ti);
 float *out;CK(cudaMalloc(&out,(size_t)O*T*sizeof(float)));CK(cudaMemset(out,0,(size_t)O*T*sizeof(float)));
 int even=O-(O%block),rest=O-even;dim3 blk(block);
 if(even){dim3 grid(even/epb);cuda_kernel_diff2_coarse<true,false,128,16,4><<<grid,blk>>>(dt[6],dt[0],dt[1],dt[2],dt[4],dt[5],proj,dt[3],out,T,N);CK(cudaGetLastError());}
 if(rest){dim3 grid(rest);cuda_kernel_diff2_coarse<true,false,128,1,4><<<grid,blk>>>(dt[6]+(size_t)even*9,dt[0],dt[1],dt[2],dt[4],dt[5],proj,dt[3],out+(size_t)even*T,T,N);CK(cudaGetLastError());}
 CK(cudaDeviceSynchronize());
 std::vector<float>got((size_t)O*T);CK(cudaMemcpy(got.data(),out,got.size()*sizeof(float),cudaMemcpyDeviceToHost));double maxabs=0,maxrel=0;size_t nbad=0;for(size_t i=0;i<got.size();i++){double a=std::abs((double)got[i]-gold[i]);double r=a/std::max(1e-20,std::abs((double)gold[i]));maxabs=std::max(maxabs,a);maxrel=std::max(maxrel,r);if(!std::isfinite(got[i]) || !std::isfinite(gold[i]) || r>1e-4)nbad++;}
 printf("replayed %zu diff2 outputs; max_abs=%.9g max_rel=%.9g above_1e-4=%zu\n",got.size(),maxabs,maxrel,nbad);
 std::ofstream f(argv[2],std::ios::binary);f.write((char*)got.data(),got.size()*sizeof(float));return nbad?1:0;
}
