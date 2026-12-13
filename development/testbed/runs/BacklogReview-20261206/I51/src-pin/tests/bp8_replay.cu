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
	float *v[3][3];
	for (int a = 0; a < 3; a++) for (int c = 0; c < 3; c++) { cudaMalloc(&v[a][c], NV * 4); cudaMemset(v[a][c], 0, NV * 4); }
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
	printf("sync: %s\n", cudaGetErrorString(cudaDeviceSynchronize()));
	const char *nm[3] = {"real", "imag", "weight"};
	for (int c = 0; c < 3; c++)
	{
		std::vector<float> a(NV), b(NV), x(NV);
		cudaMemcpy(a.data(), v[0][c], NV * 4, cudaMemcpyDeviceToHost); cudaMemcpy(b.data(), v[1][c], NV * 4, cudaMemcpyDeviceToHost); cudaMemcpy(x.data(), v[2][c], NV * 4, cudaMemcpyDeviceToHost);
		double fl = 0, dx = 0, den = 0; size_t onlyA = 0, onlyX = 0, nz = 0;
		for (size_t i = 0; i < NV; i++) { fl += ((double)a[i] - b[i]) * ((double)a[i] - b[i]); dx += ((double)a[i] - x[i]) * ((double)a[i] - x[i]); den += (double)a[i] * a[i];
			nz += a[i] != 0; onlyA += (a[i] != 0 && x[i] == 0); onlyX += (x[i] != 0 && a[i] == 0); }
		printf("%-6s nonzero %zu  floor(tiled vs tiled) rel_rms %.3e   bp8 vs tiled rel_rms %.3e  only_tiled %zu only_bp8 %zu\n", nm[c], nz, sqrt(fl / den), sqrt(dx / den), onlyA, onlyX);
	}
	{
		// ratio data/weight per voxel (what the reconstruction divides): floor vs bp8, rms and max relative
		std::vector<float> ar(NV), aw(NV), br(NV), bw(NV), xr(NV), xw(NV);
		cudaMemcpy(ar.data(), v[0][0], NV * 4, cudaMemcpyDeviceToHost); cudaMemcpy(aw.data(), v[0][2], NV * 4, cudaMemcpyDeviceToHost);
		cudaMemcpy(br.data(), v[1][0], NV * 4, cudaMemcpyDeviceToHost); cudaMemcpy(bw.data(), v[1][2], NV * 4, cudaMemcpyDeviceToHost);
		cudaMemcpy(xr.data(), v[2][0], NV * 4, cudaMemcpyDeviceToHost); cudaMemcpy(xw.data(), v[2][2], NV * 4, cudaMemcpyDeviceToHost);
		double den = 0, fl = 0, dx = 0, mfl = 0, mdx = 0; size_t n = 0;
		for (size_t i = 0; i < NV; i++) if (aw[i] > 0) { double ra = ar[i] / aw[i]; den += ra * ra; n++; }
		const double rms = sqrt(den / n);
		for (size_t i = 0; i < NV; i++) if (aw[i] > 0)
		{
			const double ra = ar[i] / aw[i], rb = br[i] / bw[i], rx = xr[i] / xw[i];
			fl += (ra - rb) * (ra - rb); dx += (ra - rx) * (ra - rx);
			mfl = fmax(mfl, fabs(ra - rb) / rms); mdx = fmax(mdx, fabs(ra - rx) / rms);
		}
		printf("ratio real/weight: floor rel_rms %.3e max %.3e   bp8 rel_rms %.3e max %.3e\n", sqrt(fl / den), mfl, sqrt(dx / den), mdx);
	}
	return 0;
}
