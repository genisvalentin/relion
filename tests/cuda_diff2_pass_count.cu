// Standalone: nvcc -O2 -arch=sm_89 -D_CUDA_ENABLED -I. tests/cuda_diff2_pass_count.cu -o cuda_diff2_pass_count
#include <climits>
#include <cstdio>
#include <cstdlib>
#include "src/acc/cuda/cuda_kernels/diff2.cuh"

struct Case { unsigned size, stride, expected; };

__global__ void countPasses(const Case *cases, unsigned *result, unsigned count)
{
	unsigned i = threadIdx.x;
	if (i < count)
#ifdef TEST_LEGACY_DIFF2_PASS_COUNT
		result[i] = ceilfracf(cases[i].size, cases[i].stride);
#else
		result[i] = diff2PassCount(cases[i].size, cases[i].stride);
#endif
}

static void checkCuda(cudaError_t result)
{
	if (result != cudaSuccess)
	{
		std::fprintf(stderr, "CUDA: %s\n", cudaGetErrorString(result));
		std::exit(2);
	}
}

int main()
{
	const Case cases[] = {
		{0, 128, 0}, {1, 128, 1}, {127, 128, 1}, {128, 128, 1},
		{129, 128, 2}, {256, 128, 2}, {256, 256, 1}, {512, 256, 2},
		{63, 32, 2}, {64, 32, 2}, {65, 32, 3},
		{INT_MAX - 127u, 128, 16777215}, {INT_MAX, 128, 16777216},
		{INT_MAX, 1, INT_MAX}, {UINT_MAX, 256, 16777216}, {UINT_MAX, 1, UINT_MAX}
	};
	constexpr unsigned count = sizeof(cases) / sizeof(cases[0]);
	unsigned result[count];
	Case *deviceCases;
	unsigned *deviceResult;
	checkCuda(cudaMalloc(&deviceCases, sizeof(cases)));
	checkCuda(cudaMalloc(&deviceResult, sizeof(result)));
	checkCuda(cudaMemcpy(deviceCases, cases, sizeof(cases), cudaMemcpyHostToDevice));
	countPasses<<<1, count>>>(deviceCases, deviceResult, count);
	checkCuda(cudaGetLastError());
	checkCuda(cudaMemcpy(result, deviceResult, sizeof(result), cudaMemcpyDeviceToHost));
	checkCuda(cudaFree(deviceResult));
	checkCuda(cudaFree(deviceCases));
	unsigned failures = 0;
	for (unsigned i = 0; i < count; ++i)
	{
		const Case &c = cases[i];
		if (result[i] == c.expected) continue;
		std::fprintf(stderr, "size=%u stride=%u: got %u, expected %u\n",
			c.size, c.stride, result[i], c.expected);
		++failures;
	}
	std::printf("CUDA diff2 pass count: %u/%u passed\n", count - failures, count);
	return failures != 0;
}
