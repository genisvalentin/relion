// I63 probe: does cuFFT build the I49 reconstruct plan (3D Z2D, auto-allocation off) for a given N?
// Mirrors src/acc/cuda/i49_recon.cu:311-315 (cufftCreate, SetAutoAllocation(0), MakePlan3d(N,N,N,Z2D)).
#include <cstdio>
#include <cstdlib>
#include <cuda_runtime.h>
#include <cufft.h>
int main(int argc, char **argv)
{
	for (int a = 1; a < argc; a++)
	{
		int N = atoi(argv[a]);
		size_t f0 = 0, t = 0;
		cudaMemGetInfo(&f0, &t);
		cufftHandle p;
		size_t ws = 0;
		cufftResult r1 = cufftCreate(&p);
		cufftResult r2 = cufftSetAutoAllocation(p, 0);
		cufftResult r3 = cufftMakePlan3d(p, N, N, N, CUFFT_Z2D, &ws);
		size_t est = 0;
		cufftResult r4 = cufftEstimate3d(N, N, N, CUFFT_Z2D, &est);
		printf("N=%d create=%d autoalloc=%d makeplan=%d ws_MB=%.1f estimate=%d est_MB=%.1f free_MB=%.0f\n", N, (int) r1, (int) r2,
		       (int) r3, ws / 1048576.0, (int) r4, est / 1048576.0, f0 / 1048576.0);
		cufftDestroy(p);
		// same size with auto allocation on, for contrast
		cufftHandle q;
		size_t ws2 = 0;
		cufftCreate(&q);
		cufftResult r5 = cufftMakePlan3d(q, N, N, N, CUFFT_Z2D, &ws2);
		printf("N=%d autoalloc_on makeplan=%d ws_MB=%.1f\n", N, (int) r5, ws2 / 1048576.0);
		cufftDestroy(q);
	}
	return 0;
}
