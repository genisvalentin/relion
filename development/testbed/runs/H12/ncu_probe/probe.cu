// tiny kernel to test whether Nsight Compute can read GPU performance counters in this container
#include <cstdio>
__global__ void k(float *a, int n) { int i = blockIdx.x * blockDim.x + threadIdx.x; if (i < n) a[i] = a[i] * 2.f + 1.f; }
int main() {
	float *d; int n = 1 << 20;
	cudaMalloc(&d, n * sizeof(float));
	k<<<(n + 255) / 256, 256>>>(d, n);
	cudaError_t e = cudaDeviceSynchronize();
	printf("kernel %s\n", cudaGetErrorString(e));
	return 0;
}
