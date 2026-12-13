// H12 BP8 bench: replay captured back-projection calls (RELION_BP8_DUMP files) through cuda_kernel_backproject3D_bp8
// of the worktree it is compiled against, for several orientation splits (gridDim.y), timing each configuration in
// isolation with CUDA events (median of REPS launches, volumes re-zeroed outside the timed region).
// Usage: bp8_bench REPS NY1,NY2,... DUMP...
#include "src/acc/acc_ptr.h"
#include "src/acc/acc_projector.h"
#include "src/acc/acc_projectorkernel_impl.h"
#include "src/acc/cuda/cuda_kernels/BP.cuh"
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <vector>
#include <algorithm>
#include <string>

int main(int argc, char **argv)
{
	if (argc < 4) { fprintf(stderr, "usage: bp8_bench REPS NY1,NY2,... DUMP...\n"); return 1; }
	const int reps = atoi(argv[1]);
	std::vector<int> nys;
	{ std::string s(argv[2]); size_t p = 0; while (p < s.size()) { size_t q = s.find(',', p); if (q == std::string::npos) q = s.size(); nys.push_back(atoi(s.substr(p, q - p).c_str())); p = q + 1; } }
	cudaEvent_t e0, e1; cudaEventCreate(&e0); cudaEventCreate(&e1);
	for (int a = 3; a < argc; a++)
	{
		FILE *f = fopen(argv[a], "rb");
		long hd[12]; float sc[3];
		if (!f || fread(hd, sizeof(long), 12, f) != 12 || fread(sc, 4, 3, f) != 3) { fprintf(stderr, "bad dump %s\n", argv[a]); return 2; }
		const unsigned img_x = hd[0], img_y = hd[1], T = hd[2], O = hd[3]; const int max_r2 = hd[4];
		const unsigned mdl_x = hd[5], mdl_y = hd[6], mdl_z = hd[7]; const int initY = hd[8], initZ = hd[9]; const bool prem = hd[10];
		const size_t np = (size_t)img_x * img_y, nw = (size_t)O * T, NV = (size_t)mdl_x * mdl_y * mdl_z;
		std::vector<float> h(np * 4 + 2 * T + nw + 9 * O);
		if (fread(h.data(), 4, h.size(), f) != h.size()) return 3;
		fclose(f);
		size_t nsig = 0, osig = 0;
		for (unsigned o = 0; o < O; o++) { bool any = false; for (unsigned t = 0; t < T; t++) if (h[np * 4 + 2 * T + o * T + t] >= sc[0]) { nsig++; any = true; } osig += any; }
		float *d; cudaMalloc(&d, h.size() * 4); cudaMemcpy(d, h.data(), h.size() * 4, cudaMemcpyHostToDevice);
		float *re = d, *im = d + np, *mis = d + 2 * np, *ctf = d + 3 * np, *tx = d + 4 * np, *ty = tx + T, *w = ty + T, *eu = w + nw;
		float *v[3];
		for (int c = 0; c < 3; c++) cudaMalloc(&v[c], NV * 4);
		printf("%s img %ux%u T %u O %u live %zu pairs %zu npxb %zu |", argv[a], img_x, img_y, T, O, osig, nsig, (np + BP8_THREADS - 1) / BP8_THREADS);
		for (int ny : nys)
		{
			std::vector<float> ms;
			for (int r = 0; r < reps; r++)
			{
				for (int c = 0; c < 3; c++) cudaMemset(v[c], 0, NV * 4);
				const dim3 grid((np + BP8_THREADS - 1) / BP8_THREADS, std::min<unsigned>(ny, O));
				cudaEventRecord(e0);
				if (prem) cuda_kernel_backproject3D_bp8<true><<<grid, BP8_THREADS>>>(re, im, tx, ty, w, mis, ctf, T, O, sc[0], sc[1], eu,
					v[0], v[1], v[2], max_r2, sc[2], img_x, img_y, np, mdl_x, mdl_y, initY, initZ);
				else cuda_kernel_backproject3D_bp8<false><<<grid, BP8_THREADS>>>(re, im, tx, ty, w, mis, ctf, T, O, sc[0], sc[1], eu,
					v[0], v[1], v[2], max_r2, sc[2], img_x, img_y, np, mdl_x, mdl_y, initY, initZ);
				cudaEventRecord(e1); cudaEventSynchronize(e1);
				float t; cudaEventElapsedTime(&t, e0, e1); ms.push_back(t);
			}
			std::sort(ms.begin(), ms.end());
			printf(" ny%d %.1f us", ny, 1000.f * ms[ms.size() / 2]);
		}
		printf("  (%s)\n", cudaGetErrorString(cudaDeviceSynchronize()));
		for (int c = 0; c < 3; c++) cudaFree(v[c]);
		cudaFree(d);
	}
	return 0;
}
