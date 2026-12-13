// Reference-sampling micro-benchmark (sm_89): central-slice projection of a 3D Fourier volume via hardware trilinear
// texture filtering, as in AccProjectorKernel::project3Dmodel: (a) two FP32 textures (real, imag) = production fine/wavg
// path, (b) one float2 texture (K1 coarse path), (c) one half2 texture (FP16 storage, FP32 filtering in the TMU).
// Pattern: per block one orientation (random rotation), threads walk image pixels of an imgX x imgY half-plane image.
#include <cstdio>
#include <cmath>
#include <vector>
#include <cuda_runtime.h>
#include <cuda_fp16.h>
template<int MODE> __global__ void proj(cudaTextureObject_t tr, cudaTextureObject_t ti, const float* eul, int imgX, int imgY,
                                        float maxR2, float* out){
  const float* e=eul+9*blockIdx.x; float acc=0.f;
  for(int p=threadIdx.x;p<imgX*imgY;p+=blockDim.x){
    int x=p%imgX, y=p/imgX; if(y>=imgX) y-=imgY;
    float xp=e[0]*x+e[1]*y, yp=e[3]*x+e[4]*y, zp=e[6]*x+e[7]*y;
    if(xp*xp+yp*yp+zp*zp>maxR2) continue;
    float s=1.f; if(xp<0){xp=-xp;yp=-yp;zp=-zp;s=-1.f;}
    float re,im;
    if(MODE==0){ re=tex3D<float>(tr,xp+.5f,yp+.5f+imgX,zp+.5f+imgX); im=tex3D<float>(ti,xp+.5f,yp+.5f+imgX,zp+.5f+imgX); }
    else if(MODE==1){ float2 v=tex3D<float2>(tr,xp+.5f,yp+.5f+imgX,zp+.5f+imgX); re=v.x; im=v.y; }
    else { float2 v=tex3D<float2>(tr,xp+.5f,yp+.5f+imgX,zp+.5f+imgX); re=v.x; im=v.y; }  // half2 texels read as float2
    acc+=re*0.5f+s*im*0.25f;
  }
  out[blockIdx.x*blockDim.x+threadIdx.x]=acc;
}
cudaTextureObject_t mk(cudaArray_t arr){cudaResourceDesc r={};r.resType=cudaResourceTypeArray;r.res.array.array=arr;
  cudaTextureDesc t={};t.addressMode[0]=t.addressMode[1]=t.addressMode[2]=cudaAddressModeClamp;t.filterMode=cudaFilterModeLinear;
  t.readMode=cudaReadModeElementType;t.normalizedCoords=0;cudaTextureObject_t o;cudaCreateTextureObject(&o,&r,&t,nullptr);return o;}
int main(int argc,char**argv){
  int R=argc>1?atoi(argv[1]):96;            // max radius (image size 2R), model is (R+1) x (2R+1) x (2R+1)
  int X=R+1,Y=2*R+1,Z=2*R+1; size_t n=(size_t)X*Y*Z; int imgX=R+1,imgY=2*R; int NO=8192;
  std::vector<float> h(n),h2(2*n); std::vector<__half2> hh(n);
  for(size_t i=0;i<n;i++){float a=sinf(i*0.001f),b=cosf(i*0.0007f);h[i]=a;h2[2*i]=a;h2[2*i+1]=b;hh[i]=__floats2half2_rn(a,b);}
  cudaExtent ext=make_cudaExtent(X,Y,Z); cudaArray_t aR,aI,aC,aH;
  cudaChannelFormatDesc d1=cudaCreateChannelDesc<float>(), d2=cudaCreateChannelDesc<float2>(), dh=cudaCreateChannelDescHalf2();
  cudaMalloc3DArray(&aR,&d1,ext);cudaMalloc3DArray(&aI,&d1,ext);cudaMalloc3DArray(&aC,&d2,ext);cudaMalloc3DArray(&aH,&dh,ext);
  auto up=[&](cudaArray_t a,void* src,size_t es){cudaMemcpy3DParms p={};p.srcPtr=make_cudaPitchedPtr(src,X*es,X,Y);p.dstArray=a;p.extent=ext;p.kind=cudaMemcpyHostToDevice;cudaMemcpy3D(&p);};
  up(aR,h.data(),4);up(aI,h.data(),4);up(aC,h2.data(),8);up(aH,hh.data(),4);
  cudaTextureObject_t tR=mk(aR),tI=mk(aI),tC=mk(aC),tH=mk(aH);
  std::vector<float> e(9*NO); srand(1);
  for(int o=0;o<NO;o++){float a=rand()*6.2831f/RAND_MAX,b=acosf(2.f*rand()/RAND_MAX-1),c=rand()*6.2831f/RAND_MAX;
    float ca=cosf(a),sa=sinf(a),cb=cosf(b),sb=sinf(b),cg=cosf(c),sg=sinf(c);
    float M[9]={cg*cb*ca-sg*sa,cg*cb*sa+sg*ca,-cg*sb,-sg*cb*ca-cg*sa,-sg*cb*sa+cg*ca,sg*sb,sb*ca,sb*sa,cb};
    for(int k=0;k<9;k++)e[9*o+k]=M[k];}
  float *de,*dout; cudaMalloc(&de,4*e.size()); cudaMemcpy(de,e.data(),4*e.size(),cudaMemcpyHostToDevice); cudaMalloc(&dout,4*NO*256);
  cudaEvent_t A,B; cudaEventCreate(&A);cudaEventCreate(&B); const char* nm[3]={"2x FP32 tex (production)","1x float2 tex","1x half2 tex (FP16 storage)"};
  for(int m=0;m<3;m++) for(int rep=0;rep<3;rep++){
    cudaEventRecord(A);
    if(m==0) proj<0><<<NO,256>>>(tR,tI,de,imgX,imgY,(float)R*R,dout);
    if(m==1) proj<1><<<NO,256>>>(tC,0,de,imgX,imgY,(float)R*R,dout);
    if(m==2) proj<2><<<NO,256>>>(tH,0,de,imgX,imgY,(float)R*R,dout);
    cudaEventRecord(B);cudaEventSynchronize(B);float ms;cudaEventElapsedTime(&ms,A,B);
    double px=(double)NO*imgX*imgY*3.14159/4*2/ (imgY>0?2:1); // approx in-radius pixels
    if(rep==2) printf("R=%d %-30s %8.3f ms  %.2f Gproj/s\n",R,nm[m],ms,px/ms/1e6);
  }
  printf("err %s\n",cudaGetErrorString(cudaGetLastError()));
}
