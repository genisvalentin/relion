// I86 slice 5: register/spill report of the production BP8 instantiations (compile with -Xptxas -v; never run)
#include "src/acc/acc_ptr.h"
#include "src/acc/acc_projector.h"
#include "src/acc/acc_projectorkernel_impl.h"
#include "src/acc/cuda/cuda_kernels/BP.cuh"
template __global__ void cuda_kernel_backproject3D_bp8<false, 1>(const XFLOAT *, const XFLOAT *, const XFLOAT *, const XFLOAT *, const XFLOAT *, const XFLOAT *, const XFLOAT *, unsigned, unsigned, XFLOAT, XFLOAT, const XFLOAT *, XFLOAT *, XFLOAT *, XFLOAT *, int, XFLOAT, unsigned, unsigned, unsigned, unsigned, unsigned, int, int, const float2 *, unsigned long long *);
template __global__ void cuda_kernel_backproject3D_bp8<false, 0>(const XFLOAT *, const XFLOAT *, const XFLOAT *, const XFLOAT *, const XFLOAT *, const XFLOAT *, const XFLOAT *, unsigned, unsigned, XFLOAT, XFLOAT, const XFLOAT *, XFLOAT *, XFLOAT *, XFLOAT *, int, XFLOAT, unsigned, unsigned, unsigned, unsigned, unsigned, int, int, const float2 *, unsigned long long *);
#define I86_S5_INST(C, B) template __global__ void cuda_kernel_backproject3D_bp8<false, 1, C, B>(const XFLOAT *, const XFLOAT *, const XFLOAT *, const XFLOAT *, const XFLOAT *, const XFLOAT *, const XFLOAT *, unsigned, unsigned, XFLOAT, XFLOAT, const XFLOAT *, XFLOAT *, XFLOAT *, XFLOAT *, int, XFLOAT, unsigned, unsigned, unsigned, unsigned, unsigned, int, int, const float2 *, unsigned long long *);
#ifdef I86_S5_VARIANTS
I86_S5_INST(1, 1)
I86_S5_INST(2, 5)
I86_S5_INST(1, 10)
#endif
