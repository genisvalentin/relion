// I93-P2 offline gate: isolated timing of BP8 on captured FIX-BG-L3 calls at T = 84 (runs/I93/q5/bp8dump), table path
// (production TAB = 1, unpacked and packed) against the hybrid column (TAB = 4: the K most-used translations of the call in
// shared memory, the rest from the table; the slot kernel cuda_kernel_bp8_topk is included in the hybrid's time).
// Copy of the I86 slice-6 harness (runs/I86/s6/bp8_time6.cu). Prints per-call medians, the column check (hybrid column vs
// table, bitwise) and per-variant totals.
// usage: bp8_time_p2 REPS dump1 dump2 ...   (build: nvcc -O3 -arch=sm_89 -D_CUDA_ENABLED -I <src tree> bp8_time_p2.cu)
#include "src/acc/acc_ptr.h"
#include "src/acc/acc_projector.h"
#include "src/acc/acc_projectorkernel_impl.h"
#include "src/acc/cuda/cuda_kernels/BP.cuh"
#include <algorithm>
#include <cstdio>
#include <vector>

typedef void (*bp8_fn)(const XFLOAT *, const XFLOAT *, const XFLOAT *, const XFLOAT *, const XFLOAT *, const XFLOAT *,
		const XFLOAT *, unsigned, unsigned, XFLOAT, XFLOAT, const XFLOAT *, XFLOAT *, XFLOAT *, XFLOAT *, int, XFLOAT,
		unsigned, unsigned, unsigned, unsigned, unsigned, int, int, const float2 *, unsigned long long *, const int *, unsigned);

struct Var { const char *name; bp8_fn f[2]; unsigned K; };   // [prem]; K > 0: hybrid with K column slots

int main(int argc, char **argv)
{
	const int reps = atoi(argv[1]);
	Var vars[] = {
		{ "tab",    { cuda_kernel_backproject3D_bp8<false, 1, false>, cuda_kernel_backproject3D_bp8<true, 1, false> }, 0 },
		{ "pack",   { cuda_kernel_backproject3D_bp8<false, 1, true>,  cuda_kernel_backproject3D_bp8<true, 1, true> },  0 },
		{ "hyb40",  { cuda_kernel_backproject3D_bp8<false, 4, false>, cuda_kernel_backproject3D_bp8<true, 4, false> }, 40 },
		{ "hyb40p", { cuda_kernel_backproject3D_bp8<false, 4, true>,  cuda_kernel_backproject3D_bp8<true, 4, true> },  40 },
		{ "hyb32p", { cuda_kernel_backproject3D_bp8<false, 4, true>,  cuda_kernel_backproject3D_bp8<true, 4, true> },  32 },
		{ "hyb24p", { cuda_kernel_backproject3D_bp8<false, 4, true>,  cuda_kernel_backproject3D_bp8<true, 4, true> },  24 },
		{ "hyb16p", { cuda_kernel_backproject3D_bp8<false, 4, true>,  cuda_kernel_backproject3D_bp8<true, 4, true> },  16 },
	};
	const int NVR = sizeof(vars) / sizeof(vars[0]);
	int dev = 0, nsm = 1; cudaGetDevice(&dev); cudaDeviceGetAttribute(&nsm, cudaDevAttrMultiProcessorCount, dev);
	unsigned resident[NVR];
	for (int v = 0; v < NVR; v++)
	{
		const size_t sm = (size_t)vars[v].K * BP8_THREADS * sizeof(float2);
		int bps = 1; cudaOccupancyMaxActiveBlocksPerMultiprocessor(&bps, vars[v].f[0], BP8_THREADS, sm);
		cudaFuncAttributes fa; cudaFuncGetAttributes(&fa, vars[v].f[0]);
		resident[v] = nsm * std::max(1, bps);
		printf("variant %-7s regs %d local %zu B smem %zu+%zu B blocks/SM %d\n", vars[v].name, fa.numRegs, fa.localSizeBytes, fa.sharedSizeBytes, sm, bps);
	}
	std::vector<double> tot(NVR, 0.);
	unsigned long long *chk = nullptr; cudaMalloc(&chk, 2 * sizeof(unsigned long long)); cudaMemset(chk, 0, 2 * sizeof(unsigned long long));
	int *slot = nullptr; cudaMalloc(&slot, (BP8_CAP_PAIRS + 64) * sizeof(int));
	float *vol[3] = {}; size_t NV = 0; float *d = nullptr; size_t dcap = 0; float2 *tab = nullptr; size_t tcap = 0;
	cudaEvent_t e0, e1; cudaEventCreate(&e0); cudaEventCreate(&e1);
	printf("call\tT\tO\tnpxb");
	for (int v = 0; v < NVR; v++) printf("\t%s_ms", vars[v].name);
	printf("\n");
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
		if (T > BP8_CAP_PAIRS) { printf("%s\tskipped (T %u > %d)\n", argv[fi], T, BP8_CAP_PAIRS); continue; }
		const size_t nv = (size_t)mdl_x * mdl_y * mdl_z;
		if (nv > NV) { for (int c = 0; c < 3; c++) { if (vol[c]) cudaFree(vol[c]); cudaMalloc(&vol[c], nv * 4); cudaMemset(vol[c], 0, nv * 4); } NV = nv; }
		if (h.size() > dcap) { if (d) cudaFree(d); dcap = h.size(); cudaMalloc(&d, dcap * 4); }
		if (np * T > tcap) { if (tab) cudaFree(tab); tcap = np * T; cudaMalloc(&tab, tcap * sizeof(float2)); }
		cudaMemcpy(d, h.data(), h.size() * 4, cudaMemcpyHostToDevice);
		float *re = d, *im = d + np, *mis = d + 2 * np, *ctf = d + 3 * np, *tx = d + 4 * np, *ty = tx + T, *w = ty + T, *eu = w + nw;
		i86tab::cuda_kernel_i86_shift_table<0><<<dim3((np + 127) / 128, T), 128>>>(re, im, tx, ty, tab, (unsigned)np, img_x, img_y, 0);
		const unsigned npxb = (np + BP8_THREADS - 1) / BP8_THREADS;
		// check: hybrid column (K = 40) against the table, bitwise (one untimed launch into the scratch volumes)
		cuda_kernel_bp8_topk<<<1, 256>>>(w, T, O, sc[0], 40, slot);
		cuda_kernel_backproject3D_bp8<false, 4, true><<<dim3(npxb, 1), BP8_THREADS, 40 * BP8_THREADS * sizeof(float2)>>>(re, im, tx, ty, w, mis, ctf, T, O, sc[0], sc[1], eu,
			vol[0], vol[1], vol[2], max_r2, sc[2], img_x, img_y, (unsigned)np, mdl_x, mdl_y, initY, initZ, tab, chk, slot, 40);
		std::vector<std::vector<float>> ms(NVR);
		for (int r = 0; r < reps; r++)
			for (int v = 0; v < NVR; v++)
			{
				const size_t sm = (size_t)vars[v].K * BP8_THREADS * sizeof(float2);
				unsigned ny = 1;   // production H13 policy (acc_helper_functions_impl.h) with this variant's occupancy
				if (npxb < resident[v])
				{
					ny = std::min(16u, (4u * resident[v] + npxb - 1) / npxb);
					ny = std::min(ny, (unsigned)std::max(1ul, (unsigned long)O / 8));
				}
				if (ny > O) ny = std::max(1u, O);
				cudaEventRecord(e0);
				if (vars[v].K > 0) cuda_kernel_bp8_topk<<<1, 256>>>(w, T, O, sc[0], vars[v].K, slot);
				vars[v].f[prem]<<<dim3(npxb, ny), BP8_THREADS, sm>>>(re, im, tx, ty, w, mis, ctf, T, O, sc[0], sc[1], eu,
					vol[0], vol[1], vol[2], max_r2, sc[2], img_x, img_y, (unsigned)np, mdl_x, mdl_y, initY, initZ, tab, nullptr,
					vars[v].K > 0 ? slot : nullptr, vars[v].K);
				cudaEventRecord(e1); cudaEventSynchronize(e1);
				float t = 0; cudaEventElapsedTime(&t, e0, e1); ms[v].push_back(t);
			}
		printf("%s\t%u\t%u\t%u", argv[fi], T, O, npxb);
		for (int v = 0; v < NVR; v++)
		{
			std::sort(ms[v].begin(), ms[v].end());
			const double m = ms[v][ms[v].size() / 2];
			tot[v] += m; printf("\t%.4f", m);
		}
		printf("\n");
	}
	printf("sync: %s\n", cudaGetErrorString(cudaDeviceSynchronize()));
	unsigned long long hc[2] = {0, 0}; cudaMemcpy(hc, chk, sizeof(hc), cudaMemcpyDeviceToHost);
	printf("COLUMN_CHECK %s comparisons %llu mismatches %llu\n", hc[0] ? "mismatch" : "ok", hc[1], hc[0]);
	printf("TOTAL_MS");
	for (int v = 0; v < NVR; v++) printf("  %s %.2f (%.3f of tab)", vars[v].name, tot[v], tot[v] / tot[0]);
	printf("\n");
	return 0;
}
