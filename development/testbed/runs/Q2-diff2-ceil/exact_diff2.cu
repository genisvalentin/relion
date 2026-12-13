#include <cmath>
#include <cstdio>
#include <cstdlib>
#include <fstream>
#include <string>
#include <vector>
#include "src/acc/cuda/cuda_kernels/diff2.cuh"

static void ck(cudaError_t e) { if (e != cudaSuccess) { std::fprintf(stderr,"%s\n",cudaGetErrorString(e)); std::exit(2); } }

template<class T> T *upload(const std::vector<T> &h) {
    T *d; ck(cudaMalloc(&d,h.size()*sizeof(T)));
    ck(cudaMemcpy(d,h.data(),h.size()*sizeof(T),cudaMemcpyHostToDevice)); return d;
}

static cudaTextureObject_t texture(float phase) {
    constexpr int X=20, Y=37, Z=37;
    std::vector<float> v(X*Y*Z);
    for (size_t i=0;i<v.size();++i) v[i]=0.4f+0.3f*std::sin(i*0.05f+phase);
    cudaArray_t a; cudaChannelFormatDesc fmt=cudaCreateChannelDesc<float>();
    cudaExtent extent=make_cudaExtent(X,Y,Z);
    ck(cudaMalloc3DArray(&a,&fmt,extent));
    cudaMemcpy3DParms cp={}; cp.srcPtr=make_cudaPitchedPtr(v.data(),X*sizeof(float),X,Y);
    cp.dstArray=a; cp.extent=extent; cp.kind=cudaMemcpyHostToDevice; ck(cudaMemcpy3D(&cp));
    cudaResourceDesc rd={}; rd.resType=cudaResourceTypeArray; rd.res.array.array=a;
    cudaTextureDesc td={}; td.addressMode[0]=td.addressMode[1]=td.addressMode[2]=cudaAddressModeClamp;
    td.filterMode=cudaFilterModeLinear; td.readMode=cudaReadModeElementType;
    cudaTextureObject_t t; ck(cudaCreateTextureObject(&t,&rd,&td,nullptr)); return t;
}

int main(int argc,char **argv) {
    if(argc != 2) return 2;
    constexpr int O=1024, T=8, FT=5, FJobs=128, MaxP=544;
    constexpr int B=128, BF=256, W=9;
    std::vector<float> h_e(O*W),h_r(MaxP),h_i(MaxP),h_c(MaxP),h_tx(T),h_ty(T),h_tz(T);
    std::vector<unsigned long> h_rot(FJobs*FT),h_trans(FJobs*FT),h_j(FJobs),h_n(FJobs,FT);
    for(int i=0;i<O;++i) {
        float a=i*0.073f, s=std::sin(a), c=std::cos(a);
        h_e[i*W]=c; h_e[i*W+1]=-s; h_e[i*W+3]=s; h_e[i*W+4]=c; h_e[i*W+8]=1;
    }
    for(int i=0;i<MaxP;++i) { h_r[i]=std::sin(i*0.21f); h_i[i]=std::cos(i*0.43f); h_c[i]=0.4f+(i%17)*0.07f; }
    for(int i=0;i<T;++i) { h_tx[i]=i*0.05f; h_ty[i]=i*-0.09f; }
    for(int i=0;i<FJobs;++i) { h_j[i]=i*FT; for (int j=0;j<FT;++j) { h_rot[i*FT+j]=i; h_trans[i*FT+j]=j; } }
    auto e=upload(h_e), tx=upload(h_tx), ty=upload(h_ty), tz=upload(h_tz), r=upload(h_r), im=upload(h_i), c=upload(h_c);
    auto rot=upload(h_rot), tr=upload(h_trans), job=upload(h_j), n=upload(h_n);
    AccProjectorKernel proj(20,37,37,17,32,1,-18,-18,1,16,texture(0.0f),texture(2.0f));
    float *out; ck(cudaMalloc(&out,O*T*sizeof(float)));
    cudaEvent_t start,end; ck(cudaEventCreate(&start)); ck(cudaEventCreate(&end));
    for(int P:{0,512,513,544}) for (int k=0;k<5;++k) {
        if (P==0 && (k==3 || k==4)) continue; // CC normalizes by zero at P=0.
        const char *name[]={"coarse16","coarse1","fine","CC_coarse","CC_fine"};
        const int N=k==0 ? O*T : (k==1 || k==3 ? FJobs*T : FJobs*FT);
        auto launch=[&] {
            switch(k) {
            case 0: cuda_kernel_diff2_coarse<true,false,B,16,4><<<O/16,B>>>(e,tx,ty,tz,r,im,proj,c,out,T,P); break;
            case 1: cuda_kernel_diff2_coarse<true,false,B,1,4><<<FJobs,B>>>(e,tx,ty,tz,r,im,proj,c,out,T,P); break;
            case 2: cuda_kernel_diff2_fine<true,false,BF,7><<<FJobs,BF>>>(e,r,im,tx,ty,tz,proj,c,out,P,0.5f,O,T,FJobs,rot,tr,job,n); break;
            case 3: cuda_kernel_diff2_CC_coarse<true,false,B><<<dim3(FJobs,T),B>>>(e,r,im,tx,ty,tz,proj,c,out,T,P,1.f); break;
            case 4: cuda_kernel_diff2_CC_fine<true,false,BF,7><<<FJobs,BF>>>(e,r,im,tx,ty,tz,proj,c,out,P,0.5f,1.f,O,T,FJobs,rot,tr,job,n); break;
            }
        };
        ck(cudaMemset(out,0,N*sizeof(float))); launch(); ck(cudaGetLastError());
        std::vector<float> h(N); ck(cudaMemcpy(h.data(),out,N*sizeof(float),cudaMemcpyDeviceToHost));
        for(float x:h) if(!std::isfinite(x) || (P==0 && x!=(k==2 ? 0.5f : 0.0f))) return 3;
        std::ofstream f(std::string(argv[1])+"/"+std::to_string(P)+"_"+name[k]+".f32",std::ios::binary);
        if(!f.write((char*)h.data(),h.size()*sizeof(float))) return 2;
        std::printf("%d %s %d",P,name[k],N);
        for(int rep=0;rep<8;++rep) {
            ck(cudaMemset(out,0,N*sizeof(float))); ck(cudaEventRecord(start));
            constexpr int repeats=30;
            for(int i=0;i<repeats;++i) launch();
            ck(cudaGetLastError()); ck(cudaEventRecord(end)); ck(cudaEventSynchronize(end));
            float ms; ck(cudaEventElapsedTime(&ms,start,end)); std::printf(" %.4f",1000*ms/repeats);
        }
        std::printf("\n");
    }
    ck(cudaDeviceReset());
}
