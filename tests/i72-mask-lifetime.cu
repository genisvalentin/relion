// Each worker visits several sizes and exits with live TLS cache entries.
#include "src/acc/cuda/i72_obody.cuh"
#include <thread>
int main(){
    if(cudaSetDevice(0)!=cudaSuccess || cudaFree(nullptr)!=cudaSuccess) return 2;
    for(int i=0;i<8;i++) {
        std::thread t([]{
            if(cudaSetDevice(0)!=cudaSuccess) std::abort();
            std::shared_ptr<void> owner;
            for(int n : {288,300,320,352,384,288}){
                auto *m=i72g::maskTab(owner,0,n,n/3.,5.);
                if(!m || m->n<=0 || m->sum_rc<=0 || !m->idx || !m->rc || !m->part) std::abort();
            }
        }); t.join();
    }
    return cudaDeviceReset()!=cudaSuccess;
}
