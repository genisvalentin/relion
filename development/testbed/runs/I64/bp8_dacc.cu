// I64: is BP8's difference from the atomic kernels float summation error? Replays captured back-projection calls
// (RELION_BP8_DUMP files) into accumulating volumes and compares every variant against an EXACT accumulation of the
// same float contributions:
//   A, A2 = tiled with BB7 warp aggregation (production non-BP8 path), twice (identical-launch "floor")
//   S     = tiled scalar (no aggregation; upstream-like per-pair atomics)
//   X     = BP8 (orientation run merging in registers)
//   D     = tiled scalar logic, same float per-(orientation, pixel, corner) products, accumulated in DOUBLE
// Build with --fmad=false so every variant forms bitwise-identical float products (runs/I64/daccrun.sh).
// usage: bp8_dacc NY dump1 dump2 ...
#include "src/acc/acc_ptr.h"
#include "src/acc/acc_projector.h"
#include "src/acc/acc_projectorkernel_impl.h"
#include "src/acc/cuda/cuda_kernels/BP.cuh"
#include <cstdio>
#include <cmath>
#include <vector>

template < bool CTF_PREMULTIPLIED >
__global__ void __launch_bounds__(128) bp_tiled_dacc(
		const XFLOAT * __restrict__ g_img_real, const XFLOAT * __restrict__ g_img_imag,
		const XFLOAT * __restrict__ g_trans_x, const XFLOAT * __restrict__ g_trans_y,
		const XFLOAT * __restrict__ g_weights, const XFLOAT * __restrict__ g_Minvsigma2s, const XFLOAT * __restrict__ g_ctfs,
		unsigned long translation_num, XFLOAT significant_weight, XFLOAT weight_norm, const XFLOAT * __restrict__ g_eulers,
		double *g_model_real, double *g_model_imag, double *g_model_weight, int max_r2, XFLOAT padding_factor,
		unsigned img_x, unsigned img_y, unsigned img_xy, unsigned mdl_x, unsigned mdl_y, int mdl_inity, int mdl_initz)
{
	// Same expressions and order as cuda_kernel_backproject3D_tiled (scalar path); only the volume accumulation is double.
	extern __shared__ XFLOAT dacc_smem[];
	XFLOAT *s_w = dacc_smem, *s_tx = &dacc_smem[translation_num], *s_ty = &dacc_smem[2 * translation_num];
	__shared__ XFLOAT s_eulers[9];
	__shared__ int s_nsig;
	const unsigned tid = threadIdx.x, img = blockIdx.y;
	if (tid >= 32 && tid < 41) s_eulers[tid - 32] = g_eulers[(size_t)img * 9 + tid - 32];
	if (tid < 32)
	{
		int base = 0;
		for (unsigned long t0 = 0; t0 < translation_num; t0 += 32)
		{
			unsigned long itrans = t0 + tid;
			XFLOAT w = (XFLOAT)0.; bool sig = false;
			if (itrans < translation_num) { w = g_weights[(size_t)img * translation_num + itrans]; sig = (w >= significant_weight); }
			unsigned mask = __ballot_sync(0xffffffffu, sig);
			if (sig)
			{
				int pos = base + __popc(mask & ((1u << tid) - 1u));
				s_w[pos] = w / weight_norm; s_tx[pos] = g_trans_x[itrans]; s_ty[pos] = g_trans_y[itrans];
			}
			base += __popc(mask);
		}
		if (tid == 0) s_nsig = base;
	}
	__syncthreads();
	const int nsig = s_nsig;
	if (nsig == 0) return;
	const unsigned pixel = blockIdx.x * 128 + tid;
	if (pixel >= img_xy) return;
	int x = pixel % img_x, y = pixel / img_x;
	if (y > (int)(img_y / 2)) y = y - img_y;
	XFLOAT xp = (s_eulers[0] * x + s_eulers[1] * y ) * padding_factor;
	XFLOAT yp = (s_eulers[3] * x + s_eulers[4] * y ) * padding_factor;
	XFLOAT zp = (s_eulers[6] * x + s_eulers[7] * y ) * padding_factor;
	const int max_r2_vol = max_r2 * padding_factor * padding_factor;
	if ((xp * xp + yp * yp + zp * zp) > max_r2_vol) return;
	XFLOAT Fweight = (XFLOAT)0.0, real = (XFLOAT)0.0, imag = (XFLOAT)0.0;
	const XFLOAT minvsigma2 = g_Minvsigma2s[pixel], ctf = g_ctfs[pixel];
	XFLOAT img_real = g_img_real[pixel], img_imag = g_img_imag[pixel];
	for (int i = 0; i < nsig; i++)
	{
		XFLOAT weight;
		if (CTF_PREMULTIPLIED) { weight = s_w[i] * minvsigma2; Fweight += weight * ctf; }
		else { weight = s_w[i] * ctf * minvsigma2; Fweight += weight * ctf; }
		XFLOAT temp_real, temp_imag;
		translatePixel(x, y, s_tx[i], s_ty[i], img_real, img_imag, temp_real, temp_imag);
		real += temp_real * weight;
		imag += temp_imag * weight;
	}
	if (!(Fweight > (XFLOAT)0.0)) return;
	if (xp < (XFLOAT)0.0) { xp = -xp; yp = -yp; zp = -zp; imag = -imag; }
	int x0 = floorf(xp); XFLOAT fx = xp - x0;
	int y0 = floorf(yp); XFLOAT fy = yp - y0; y0 -= mdl_inity;
	int z0 = floorf(zp); XFLOAT fz = zp - z0; z0 -= mdl_initz;
	XFLOAT mfx = (XFLOAT)1.0 - fx, mfy = (XFLOAT)1.0 - fy, mfz = (XFLOAT)1.0 - fz;
	const unsigned mdl_xy = mdl_x * mdl_y;
	const unsigned i000 = z0 * mdl_xy + y0 * mdl_x + x0, i010 = i000 + mdl_x, i100 = i000 + mdl_xy, i110 = i100 + mdl_x;
	const unsigned idx[8] = { i000, i000 + 1, i010, i010 + 1, i100, i100 + 1, i110, i110 + 1 };
	const XFLOAT dd[8] = { mfz * mfy * mfx, mfz * mfy * fx, mfz * fy * mfx, mfz * fy * fx,
	                        fz * mfy * mfx,  fz * mfy * fx,  fz * fy * mfx,  fz * fy * fx };
#pragma unroll
	for (int k = 0; k < 8; k++)
	{
		const XFLOAT vr = dd[k] * real, vi = dd[k] * imag, vw = dd[k] * Fweight;   // the float products all variants add
		atomicAdd(&g_model_real[idx[k]], (double)vr);
		atomicAdd(&g_model_imag[idx[k]], (double)vi);
		atomicAdd(&g_model_weight[idx[k]], (double)vw);
	}
}

int main(int argc, char **argv)
{
	const int ny = atoi(argv[1]);
	enum { VA, VA2, VS, VX, NVAR };
	const char *name[NVAR] = { "BB7", "BB7-repeat", "scalar", "BP8" };
	float *v[NVAR][3] = {}; double *dv[3] = {}; size_t NV = 0; float *d = nullptr; size_t dcap = 0;
	unsigned MX = 0, MY = 0, MZ = 0; int IY = 0, IZ = 0; double rmax = 0;
	for (int fi = 2; fi < argc; fi++)
	{
		FILE *f = fopen(argv[fi], "rb");
		long hd[12]; float sc[3];
		if (!f || fread(hd, sizeof(long), 12, f) != 12 || fread(sc, 4, 3, f) != 3) return 1;
		const unsigned img_x = hd[0], img_y = hd[1], T = hd[2], O = hd[3]; const int max_r2 = hd[4];
		const unsigned mdl_x = hd[5], mdl_y = hd[6], mdl_z = hd[7]; const int initY = hd[8], initZ = hd[9]; const bool prem = hd[10];
		const size_t np = (size_t)img_x * img_y, nw = (size_t)O * T;
		std::vector<float> h(np * 4 + 2 * T + nw + 9 * O);
		if (fread(h.data(), 4, h.size(), f) != h.size()) return 2;
		fclose(f);
		if (NV == 0)
		{
			NV = (size_t)mdl_x * mdl_y * mdl_z; MX = mdl_x; MY = mdl_y; MZ = mdl_z; IY = initY; IZ = initZ;
			rmax = sqrt((double)max_r2) * sc[2];
			for (int a = 0; a < NVAR; a++) for (int c = 0; c < 3; c++) { cudaMalloc(&v[a][c], NV * 4); cudaMemset(v[a][c], 0, NV * 4); }
			for (int c = 0; c < 3; c++) { cudaMalloc(&dv[c], NV * 8); cudaMemset(dv[c], 0, NV * 8); }
		}
		else if ((size_t)mdl_x * mdl_y * mdl_z != NV) { fprintf(stderr, "model size differs: %s\n", argv[fi]); return 3; }
		if (h.size() > dcap) { if (d) cudaFree(d); dcap = h.size(); cudaMalloc(&d, dcap * 4); }
		cudaMemcpy(d, h.data(), h.size() * 4, cudaMemcpyHostToDevice);
		float *re = d, *im = d + np, *mis = d + 2 * np, *ctf = d + 3 * np, *tx = d + 4 * np, *ty = tx + T, *w = ty + T, *eu = w + nw;
		dim3 grid((np + 127) / 128, O);
		for (int a = VA; a <= VA2; a++)
			if (prem) cuda_kernel_backproject3D_tiled<true, 128, true><<<grid, 128, 3 * T * 4>>>(re, im, tx, ty, w, mis, ctf, T, sc[0], sc[1], eu,
				v[a][0], v[a][1], v[a][2], max_r2, sc[2], img_x, img_y, np, mdl_x, mdl_y, initY, initZ);
			else cuda_kernel_backproject3D_tiled<false, 128, true><<<grid, 128, 3 * T * 4>>>(re, im, tx, ty, w, mis, ctf, T, sc[0], sc[1], eu,
				v[a][0], v[a][1], v[a][2], max_r2, sc[2], img_x, img_y, np, mdl_x, mdl_y, initY, initZ);
		if (prem) cuda_kernel_backproject3D_tiled<true, 128, false><<<grid, 128, 3 * T * 4>>>(re, im, tx, ty, w, mis, ctf, T, sc[0], sc[1], eu,
			v[VS][0], v[VS][1], v[VS][2], max_r2, sc[2], img_x, img_y, np, mdl_x, mdl_y, initY, initZ);
		else cuda_kernel_backproject3D_tiled<false, 128, false><<<grid, 128, 3 * T * 4>>>(re, im, tx, ty, w, mis, ctf, T, sc[0], sc[1], eu,
			v[VS][0], v[VS][1], v[VS][2], max_r2, sc[2], img_x, img_y, np, mdl_x, mdl_y, initY, initZ);
		unsigned nyy = ny > (int)O ? O : ny; if (nyy < 1) nyy = 1;
		if (prem) cuda_kernel_backproject3D_bp8<true><<<dim3((np + BP8_THREADS - 1) / BP8_THREADS, nyy), BP8_THREADS>>>(re, im, tx, ty, w, mis, ctf, T, O, sc[0], sc[1], eu,
			v[VX][0], v[VX][1], v[VX][2], max_r2, sc[2], img_x, img_y, np, mdl_x, mdl_y, initY, initZ);
		else cuda_kernel_backproject3D_bp8<false><<<dim3((np + BP8_THREADS - 1) / BP8_THREADS, nyy), BP8_THREADS>>>(re, im, tx, ty, w, mis, ctf, T, O, sc[0], sc[1], eu,
			v[VX][0], v[VX][1], v[VX][2], max_r2, sc[2], img_x, img_y, np, mdl_x, mdl_y, initY, initZ);
		if (prem) bp_tiled_dacc<true><<<grid, 128, 3 * T * 4>>>(re, im, tx, ty, w, mis, ctf, T, sc[0], sc[1], eu,
			dv[0], dv[1], dv[2], max_r2, sc[2], img_x, img_y, np, mdl_x, mdl_y, initY, initZ);
		else bp_tiled_dacc<false><<<grid, 128, 3 * T * 4>>>(re, im, tx, ty, w, mis, ctf, T, sc[0], sc[1], eu,
			dv[0], dv[1], dv[2], max_r2, sc[2], img_x, img_y, np, mdl_x, mdl_y, initY, initZ);
		cudaDeviceSynchronize();
	}
	printf("calls %d sync: %s\n", argc - 2, cudaGetErrorString(cudaDeviceSynchronize()));
	std::vector<float> V[NVAR][3]; std::vector<double> D[3];
	for (int c = 0; c < 3; c++)
	{
		D[c].resize(NV); cudaMemcpy(D[c].data(), dv[c], NV * 8, cudaMemcpyDeviceToHost);
		for (int a = 0; a < NVAR; a++) { V[a][c].resize(NV); cudaMemcpy(V[a][c].data(), v[a][c], NV * 4, cudaMemcpyDeviceToHost); }
	}
	// relative RMS against the exact (double) accumulation, per channel, overall and in 8 radial shells of the model
	const int NB = 8;
	std::vector<int> bin(NV);
	for (size_t i = 0; i < NV; i++)
	{
		const long xi = i % MX, yi = (long)((i / MX) % MY) + IY, zi = (long)(i / ((size_t)MX * MY)) + IZ;
		int b = (int)(sqrt((double)(xi * xi + yi * yi + zi * zi)) / rmax * NB); bin[i] = b < 0 ? 0 : (b >= NB ? NB - 1 : b);
	}
	const char *cn[3] = { "real", "imag", "weight" };
	for (int c = 0; c < 3; c++)
	{
		double den = 0, num[NVAR] = {}, fl = 0; double bden[NB] = {}, bnum[NVAR][NB] = {}, bfl[NB] = {};
		for (size_t i = 0; i < NV; i++)
		{
			const double r = D[c][i]; den += r * r; bden[bin[i]] += r * r;
			for (int a = 0; a < NVAR; a++) { const double e = V[a][c][i] - r; num[a] += e * e; bnum[a][bin[i]] += e * e; }
			const double q = (double)V[VA][c][i] - V[VA2][c][i]; fl += q * q; bfl[bin[i]] += q * q;
		}
		printf("%-6s vs exact:", cn[c]);
		for (int a = 0; a < NVAR; a++) printf("  %s %.3e", name[a], sqrt(num[a] / den));
		printf("  | BB7 vs BB7-repeat %.3e\n", sqrt(fl / den));
		if (c == 0)
			for (int b = 0; b < NB; b++)
			{
				if (bden[b] == 0) continue;
				printf("   shell %d/%d (r/rmax %.2f-%.2f):", b + 1, NB, (double)b / NB, (double)(b + 1) / NB);
				for (int a = 0; a < NVAR; a++) printf("  %s %.3e", name[a], sqrt(bnum[a][b] / bden[b]));
				printf("  | floor %.3e\n", sqrt(bfl[b] / bden[b]));
			}
	}
	double den = 0, num[NVAR] = {}; size_t n = 0;
	for (size_t i = 0; i < NV; i++) if (D[2][i] > 0)
	{
		const double r = D[0][i] / D[2][i]; den += r * r; n++;
		for (int a = 0; a < NVAR; a++) { const double e = (V[a][2][i] > 0 ? V[a][0][i] / V[a][2][i] : 0.) - r; num[a] += e * e; }
	}
	printf("ratio real/weight vs exact over %zu voxels:", n);
	for (int a = 0; a < NVAR; a++) printf("  %s %.3e", name[a], sqrt(num[a] / den));
	printf("\n");
	return 0;
}
