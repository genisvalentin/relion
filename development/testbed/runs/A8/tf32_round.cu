// A8: how does cuBLAS CUBLAS_COMPUTE_32F_FAST_TF32 convert FP32 operands (round-to-nearest or truncation), and what is
// the signed error of a production-shaped cross-term GEMM (C = A^T B, m = B*T = 168, n = O = 4608, k = 2*Pk = 2048)?
// Build: nvcc -O2 -arch=sm_89 -o tf32_round tf32_round.cu -lcublas
#include <cublas_v2.h>
#include <cuda_runtime.h>
#include <cmath>
#include <cstdio>
#include <random>
#include <vector>

static void gemm(cublasHandle_t h, int m, int n, int k, const float *A, const float *B, float *C, bool tf32)
{
	const float one = 1.f, zero = 0.f;
	cublasStatus_t s = cublasGemmEx(h, CUBLAS_OP_T, CUBLAS_OP_N, m, n, k, &one, A, CUDA_R_32F, k, B, CUDA_R_32F, k, &zero, C,
	                                CUDA_R_32F, m, tf32 ? CUBLAS_COMPUTE_32F_FAST_TF32 : CUBLAS_COMPUTE_32F, CUBLAS_GEMM_DEFAULT);
	if (s != CUBLAS_STATUS_SUCCESS) { std::printf("cublas error %d\n", (int)s); std::exit(1); }
}

int main()
{
	const int m = 168, n = 4608, k = 2048;
	cublasHandle_t h; cublasCreate(&h); cublasSetMathMode(h, CUBLAS_DEFAULT_MATH);
	float *dA, *dB, *dC; cudaMalloc(&dA, sizeof(float) * k * m); cudaMalloc(&dB, sizeof(float) * k * n); cudaMalloc(&dC, sizeof(float) * m * n);
	std::vector<float> A(k * m), B(k * n), C(m * n);
	// 1. conversion mode: a = 1 + 2^-11 + 2^-13 (above half an ulp of a 10-bit mantissa), b = 1
	const float a = 1.f + std::ldexp(1.f, -11) + std::ldexp(1.f, -13);
	for (auto &x : A) x = a;
	for (auto &x : B) x = 1.f;
	cudaMemcpy(dA, A.data(), sizeof(float) * A.size(), cudaMemcpyHostToDevice);
	cudaMemcpy(dB, B.data(), sizeof(float) * B.size(), cudaMemcpyHostToDevice);
	gemm(h, m, n, k, dA, dB, dC, true);
	cudaMemcpy(C.data(), dC, sizeof(float) * C.size(), cudaMemcpyDeviceToHost);
	std::printf("conversion probe: C/k = %.10f  (RN -> %.10f, truncation -> 1.0, FP32 -> %.10f)\n", C[0] / k,
	            1.0 + std::ldexp(1.0, -10), (double)a);
	// 2. signed error statistics, positive operands (worst case for a truncation bias) and zero-mean operands
	std::mt19937 rng(7);
	for (int mode = 0; mode < 2; mode++)
	{
		std::uniform_real_distribution<float> U(mode == 0 ? 0.5f : -1.f, 1.f);
		for (auto &x : A) x = U(rng);
		for (auto &x : B) x = U(rng);
		cudaMemcpy(dA, A.data(), sizeof(float) * A.size(), cudaMemcpyHostToDevice);
		cudaMemcpy(dB, B.data(), sizeof(float) * B.size(), cudaMemcpyHostToDevice);
		for (int tf = 0; tf < 2; tf++)
		{
			gemm(h, m, n, k, dA, dB, dC, tf == 1);
			cudaMemcpy(C.data(), dC, sizeof(float) * C.size(), cudaMemcpyDeviceToHost);
			double sum_rel = 0, sum_rel2 = 0, max_rel = 0; long cnt = 0;
			for (int j = 0; j < n; j += 37)
				for (int i = 0; i < m; i++)
				{
					double ref = 0, absum = 0;
					for (int p = 0; p < k; p++) { const double t = (double)A[(size_t)i * k + p] * B[(size_t)j * k + p]; ref += t; absum += std::fabs(t); }
					const double rel = (C[(size_t)j * m + i] - ref) / absum;   // error relative to sum |a b| (the bound's scale)
					sum_rel += rel; sum_rel2 += rel * rel; max_rel = std::fmax(max_rel, std::fabs(rel)); cnt++;
				}
			std::printf("%s operands, %s: error / sum|ab|: mean %+.3e  rms %.3e  max %.3e  (n=%ld; worst-case TF32 bound 3.9e-3)\n",
			            mode == 0 ? "positive" : "zero-mean", tf ? "TF32" : "FP32 ", sum_rel / cnt, std::sqrt(sum_rel2 / cnt), max_rel, cnt);
		}
	}
	return 0;
}
