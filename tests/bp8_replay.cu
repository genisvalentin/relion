// Replay one captured back-projection call (RELION_BP8_DUMP) through the BB7 tiled kernel (twice: floor) and BP8.
#include "src/acc/acc_ptr.h"
#include "src/acc/acc_projector.h"
#include "src/acc/acc_projectorkernel_impl.h"
#include "src/acc/cuda/cuda_kernels/BP.cuh"
#include <cstdio>
#include <cmath>
#include <vector>

int main(int argc, char **argv)
{
	FILE *f = fopen(argv[1], "rb");
	long hd[12]; float sc[3];
	if (fread(hd, sizeof(long), 12, f) != 12 || fread(sc, 4, 3, f) != 3) return 1;
	const unsigned img_x = hd[0], img_y = hd[1], T = hd[2], O = hd[3]; const int max_r2 = hd[4];
	const unsigned mdl_x = hd[5], mdl_y = hd[6], mdl_z = hd[7]; const int initY = hd[8], initZ = hd[9]; const bool prem = hd[10];
	const size_t np = (size_t)img_x * img_y, nw = (size_t)O * T, NV = (size_t)mdl_x * mdl_y * mdl_z;
	std::vector<float> h(np * 4 + 2 * T + nw + 9 * O);
	if (fread(h.data(), 4, h.size(), f) != h.size()) return 2;
	fclose(f);
	size_t nsig = 0, osig = 0;
	for (unsigned o = 0; o < O; o++) { bool any = false; for (unsigned t = 0; t < T; t++) if (h[np * 4 + 2 * T + o * T + t] >= sc[0]) { nsig++; any = true; } osig += any; }
	printf("img %ux%u T %u O %u (sig orientations %zu, sig pairs %zu) maxR2 %d mdl %ux%ux%u init %d,%d prem %d sigw %g norm %g pad %g\n",
		img_x, img_y, T, O, osig, nsig, max_r2, mdl_x, mdl_y, mdl_z, initY, initZ, (int)prem, sc[0], sc[1], sc[2]);
	float *d; cudaMalloc(&d, h.size() * 4); cudaMemcpy(d, h.data(), h.size() * 4, cudaMemcpyHostToDevice);
	float *re = d, *im = d + np, *mis = d + 2 * np, *ctf = d + 3 * np, *tx = d + 4 * np, *ty = tx + T, *w = ty + T, *eu = w + nw;
	float *v[4][3];
	for (int a = 0; a < 4; a++) for (int c = 0; c < 3; c++) { cudaMalloc(&v[a][c], NV * 4); cudaMemset(v[a][c], 0, NV * 4); }
	dim3 grid((np + 127) / 128, O);
	for (int a = 0; a < 2; a++)
		if (prem) cuda_kernel_backproject3D_tiled<true, 128, true><<<grid, 128, 3 * T * 4>>>(re, im, tx, ty, w, mis, ctf, T, sc[0], sc[1], eu,
			v[a][0], v[a][1], v[a][2], max_r2, sc[2], img_x, img_y, np, mdl_x, mdl_y, initY, initZ);
		else cuda_kernel_backproject3D_tiled<false, 128, true><<<grid, 128, 3 * T * 4>>>(re, im, tx, ty, w, mis, ctf, T, sc[0], sc[1], eu,
			v[a][0], v[a][1], v[a][2], max_r2, sc[2], img_x, img_y, np, mdl_x, mdl_y, initY, initZ);
	if (prem) cuda_kernel_backproject3D_bp8<true><<<dim3((np + BP8_THREADS - 1) / BP8_THREADS, argc > 2 ? atoi(argv[2]) : 1), BP8_THREADS>>>(re, im, tx, ty, w, mis, ctf, T, O, sc[0], sc[1], eu,
		v[2][0], v[2][1], v[2][2], max_r2, sc[2], img_x, img_y, np, mdl_x, mdl_y, initY, initZ);
	else cuda_kernel_backproject3D_bp8<false><<<dim3((np + BP8_THREADS - 1) / BP8_THREADS, argc > 2 ? atoi(argv[2]) : 1), BP8_THREADS>>>(re, im, tx, ty, w, mis, ctf, T, O, sc[0], sc[1], eu,
		v[2][0], v[2][1], v[2][2], max_r2, sc[2], img_x, img_y, np, mdl_x, mdl_y, initY, initZ);
	{
		const unsigned ntile = ((img_x + BP9_TW - 1) / BP9_TW) * ((img_y + BP9_TH - 1) / BP9_TH);
		if (prem) cuda_kernel_backproject3D_bp9<true><<<ntile, BP9_THREADS>>>(re, im, tx, ty, w, mis, ctf, T, O, sc[0], sc[1], eu,
			v[3][0], v[3][1], v[3][2], max_r2, sc[2], img_x, img_y, np, mdl_x, mdl_y, initY, initZ);
		else cuda_kernel_backproject3D_bp9<false><<<ntile, BP9_THREADS>>>(re, im, tx, ty, w, mis, ctf, T, O, sc[0], sc[1], eu,
			v[3][0], v[3][1], v[3][2], max_r2, sc[2], img_x, img_y, np, mdl_x, mdl_y, initY, initZ);
	}
	printf("sync: %s\n", cudaGetErrorString(cudaDeviceSynchronize()));
	const char *nm[3] = {"real", "imag", "weight"};
	for (int c = 0; c < 3; c++)
	{
		std::vector<float> a(NV), b(NV), x(NV), z(NV);
		cudaMemcpy(z.data(), v[3][c], NV * 4, cudaMemcpyDeviceToHost);
		cudaMemcpy(a.data(), v[0][c], NV * 4, cudaMemcpyDeviceToHost); cudaMemcpy(b.data(), v[1][c], NV * 4, cudaMemcpyDeviceToHost); cudaMemcpy(x.data(), v[2][c], NV * 4, cudaMemcpyDeviceToHost);
		double fl = 0, dx = 0, dz = 0, den = 0; size_t onlyA = 0, onlyX = 0, onlyZ = 0, nz = 0;
		for (size_t i = 0; i < NV; i++) { fl += ((double)a[i] - b[i]) * ((double)a[i] - b[i]); dx += ((double)a[i] - x[i]) * ((double)a[i] - x[i]); dz += ((double)a[i] - z[i]) * ((double)a[i] - z[i]); onlyZ += (z[i] != 0 && a[i] == 0) + (a[i] != 0 && z[i] == 0); den += (double)a[i] * a[i];
			nz += a[i] != 0; onlyA += (a[i] != 0 && x[i] == 0); onlyX += (x[i] != 0 && a[i] == 0); }
		printf("%-6s nonzero %zu  floor(tiled vs tiled) rel_rms %.3e   bp8 vs tiled %.3e (only %zu/%zu)  bp9 vs tiled %.3e (mismatch nz %zu)\n", nm[c], nz, sqrt(fl / den), sqrt(dx / den), onlyA, onlyX, sqrt(dz / den), onlyZ);
	}
	return 0;
}
