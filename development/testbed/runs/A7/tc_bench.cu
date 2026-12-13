// A0 screen: tensor-core compute modes for the A2 hot GEMM shape vs FP32 (time + error vs FP32 default).
#include <cublas_v2.h>
#include <cuda_runtime.h>
#include <cstdio>
#include <cstdlib>
#include <vector>
#include <algorithm>
#include <functional>
#include <cmath>
#define CK(x) do { auto e = (x); if ((int)e != 0) { printf("ERR %s:%d %d\n", __FILE__, __LINE__, (int)e); exit(1);} } while (0)
static float timeit(cudaStream_t s, const std::function<void()> &f)
{
	cudaEvent_t a, b; cudaEventCreate(&a); cudaEventCreate(&b);
	for (int i = 0; i < 3; i++) f();
	std::vector<float> t;
	for (int i = 0; i < 20; i++) { cudaEventRecord(a, s); f(); cudaEventRecord(b, s); cudaEventSynchronize(b); float ms; cudaEventElapsedTime(&ms, a, b); t.push_back(ms); }
	std::sort(t.begin(), t.end()); return t[10];
}
int main(int argc, char **argv)
{
	int O = atoi(argv[1]), N = atoi(argv[2]), K = atoi(argv[3]);
	printf("shape O=%d N=%d K=%d\n", O, N, K);
	float *A, *B, *C0, *C1;
	CK(cudaMalloc(&A, sizeof(float) * K * N)); CK(cudaMalloc(&B, sizeof(float) * (size_t)K * O));
	CK(cudaMalloc(&C0, sizeof(float) * (size_t)N * O)); CK(cudaMalloc(&C1, sizeof(float) * (size_t)N * O));
	// realistic magnitudes: projections/images ~N(0,1) per Fourier pixel; the score cross term sums K products
	std::vector<float> h((size_t)K * O); srand(2);
	for (auto &v : h) { float u1 = (rand() + 1.f) / (RAND_MAX + 2.f), u2 = rand() / (float)RAND_MAX; v = sqrtf(-2 * logf(u1)) * cosf(6.2831853f * u2); }
	CK(cudaMemcpy(B, h.data(), sizeof(float) * (size_t)K * O, cudaMemcpyHostToDevice));
	CK(cudaMemcpy(A, h.data() + 7, sizeof(float) * (size_t)K * N, cudaMemcpyHostToDevice));
	cudaStream_t s; cudaStreamCreate(&s);
	cublasHandle_t hb; CK(cublasCreate(&hb)); CK(cublasSetStream(hb, s));
	const float one = 1.f, zero = 0.f;
	struct M { const char *n; cublasComputeType_t c; } modes[] = {{"FP32", CUBLAS_COMPUTE_32F}, {"TF32", CUBLAS_COMPUTE_32F_FAST_TF32},
		{"FP16in", CUBLAS_COMPUTE_32F_FAST_16F}, {"BF16in", CUBLAS_COMPUTE_32F_FAST_16BF}};
	std::vector<float> r0((size_t)N * O), r1((size_t)N * O);
	float t0 = 0;
	for (auto &m : modes)
	{
		float *C = (m.c == CUBLAS_COMPUTE_32F) ? C0 : C1;
		float t = timeit(s, [&] { CK(cublasGemmEx(hb, CUBLAS_OP_T, CUBLAS_OP_N, N, O, K, &one, A, CUDA_R_32F, K, B, CUDA_R_32F, K, &zero, C, CUDA_R_32F, N, m.c, CUBLAS_GEMM_DEFAULT)); });
		if (m.c == CUBLAS_COMPUTE_32F) { t0 = t; cudaMemcpy(r0.data(), C0, sizeof(float) * r0.size(), cudaMemcpyDeviceToHost); printf("%-7s %.3f ms\n", m.n, t); continue; }
		cudaMemcpy(r1.data(), C1, sizeof(float) * r1.size(), cudaMemcpyDeviceToHost);
		double maxabs = 0, rms = 0;
		for (size_t i = 0; i < r0.size(); i++) { double d = fabs(r1[i] - r0[i]); maxabs = std::max(maxabs, d); rms += d * d; }
		rms = sqrt(rms / r0.size());
		printf("%-7s %.3f ms (%.2fx vs FP32)  abs err of cross term: max %.3g rms %.3g (sqrt(K)=%.1f is the term's std)\n", m.n, t, t0 / t, maxabs, rms, sqrt((double)K));
	}
	return 0;
}
