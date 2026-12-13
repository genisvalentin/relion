// BP scatter variants: (0) 1D pixel order (current kernel), (1) 2D 16x8 block tiles (warp = 8x4), (2) 2D tiles +
// warp aggregation of equal voxel indices (__match_any_sync, ordered shuffles), (3) 1D + aggregation.
#include <cstdio>
#include <cstdlib>
#include <cmath>
#include <vector>
#include <cuda_runtime.h>
#define CK(x) do { cudaError_t e = (x); if (e != cudaSuccess) { printf("%s line %d: %s\n", #x, __LINE__, cudaGetErrorString(e)); exit(1);} } while (0)

template <int V>
__global__ void bp(const float *eul, float *re, float *im, float *wt,
                   int img_x, int img_y, int mdl_x, int mdl_y, int mdl_inity, int mdl_initz, int max_r2, int ntx)
{
	const int o = blockIdx.y;
	int x, y; bool valid;
	if (V == 1 || V == 2)
	{
		// block = 16 x 8 pixels, warp w covers rows 4*(w/2).., cols 8*(w%2).. -> 8 x 4 patch
		const int lane = threadIdx.x & 31, w = threadIdx.x >> 5;
		const int bx = blockIdx.x % ntx, by = blockIdx.x / ntx;
		x = bx * 16 + (w & 1) * 8 + (lane & 7);
		y = by * 8 + (w >> 1) * 4 + (lane >> 3);
		valid = x < img_x && y < img_y;
	}
	else
	{
		unsigned pixel = blockIdx.x * blockDim.x + threadIdx.x;
		valid = pixel < (unsigned)(img_x * img_y);
		x = pixel % img_x; y = pixel / img_x;
	}
	if (y > img_y / 2) y -= img_y;
	const float *E = eul + 9 * o;
	float xp = E[0] * x + E[1] * y, yp = E[3] * x + E[4] * y, zp = E[6] * x + E[7] * y;
	if (xp * xp + yp * yp + zp * zp > max_r2) valid = false;
	float real = 1e-3f * x, imag = 1e-3f * y, Fw = 1.f;
	if (xp < 0) { xp = -xp; yp = -yp; zp = -zp; imag = -imag; }
	int x0 = floorf(xp); float fx = xp - x0;
	int y0 = floorf(yp); float fy = yp - y0; y0 -= mdl_inity;
	int z0 = floorf(zp); float fz = zp - z0; z0 -= mdl_initz;
	float mfx = 1 - fx, mfy = 1 - fy, mfz = 1 - fz;
	unsigned mxy = mdl_x * mdl_y;
	unsigned base = z0 * mxy + y0 * mdl_x + x0;
	const unsigned off[8] = {0u, 1u, (unsigned)mdl_x, (unsigned)mdl_x + 1, mxy, mxy + 1, mxy + mdl_x, mxy + mdl_x + 1};
	float dd[8] = { mfz*mfy*mfx, mfz*mfy*fx, mfz*fy*mfx, mfz*fy*fx, fz*mfy*mfx, fz*mfy*fx, fz*fy*mfx, fz*fy*fx };
	if (V == 0 || V == 1)
	{
		if (!valid) return;
#pragma unroll
		for (int k = 0; k < 8; k++)
		{
			unsigned i = base + off[k];
			atomicAdd(&re[i], dd[k] * real); atomicAdd(&im[i], dd[k] * imag); atomicAdd(&wt[i], dd[k] * Fw);
		}
		return;
	}
	// aggregation: all lanes stay; invalid lanes use a unique dummy key
	const int lane = threadIdx.x & 31;
	const unsigned full = 0xffffffffu;
#pragma unroll
	for (int k = 0; k < 8; k++)
	{
		unsigned key = valid ? base + off[k] : 0xffffffffu - lane;
		float vr = valid ? dd[k] * real : 0.f, vi = valid ? dd[k] * imag : 0.f, vw = valid ? dd[k] * Fw : 0.f;
		unsigned m = __match_any_sync(full, key);
		int leader = __ffs(m) - 1;
		float sr = 0.f, si = 0.f, sw = 0.f;
		unsigned mm = m;
		while (mm)
		{
			int l = __ffs(mm) - 1;
			sr += __shfl_sync(m, vr, l); si += __shfl_sync(m, vi, l); sw += __shfl_sync(m, vw, l);
			mm &= mm - 1;
		}
		if (valid && lane == leader) { atomicAdd(&re[key], sr); atomicAdd(&im[key], si); atomicAdd(&wt[key], sw); }
	}
}

int main()
{
	const int box = 360, img_x = box / 2 + 1, img_y = box, mdl_x = box / 2 + 1, mdl_y = box + 1, mdl_z = box + 1;
	const int mdl_inity = -box / 2, mdl_initz = -box / 2, max_r2 = (box / 2) * (box / 2);
	const size_t nvox = (size_t)mdl_x * mdl_y * mdl_z;
	float *re, *im, *wt;
	CK(cudaMalloc(&re, nvox * 4)); CK(cudaMalloc(&im, nvox * 4)); CK(cudaMalloc(&wt, nvox * 4));
	const int nparts = 200, no = 8;
	std::vector<float> h(9 * no * nparts);
	srand(1);
	for (int p = 0; p < nparts; p++)
	{
		double rot = rand() / (double)RAND_MAX * 2 * M_PI, tilt = acos(2 * rand() / (double)RAND_MAX - 1), psi = rand() / (double)RAND_MAX * 2 * M_PI;
		for (int o = 0; o < no; o++)
		{
			double a = rot + 0.004 * (o % 5), b = tilt + 0.004 * (o / 5), g = psi;
			double ca = cos(a), sa = sin(a), cb = cos(b), sb = sin(b), cg = cos(g), sg = sin(g);
			double cc = cb * ca, cs = cb * sa;
			double A[9] = { cg*cc - sg*sa, cg*cs + sg*ca, -cg*sb, -sg*cc - cg*sa, -sg*cs + cg*ca, sg*sb, sb*ca, sb*sa, cb };
			float *E = &h[9 * (p * no + o)];
			E[0] = A[0]; E[1] = A[3]; E[2] = A[6]; E[3] = A[1]; E[4] = A[4]; E[5] = A[7]; E[6] = A[2]; E[7] = A[5]; E[8] = A[8];
		}
	}
	float *d_e; CK(cudaMalloc(&d_e, h.size() * 4)); CK(cudaMemcpy(d_e, h.data(), h.size() * 4, cudaMemcpyHostToDevice));
	const int ntx = (img_x + 15) / 16, nty = (img_y + 7) / 8;
	cudaEvent_t a, b; cudaEventCreate(&a); cudaEventCreate(&b);
	std::vector<float> ref;
	for (int v : {0, 1, 2, 3})
	{
		for (int rep = 0; rep < 2; rep++)
		{
			CK(cudaMemset(re, 0, nvox * 4)); CK(cudaMemset(im, 0, nvox * 4)); CK(cudaMemset(wt, 0, nvox * 4));
			cudaEventRecord(a);
			for (int p = 0; p < nparts; p++)
			{
				const float *E = d_e + 9 * p * no;
				dim3 g1((img_x * img_y + 127) / 128, no), g2(ntx * nty, no);
				if (v == 0) bp<0><<<g1, 128>>>(E, re, im, wt, img_x, img_y, mdl_x, mdl_y, mdl_inity, mdl_initz, max_r2, ntx);
				if (v == 1) bp<1><<<g2, 128>>>(E, re, im, wt, img_x, img_y, mdl_x, mdl_y, mdl_inity, mdl_initz, max_r2, ntx);
				if (v == 2) bp<2><<<g2, 128>>>(E, re, im, wt, img_x, img_y, mdl_x, mdl_y, mdl_inity, mdl_initz, max_r2, ntx);
				if (v == 3) bp<3><<<g1, 128>>>(E, re, im, wt, img_x, img_y, mdl_x, mdl_y, mdl_inity, mdl_initz, max_r2, ntx);
			}
			cudaEventRecord(b); CK(cudaEventSynchronize(b));
			float ms; cudaEventElapsedTime(&ms, a, b);
			if (rep)
			{
				// checksum of the weight volume (sum), to check all variants deposit the same total
				std::vector<float> w(nvox); CK(cudaMemcpy(w.data(), wt, nvox * 4, cudaMemcpyDeviceToHost));
				double s = 0, s2 = 0; for (size_t i = 0; i < nvox; i++) { s += w[i]; s2 += (double)w[i] * w[i]; }
				printf("variant %d: %.1f us per particle (8 orientations)  sum(w)=%.6e sum(w^2)=%.6e\n", v, 1000. * ms / nparts, s, s2);
			}
		}
	}
	return 0;
}
