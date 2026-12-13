// A7 screen: is there a faster cuBLAS/cuBLASLt algorithm than CUBLAS_GEMM_DEFAULT for the A2 hot shapes?
// A2 call: X(N x O, col-major) = rhs^T(N x K) * proj(K x O); rhs K x N, proj K x O (both col-major, ld = K), FP32.
// Arms: default cublasGemmEx; every cuBLASLt heuristic algo (FP32 compute, no TF32); swapped operand order
// (X^T = proj^T * rhs, O x N). Timing: median of 20 after 3 warm-ups, cudaEvent. Correctness: max rel diff vs default.
#include <cublas_v2.h>
#include <cublasLt.h>
#include <cuda_runtime.h>
#include <cstdio>
#include <cstdlib>
#include <vector>
#include <algorithm>
#include <cmath>
#include <functional>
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
	printf("shape O=%d N=%d K=%d  GFLOP=%.2f\n", O, N, K, 2.0 * O * N * K / 1e9);
	float *rhs, *proj, *X, *Xr, *Xs; size_t wsz = 64 << 20; void *ws;
	CK(cudaMalloc(&rhs, sizeof(float) * K * N)); CK(cudaMalloc(&proj, sizeof(float) * (size_t)K * O));
	CK(cudaMalloc(&X, sizeof(float) * (size_t)N * O)); CK(cudaMalloc(&Xr, sizeof(float) * (size_t)N * O)); CK(cudaMalloc(&Xs, sizeof(float) * (size_t)N * O));
	CK(cudaMalloc(&ws, wsz));
	std::vector<float> h((size_t)K * O); srand(1);
	for (auto &v : h) v = (rand() / (float)RAND_MAX) - 0.5f;
	CK(cudaMemcpy(proj, h.data(), sizeof(float) * (size_t)K * O, cudaMemcpyHostToDevice));
	CK(cudaMemcpy(rhs, h.data(), sizeof(float) * (size_t)K * N, cudaMemcpyHostToDevice));
	cudaStream_t s; cudaStreamCreate(&s);
	cublasHandle_t hb; CK(cublasCreate(&hb)); CK(cublasSetStream(hb, s));
	const float one = 1.f, zero = 0.f;
	float tdef = timeit(s, [&] { CK(cublasGemmEx(hb, CUBLAS_OP_T, CUBLAS_OP_N, N, O, K, &one, rhs, CUDA_R_32F, K, proj, CUDA_R_32F, K, &zero, Xr, CUDA_R_32F, N, CUBLAS_COMPUTE_32F, CUBLAS_GEMM_DEFAULT)); });
	printf("default        %.3f ms  %.2f TFLOP/s\n", tdef, 2.0 * O * N * K / tdef / 1e9);
	float tsw = timeit(s, [&] { CK(cublasGemmEx(hb, CUBLAS_OP_T, CUBLAS_OP_N, O, N, K, &one, proj, CUDA_R_32F, K, rhs, CUDA_R_32F, K, &zero, Xs, CUDA_R_32F, O, CUBLAS_COMPUTE_32F, CUBLAS_GEMM_DEFAULT)); });
	printf("swapped(OxN)   %.3f ms  %.2f TFLOP/s\n", tsw, 2.0 * O * N * K / tsw / 1e9);
	cublasLtHandle_t lt; CK(cublasLtCreate(&lt));
	for (int sw = 0; sw < 2; sw++)
	{
		int m = sw ? O : N, n = sw ? N : O;
		const float *A = sw ? proj : rhs, *Bm = sw ? rhs : proj;
		cublasLtMatmulDesc_t op; CK(cublasLtMatmulDescCreate(&op, CUBLAS_COMPUTE_32F, CUDA_R_32F));
		cublasOperation_t ta = CUBLAS_OP_T, tb = CUBLAS_OP_N;
		CK(cublasLtMatmulDescSetAttribute(op, CUBLASLT_MATMUL_DESC_TRANSA, &ta, sizeof(ta)));
		CK(cublasLtMatmulDescSetAttribute(op, CUBLASLT_MATMUL_DESC_TRANSB, &tb, sizeof(tb)));
		cublasLtMatrixLayout_t la, lb, lc;
		CK(cublasLtMatrixLayoutCreate(&la, CUDA_R_32F, K, m, K)); CK(cublasLtMatrixLayoutCreate(&lb, CUDA_R_32F, K, n, K)); CK(cublasLtMatrixLayoutCreate(&lc, CUDA_R_32F, m, n, m));
		cublasLtMatmulPreference_t pref; CK(cublasLtMatmulPreferenceCreate(&pref));
		CK(cublasLtMatmulPreferenceSetAttribute(pref, CUBLASLT_MATMUL_PREF_MAX_WORKSPACE_BYTES, &wsz, sizeof(wsz)));
		cublasLtMatmulHeuristicResult_t res[32]; int nres = 0;
		CK(cublasLtMatmulAlgoGetHeuristic(lt, op, la, lb, lc, lc, pref, 32, res, &nres));
		for (int i = 0; i < nres; i++)
		{
			float *C = sw ? Xs : X;
			float t = timeit(s, [&] { CK(cublasLtMatmul(lt, op, &one, A, la, Bm, lb, &zero, C, lc, C, lc, &res[i].algo, ws, wsz, s)); });
			// correctness vs default (same layout)
			std::vector<float> a((size_t)N * O), b((size_t)N * O);
			cudaMemcpy(a.data(), C, sizeof(float) * a.size(), cudaMemcpyDeviceToHost);
			if (!sw) cudaMemcpy(b.data(), Xr, sizeof(float) * b.size(), cudaMemcpyDeviceToHost);
			double md = 0; if (!sw) for (size_t j = 0; j < a.size(); j++) md = std::max(md, (double)fabs(a[j] - b[j]) / (fabs(b[j]) + 1e-3));
			int tile = 0, splitk = 0, stages = 0; size_t w;
			cublasLtMatmulAlgoConfigGetAttribute(&res[i].algo, CUBLASLT_ALGO_CONFIG_TILE_ID, &tile, sizeof(tile), &w);
			cublasLtMatmulAlgoConfigGetAttribute(&res[i].algo, CUBLASLT_ALGO_CONFIG_SPLITK_NUM, &splitk, sizeof(splitk), &w);
			cublasLtMatmulAlgoConfigGetAttribute(&res[i].algo, CUBLASLT_ALGO_CONFIG_STAGES_ID, &stages, sizeof(stages), &w);
			printf("lt %s algo%-2d tile%-3d splitk%-2d stages%-3d ws%7zu  %.3f ms  %.2f TFLOP/s  vs default %+.1f%%  maxrel %.1e\n",
			       sw ? "swap" : "orig", i, tile, splitk, stages, res[i].workspaceSize, t, 2.0 * O * N * K / t / 1e9, 100.0 * (t / tdef - 1), md);
		}
	}
	return 0;
}
