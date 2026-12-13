// Microbenchmark: 3D back-projection scatter (24 float atomics per pixel) into separate re/im/w arrays
// vs an interleaved layout (stride 3 or 4 floats per voxel). Box 360, pad 1: model 181 x 361 x 361 (half x).
#include <cstdio>
#include <cstdlib>
#include <cmath>
#include <vector>
#include <cuda_runtime.h>
#define CK(x) do { cudaError_t e = (x); if (e != cudaSuccess) { printf("%s line %d: %s\n", #x, __LINE__, cudaGetErrorString(e)); exit(1);} } while (0)

template <int S>   // S = 0: separate arrays; S = 3/4: interleaved stride
__global__ void bp(const float *eul, int norient, float *re, float *im, float *wt, float *inter,
                   int img_x, int img_y, int mdl_x, int mdl_y, int mdl_inity, int mdl_initz, int max_r2)
{
	int o = blockIdx.y;
	unsigned pixel = blockIdx.x * blockDim.x + threadIdx.x;
	if (pixel >= (unsigned)(img_x * img_y)) return;
	int x = pixel % img_x, y = pixel / img_x;
	if (y > img_y / 2) y -= img_y;
	const float *E = eul + 9 * o;
	float xp = E[0] * x + E[1] * y, yp = E[3] * x + E[4] * y, zp = E[6] * x + E[7] * y;
	if (xp * xp + yp * yp + zp * zp > max_r2) return;
	float real = 1e-3f * x, imag = 1e-3f * y, Fw = 1.f;
	if (xp < 0) { xp = -xp; yp = -yp; zp = -zp; imag = -imag; }
	int x0 = floorf(xp); float fx = xp - x0;
	int y0 = floorf(yp); float fy = yp - y0; y0 -= mdl_inity;
	int z0 = floorf(zp); float fz = zp - z0; z0 -= mdl_initz;
	float mfx = 1 - fx, mfy = 1 - fy, mfz = 1 - fz;
	unsigned mxy = mdl_x * mdl_y;
	unsigned idx[8] = { z0 * mxy + y0 * mdl_x + x0, 0, 0, 0, 0, 0, 0, 0 };
	idx[1] = idx[0] + 1; idx[2] = idx[0] + mdl_x; idx[3] = idx[2] + 1;
	idx[4] = idx[0] + mxy; idx[5] = idx[4] + 1; idx[6] = idx[4] + mdl_x; idx[7] = idx[6] + 1;
	float dd[8] = { mfz*mfy*mfx, mfz*mfy*fx, mfz*fy*mfx, mfz*fy*fx, fz*mfy*mfx, fz*mfy*fx, fz*fy*mfx, fz*fy*fx };
#pragma unroll
	for (int k = 0; k < 8; k++)
	{
		if (S == 0) { atomicAdd(&re[idx[k]], dd[k] * real); atomicAdd(&im[idx[k]], dd[k] * imag); atomicAdd(&wt[idx[k]], dd[k] * Fw); }
		else { float *p = inter + (size_t)S * idx[k]; atomicAdd(p, dd[k] * real); atomicAdd(p + 1, dd[k] * imag); atomicAdd(p + 2, dd[k] * Fw); }
	}
}

int main(int argc, char **argv)
{
	const int box = 360, img_x = box / 2 + 1, img_y = box, mdl_x = box / 2 + 1, mdl_y = box + 1, mdl_z = box + 1;
	const int mdl_inity = -box / 2, mdl_initz = -box / 2, max_r2 = (box / 2) * (box / 2);
	const size_t nvox = (size_t)mdl_x * mdl_y * mdl_z;
	float *re, *im, *wt, *inter;
	CK(cudaMalloc(&re, nvox * 4)); CK(cudaMalloc(&im, nvox * 4)); CK(cudaMalloc(&wt, nvox * 4)); CK(cudaMalloc(&inter, nvox * 16));
	CK(cudaMemset(re, 0, nvox * 4)); CK(cudaMemset(im, 0, nvox * 4)); CK(cudaMemset(wt, 0, nvox * 4)); CK(cudaMemset(inter, 0, nvox * 16));
	const int nparts = 200;
	int norients[] = {8, 24, 40};
	srand(1);
	for (int no : norients)
	{
		std::vector<float> h(9 * no * nparts);
		for (int p = 0; p < nparts; p++)
		{
			double rot = rand() / (double)RAND_MAX * 2 * M_PI, tilt = acos(2 * rand() / (double)RAND_MAX - 1), psi = rand() / (double)RAND_MAX * 2 * M_PI;
			for (int o = 0; o < no; o++)
			{
				double a = rot + 0.004 * (o % 5), b = tilt + 0.004 * (o / 5 % 5), g = psi + 0.004 * (o / 25);
				double ca = cos(a), sa = sin(a), cb = cos(b), sb = sin(b), cg = cos(g), sg = sin(g);
				double cc = cb * ca, cs = cb * sa;
				double A[9] = { cg*cc - sg*sa, cg*cs + sg*ca, -cg*sb, -sg*cc - cg*sa, -sg*cs + cg*ca, sg*sb, sb*ca, sb*sa, cb };
				// back-projection uses the transpose (columns): x' = A^T [x y 0]
				float *E = &h[9 * (p * no + o)];
				E[0] = A[0]; E[1] = A[3]; E[2] = A[6]; E[3] = A[1]; E[4] = A[4]; E[5] = A[7]; E[6] = A[2]; E[7] = A[5]; E[8] = A[8];
			}
		}
		float *d_e; CK(cudaMalloc(&d_e, h.size() * 4)); CK(cudaMemcpy(d_e, h.data(), h.size() * 4, cudaMemcpyHostToDevice));
		dim3 grid((img_x * img_y + 127) / 128, no);
		cudaEvent_t a, b; cudaEventCreate(&a); cudaEventCreate(&b);
		for (int mode : {0, 3, 4})
		{
			for (int rep = 0; rep < 2; rep++)
			{
				cudaEventRecord(a);
				for (int p = 0; p < nparts; p++)
				{
					const float *E = d_e + 9 * p * no;
					if (mode == 0) bp<0><<<grid, 128>>>(E, no, re, im, wt, inter, img_x, img_y, mdl_x, mdl_y, mdl_inity, mdl_initz, max_r2);
					if (mode == 3) bp<3><<<grid, 128>>>(E, no, re, im, wt, inter, img_x, img_y, mdl_x, mdl_y, mdl_inity, mdl_initz, max_r2);
					if (mode == 4) bp<4><<<grid, 128>>>(E, no, re, im, wt, inter, img_x, img_y, mdl_x, mdl_y, mdl_inity, mdl_initz, max_r2);
				}
				cudaEventRecord(b); CK(cudaEventSynchronize(b));
				float ms; cudaEventElapsedTime(&ms, a, b);
				if (rep) printf("norient %2d layout %s: %.1f us per particle\n", no, mode == 0 ? "separate " : (mode == 3 ? "stride-3 " : "stride-4 "), 1000. * ms / nparts);
			}
		}
		cudaFree(d_e);
	}
	return 0;
}
