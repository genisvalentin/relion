// Replay MANY captured back-projection calls (RELION_BP8_DUMP_N) into accumulating volumes: tiled (BB7) twice and BP8,
// then compare the summed volumes (real, weight and the ratio real/weight the reconstruction divides).
// usage: bp8_accum NY dump1 dump2 ...
#include "src/acc/acc_ptr.h"
#include "src/acc/acc_projector.h"
#include "src/acc/acc_projectorkernel_impl.h"
#include "src/acc/cuda/cuda_kernels/BP.cuh"
#include <cstdio>
#include <cmath>
#include <vector>

int main(int argc, char **argv)
{
	const int ny = atoi(argv[1]);
	float *v[3][3] = {}; size_t NV = 0; float *d = nullptr; size_t dcap = 0;
	std::vector<double> R[3];   // double-precision host reference (real, imag, weight)
	for (int fi = 2; fi < argc; fi++)
	{
		FILE *f = fopen(argv[fi], "rb");
		long hd[12]; float sc[3];
		if (fread(hd, sizeof(long), 12, f) != 12 || fread(sc, 4, 3, f) != 3) return 1;
		const unsigned img_x = hd[0], img_y = hd[1], T = hd[2], O = hd[3]; const int max_r2 = hd[4];
		const unsigned mdl_x = hd[5], mdl_y = hd[6], mdl_z = hd[7]; const int initY = hd[8], initZ = hd[9]; const bool prem = hd[10];
		const size_t np = (size_t)img_x * img_y, nw = (size_t)O * T;
		std::vector<float> h(np * 4 + 2 * T + nw + 9 * O);
		if (fread(h.data(), 4, h.size(), f) != h.size()) return 2;
		fclose(f);
		if (NV == 0)
		{
			NV = (size_t)mdl_x * mdl_y * mdl_z;
			for (int a = 0; a < 3; a++) for (int c = 0; c < 3; c++) { cudaMalloc(&v[a][c], NV * 4); cudaMemset(v[a][c], 0, NV * 4); }
		}
		if (R[0].empty()) for (int c = 0; c < 3; c++) R[c].assign(NV, 0.);
		{
			// host reference, BP8/tiled formula in double
			const float *hre = h.data(), *him = hre + np, *hmis = hre + 2 * np, *hctf = hre + 3 * np, *htx = hre + 4 * np, *hty = htx + T, *hw = hty + T, *heu = hw + nw;
			const double mr2 = (double)max_r2 * sc[2] * sc[2];
			for (unsigned o = 0; o < O; o++)
			{
				bool any = false; for (unsigned t = 0; t < T; t++) if (hw[o * T + t] >= sc[0]) { any = true; break; }
				if (!any) continue;
				const float *e = heu + 9 * o;
				for (size_t p = 0; p < np; p++)
				{
					const int x = p % img_x; int y = p / img_x; if (y > (int)(img_y / 2)) y -= img_y;
					double xp = ((double)e[0] * x + (double)e[1] * y) * sc[2], yp = ((double)e[3] * x + (double)e[4] * y) * sc[2], zp = ((double)e[6] * x + (double)e[7] * y) * sc[2];
					if (xp * xp + yp * yp + zp * zp > mr2) continue;
					double Fw = 0, rr = 0, ii = 0;
					for (unsigned t = 0; t < T; t++)
					{
						const double ww = hw[o * T + t]; if (ww < sc[0]) continue;
						const double wt = prem ? ww / sc[1] * hmis[p] : ww / sc[1] * hctf[p] * hmis[p];
						Fw += wt * hctf[p];
						const double a = x * (double)htx[t] + y * (double)hty[t], cs = cos(a), sn = sin(a);
						rr += (cs * hre[p] - sn * him[p]) * wt; ii += (cs * him[p] + sn * hre[p]) * wt;
					}
					if (!(Fw > 0)) continue;
					if (xp < 0) { xp = -xp; yp = -yp; zp = -zp; ii = -ii; }
					const int x0 = (int)floor(xp), y0f = (int)floor(yp), z0f = (int)floor(zp);
					const double fx = xp - x0, fy = yp - y0f, fz = zp - z0f;
					const long base = (long)(z0f - initZ) * mdl_x * mdl_y + (long)(y0f - initY) * mdl_x + x0;
					const double dd[8] = { (1-fz)*(1-fy)*(1-fx), (1-fz)*(1-fy)*fx, (1-fz)*fy*(1-fx), (1-fz)*fy*fx, fz*(1-fy)*(1-fx), fz*(1-fy)*fx, fz*fy*(1-fx), fz*fy*fx };
					const long off[8] = { 0, 1, (long)mdl_x, (long)mdl_x + 1, (long)mdl_x * mdl_y, (long)mdl_x * mdl_y + 1, (long)mdl_x * mdl_y + mdl_x, (long)mdl_x * mdl_y + mdl_x + 1 };
					for (int k = 0; k < 8; k++) { R[0][base + off[k]] += dd[k] * rr; R[1][base + off[k]] += dd[k] * ii; R[2][base + off[k]] += dd[k] * Fw; }
				}
			}
		}
		if (h.size() > dcap) { if (d) cudaFree(d); dcap = h.size(); cudaMalloc(&d, dcap * 4); }
		cudaMemcpy(d, h.data(), h.size() * 4, cudaMemcpyHostToDevice);
		float *re = d, *im = d + np, *mis = d + 2 * np, *ctf = d + 3 * np, *tx = d + 4 * np, *ty = tx + T, *w = ty + T, *eu = w + nw;
		dim3 grid((np + 127) / 128, O);
		for (int a = 0; a < 2; a++)
			if (prem) cuda_kernel_backproject3D_tiled<true, 128, true><<<grid, 128, 3 * T * 4>>>(re, im, tx, ty, w, mis, ctf, T, sc[0], sc[1], eu,
				v[a][0], v[a][1], v[a][2], max_r2, sc[2], img_x, img_y, np, mdl_x, mdl_y, initY, initZ);
			else cuda_kernel_backproject3D_tiled<false, 128, true><<<grid, 128, 3 * T * 4>>>(re, im, tx, ty, w, mis, ctf, T, sc[0], sc[1], eu,
				v[a][0], v[a][1], v[a][2], max_r2, sc[2], img_x, img_y, np, mdl_x, mdl_y, initY, initZ);
		unsigned nyy = ny > (int)O ? O : ny; if (nyy < 1) nyy = 1;
		if (prem) cuda_kernel_backproject3D_bp8<true><<<dim3((np + BP8_THREADS - 1) / BP8_THREADS, nyy), BP8_THREADS>>>(re, im, tx, ty, w, mis, ctf, T, O, sc[0], sc[1], eu,
			v[2][0], v[2][1], v[2][2], max_r2, sc[2], img_x, img_y, np, mdl_x, mdl_y, initY, initZ);
		else cuda_kernel_backproject3D_bp8<false><<<dim3((np + BP8_THREADS - 1) / BP8_THREADS, nyy), BP8_THREADS>>>(re, im, tx, ty, w, mis, ctf, T, O, sc[0], sc[1], eu,
			v[2][0], v[2][1], v[2][2], max_r2, sc[2], img_x, img_y, np, mdl_x, mdl_y, initY, initZ);
		cudaDeviceSynchronize();
	}
	printf("calls %d sync: %s\n", argc - 2, cudaGetErrorString(cudaDeviceSynchronize()));
	std::vector<float> A[3], B[3], X[3];
	for (int c = 0; c < 3; c++)
	{
		A[c].resize(NV); B[c].resize(NV); X[c].resize(NV);
		cudaMemcpy(A[c].data(), v[0][c], NV * 4, cudaMemcpyDeviceToHost); cudaMemcpy(B[c].data(), v[1][c], NV * 4, cudaMemcpyDeviceToHost); cudaMemcpy(X[c].data(), v[2][c], NV * 4, cudaMemcpyDeviceToHost);
		double fl = 0, dx = 0, den = 0; size_t only = 0;
		for (size_t i = 0; i < NV; i++) { fl += ((double)A[c][i] - B[c][i]) * ((double)A[c][i] - B[c][i]); dx += ((double)A[c][i] - X[c][i]) * ((double)A[c][i] - X[c][i]); den += (double)A[c][i] * A[c][i]; only += (A[c][i] == 0) != (X[c][i] == 0); }
		double ea = 0, ex = 0, dr = 0;
		for (size_t i = 0; i < NV; i++) { ea += (A[c][i] - R[c][i]) * (A[c][i] - R[c][i]); ex += (X[c][i] - R[c][i]) * (X[c][i] - R[c][i]); dr += R[c][i] * R[c][i]; }
		printf("%d sum-volume floor rel_rms %.3e  bp8 rel_rms %.3e  zero-pattern mismatches %zu | vs double ref: tiled %.3e  bp8 %.3e\n", c, sqrt(fl / den), sqrt(dx / den), only, sqrt(ea / dr), sqrt(ex / dr));
	}
	double den = 0, fl = 0, dx = 0; size_t n = 0;
	for (size_t i = 0; i < NV; i++) if (A[2][i] > 0) { double r = A[0][i] / A[2][i]; den += r * r; n++; }
	for (size_t i = 0; i < NV; i++) if (A[2][i] > 0)
	{
		double ra = A[0][i] / A[2][i], rb = B[0][i] / B[2][i], rx = X[0][i] / X[2][i];
		fl += (ra - rb) * (ra - rb); dx += (ra - rx) * (ra - rx);
	}
	printf("ratio real/weight over %zu voxels: floor rel_rms %.3e  bp8 rel_rms %.3e\n", n, sqrt(fl / den), sqrt(dx / den));
	return 0;
}
