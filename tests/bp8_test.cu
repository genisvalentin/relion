// Standalone check: BP8 vs BB7 tiled back-projection on synthetic broad-posterior input.
// Build: nvcc -O3 -arch=sm_89 -std=c++17 -I<worktree> -I<worktree>/build-includes tests/bp8_test.cu -o bp8_test
#include "src/acc/acc_ptr.h"
#include "src/acc/acc_projector.h"
#include "src/acc/acc_projectorkernel_impl.h"
#include "src/acc/cuda/cuda_kernels/BP.cuh"
#include <random>
#include <cmath>
#include <cstdio>
#include <vector>

static void rot(double a, double b, double g, float *E) // ZYZ Euler -> row-major 3x3 (RELION convention)
{
	double ca = cos(a), sa = sin(a), cb = cos(b), sb = sin(b), cg = cos(g), sg = sin(g);
	double cc = cb * ca, cs = cb * sa, sc = sb * ca, ss = sb * sa;
	double A[9] = { cg * cc - sg * sa, cg * cs + sg * ca, -cg * sb, -sg * cc - cg * sa, -sg * cs + cg * ca, sg * sb, sc, ss, cb };
	for (int i = 0; i < 9; i++) E[i] = (float)A[i];
}

int main(int argc, char **argv)
{
	const unsigned img_x = 97, img_y = 192, T = 36;
	const unsigned O = argc > 1 ? atoi(argv[1]) : 96;
	const int maxR = 96; const float pad = 1.f; const int max_r2 = maxR * maxR;
	const unsigned mdl_x = maxR + 3, mdl_y = 2 * maxR + 3, mdl_z = 2 * maxR + 3; const int initY = -(maxR + 1), initZ = -(maxR + 1);
	const size_t NV = (size_t)mdl_x * mdl_y * mdl_z, NP = (size_t)img_x * img_y;
	std::mt19937 rng(7); std::uniform_real_distribution<float> U(-1, 1); std::uniform_real_distribution<float> U01(0, 1);
	std::vector<float> re(NP), im(NP), mis(NP), ctf(NP), tx(T), ty(T), w((size_t)O * T), eul(9 * O);
	for (size_t i = 0; i < NP; i++) { re[i] = U(rng); im[i] = U(rng); mis[i] = 0.5f + U01(rng); ctf[i] = U(rng); }
	for (unsigned t = 0; t < T; t++) { tx[t] = -2 * M_PI * U(rng) * 2 / 192; ty[t] = -2 * M_PI * U(rng) * 2 / 192; }
	for (size_t i = 0; i < w.size(); i++) w[i] = (U01(rng) < 0.08f) ? U01(rng) : -1e30f;
	const double step = (argc > 2 ? atof(argv[2]) : 0.47) * M_PI / 180;
	for (unsigned o = 0; o < O; o++) rot(0.3 + step * (o % 5), 1.1 + step * ((o / 5) % 5), 0.7 + step * (o / 25), &eul[9 * o]);
	float *d_re, *d_im, *d_mis, *d_ctf, *d_tx, *d_ty, *d_w, *d_e, *v[2][3];
	auto up = [](float **d, const std::vector<float> &h) { cudaMalloc(d, h.size() * 4); cudaMemcpy(*d, h.data(), h.size() * 4, cudaMemcpyHostToDevice); };
	up(&d_re, re); up(&d_im, im); up(&d_mis, mis); up(&d_ctf, ctf); up(&d_tx, tx); up(&d_ty, ty); up(&d_w, w); up(&d_e, eul);
	for (int a = 0; a < 2; a++) for (int c = 0; c < 3; c++) { cudaMalloc(&v[a][c], NV * 4); cudaMemset(v[a][c], 0, NV * 4); }
	const float sigw = 0.f, norm = 3.f;
	dim3 grid((img_x * img_y + 127) / 128, O);
	cuda_kernel_backproject3D_tiled<false, 128, true><<<grid, 128, 3 * T * 4>>>(d_re, d_im, d_tx, d_ty, d_w, d_mis, d_ctf, T, sigw, norm, d_e,
		v[0][0], v[0][1], v[0][2], max_r2, pad, img_x, img_y, img_x * img_y, mdl_x, mdl_y, initY, initZ);
	cuda_kernel_backproject3D_bp8<false><<<(img_x * img_y + BP8_THREADS - 1) / BP8_THREADS, BP8_THREADS>>>(d_re, d_im, d_tx, d_ty, d_w, d_mis, d_ctf, T, O, sigw, norm, d_e,
		v[1][0], v[1][1], v[1][2], max_r2, pad, img_x, img_y, img_x * img_y, mdl_x, mdl_y, initY, initZ);
	printf("sync: %s\n", cudaGetErrorString(cudaDeviceSynchronize()));
	const char *nm[3] = {"real", "imag", "weight"};
	for (int c = 0; c < 3; c++)
	{
		std::vector<float> a(NV), b(NV); cudaMemcpy(a.data(), v[0][c], NV * 4, cudaMemcpyDeviceToHost); cudaMemcpy(b.data(), v[1][c], NV * 4, cudaMemcpyDeviceToHost);
		double num = 0, den = 0, mx = 0; size_t nz_a = 0, nz_b = 0, onlya = 0, onlyb = 0;
		for (size_t i = 0; i < NV; i++) { double d = (double)a[i] - b[i]; num += d * d; den += (double)a[i] * a[i]; mx = std::max(mx, fabs(d));
			nz_a += a[i] != 0; nz_b += b[i] != 0; onlya += (a[i] != 0 && b[i] == 0); onlyb += (b[i] != 0 && a[i] == 0); }
		printf("%-6s rel_rms %.3e max %.3e nonzero tiled %zu bp8 %zu only_tiled %zu only_bp8 %zu\n", nm[c], sqrt(num / den), mx, nz_a, nz_b, onlya, onlyb);
	}
	// timing
	cudaEvent_t e0, e1; cudaEventCreate(&e0); cudaEventCreate(&e1); float ms;
	for (int k = 0; k < 2; k++)
	{
		cudaEventRecord(e0);
		for (int r = 0; r < 20; r++)
			if (k == 0) cuda_kernel_backproject3D_tiled<false, 128, true><<<grid, 128, 3 * T * 4>>>(d_re, d_im, d_tx, d_ty, d_w, d_mis, d_ctf, T, sigw, norm, d_e,
				v[0][0], v[0][1], v[0][2], max_r2, pad, img_x, img_y, img_x * img_y, mdl_x, mdl_y, initY, initZ);
			else cuda_kernel_backproject3D_bp8<false><<<(img_x * img_y + BP8_THREADS - 1) / BP8_THREADS, BP8_THREADS>>>(d_re, d_im, d_tx, d_ty, d_w, d_mis, d_ctf, T, O, sigw, norm, d_e,
				v[1][0], v[1][1], v[1][2], max_r2, pad, img_x, img_y, img_x * img_y, mdl_x, mdl_y, initY, initZ);
		cudaEventRecord(e1); cudaEventSynchronize(e1); cudaEventElapsedTime(&ms, e0, e1);
		printf("%s: %.3f ms/launch\n", k == 0 ? "tiled+BB7" : "BP8", ms / 20);
	}
	return 0;
}
