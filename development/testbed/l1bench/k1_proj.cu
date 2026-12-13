// K1 microbenchmark: throughput of the coarse-pass 3D->2D trilinear texture projection on sm_89.
// Geometry from the G3 regime (box 256 @1.244A, 12A, pad 1): model 39x77x77, image 31x60, maxR 30, P=1860,
// O = 768 directions x 48 psi = 36864 (psi fastest, like RELION). Values are random (perf only).
#include <cstdio>
#include <cstdlib>
#include <cmath>
#include <vector>
#include <cuda_runtime.h>
#define CK(x) do { cudaError_t ce_ = (x); if (ce_ != cudaSuccess) { printf("CUDA %s @%d\n", cudaGetErrorString(ce_), __LINE__); exit(1);} } while(0)

struct Geo { int mdlX, mdlY, mdlZ, initY, initZ, imgX, imgY, maxR, maxR2; float pad; };

__device__ __forceinline__ void proj2(cudaTextureObject_t tr, cudaTextureObject_t ti, const Geo &g, int x, int y,
		const float *e, float &re, float &im)
{
	float xp = (e[0] * x + e[1] * y) * g.pad;
	float yp = (e[2] * x + e[3] * y) * g.pad;
	float zp = (e[4] * x + e[5] * y) * g.pad;
	int r2 = xp*xp + yp*yp + zp*zp;
	re = 0.f; im = 0.f;
	if (r2 <= g.maxR2)
	{
		float s = xp < 0 ? -1.f : 1.f;
		xp *= s; yp *= s; zp *= s;
		yp -= g.initY; zp -= g.initZ;
		re = tex3D<float>(tr, xp + 0.5f, yp + 0.5f, zp + 0.5f);
		im = s * tex3D<float>(ti, xp + 0.5f, yp + 0.5f, zp + 0.5f);
	}
}
__device__ __forceinline__ void proj1(cudaTextureObject_t tc, const Geo &g, int x, int y, const float *e, float &re, float &im)
{
	float xp = (e[0] * x + e[1] * y) * g.pad;
	float yp = (e[2] * x + e[3] * y) * g.pad;
	float zp = (e[4] * x + e[5] * y) * g.pad;
	int r2 = xp*xp + yp*yp + zp*zp;
	re = 0.f; im = 0.f;
	if (r2 <= g.maxR2)
	{
		float s = xp < 0 ? -1.f : 1.f;
		xp *= s; yp *= s; zp *= s;
		yp -= g.initY; zp -= g.initZ;
		float2 v = tex3D<float2>(tc, xp + 0.5f, yp + 0.5f, zp + 0.5f);
		re = v.x; im = s * v.y;
	}
}

// MAP 0: warp = 8 pixels x 4 orientations; MAP 1: warp = 32 pixels x 1 orientation; MAP 2: warp = 32 orientations x 1 pixel
template<int OB, int NT, int PC, int MAP, bool CPLX>
__global__ void __launch_bounds__(NT) kproj(const float *eul, cudaTextureObject_t tr, cudaTextureObject_t ti, cudaTextureObject_t tc,
		Geo g, int O, int P, float *out)
{
	__shared__ float s_e[OB * 6];
	__shared__ float2 s_ref[PC * (OB + 4)];
	int o0 = blockIdx.x * OB;
	for (int i = threadIdx.x; i < OB * 6; i += NT) s_e[i] = (o0 + i / 6 < O) ? eul[(o0 + i / 6) * 6 + i % 6] : 0.f;
	float acc = 0.f;
	for (int pc = 0; pc < P; pc += PC)
	{
		__syncthreads();
#pragma unroll 4
		for (int i = threadIdx.x; i < OB * PC; i += NT)
		{
			int pl, ol;
			if (MAP == 0) { int wg = i >> 5, lane = i & 31; pl = (wg % (PC / 8)) * 8 + (lane & 7); ol = (wg / (PC / 8)) * 4 + (lane >> 3); }
			else if (MAP == 1) { pl = i % PC; ol = i / PC; }
			else { ol = i % OB; pl = i / OB; }
			int p = pc + pl;
			float re = 0.f, im = 0.f;
			if (p < P && o0 + ol < O)
			{
				int x = p % g.imgX, y = p / g.imgX;
				if (y > g.maxR) y -= g.imgY;
				if (CPLX) proj1(tc, g, x, y, &s_e[ol * 6], re, im);
				else proj2(tr, ti, g, x, y, &s_e[ol * 6], re, im);
			}
			s_ref[pl * (OB + 4) + ol] = make_float2(re, im);
		}
		__syncthreads();
		for (int i = threadIdx.x; i < OB * PC; i += NT) { float2 v = s_ref[i % PC * (OB + 4) + i / PC]; acc += v.x * 0.5f + v.y; }
	}
	if (acc == 12345.f) out[0] = acc;
}

// original-kernel-like mapping: block 128 threads, 16 orientations, thread -> pixel tid/4, orientations tid%4 + 4k
template<bool CPLX>
__global__ void __launch_bounds__(128) korig(const float *eul, cudaTextureObject_t tr, cudaTextureObject_t ti, cudaTextureObject_t tc, Geo g, int O, int P, float *out)
{
	__shared__ float s_e[16 * 6];
	__shared__ float s_r[32 * 16], s_i[32 * 16];
	int tid = threadIdx.x;
	if (tid < 96) s_e[tid] = eul[blockIdx.x * 96 + tid];
	float acc = 0.f;
	for (int pc = 0; pc < P; pc += 32)
	{
		__syncthreads();
		int p = pc + tid / 4;
		if (p < P)
		{
			int x = p % g.imgX, y = p / g.imgX;
			if (y > g.maxR) y -= g.imgY;
			for (int i = tid % 4; i < 16; i += 4)
			{
				float re, im;
				if (CPLX) proj1(tc, g, x, y, &s_e[i * 6], re, im); else proj2(tr, ti, g, x, y, &s_e[i * 6], re, im);
				s_r[16 * (tid / 4) + i] = re; s_i[16 * (tid / 4) + i] = im;
			}
		}
		__syncthreads();
		for (int i = tid; i < 512; i += 128) acc += s_r[i] + s_i[i] * 0.5f;
	}
	if (acc == 12345.f) out[0] = acc;
}

__global__ void kbitcheck(const float *eul, cudaTextureObject_t tr, cudaTextureObject_t ti, cudaTextureObject_t tc, Geo g, int O, int P, unsigned long long *nbad)
{
	long i = blockIdx.x * (long)blockDim.x + threadIdx.x;
	if (i >= (long)O * P) return;
	int o = i / P, p = i % P;
	int x = p % g.imgX, y = p / g.imgX; if (y > g.maxR) y -= g.imgY;
	float r1, i1, r2, i2;
	proj2(tr, ti, g, x, y, &eul[o * 6], r1, i1);
	proj1(tc, g, x, y, &eul[o * 6], r2, i2);
	if (__float_as_int(r1) != __float_as_int(r2) || __float_as_int(i1) != __float_as_int(i2)) atomicAdd(nbad, 1ull);
}
static void euler2mat(double rot, double tilt, double psi, double *A)
{   // RELION Euler_angles2matrix (ZYZ)
	double ca = cos(rot), sa = sin(rot), cb = cos(tilt), sb = sin(tilt), cg = cos(psi), sg = sin(psi);
	double cc = cb * ca, cs = cb * sa, sc = sb * ca, ss = sb * sa;
	A[0] = cg * cc - sg * sa; A[1] = cg * cs + sg * ca; A[2] = -cg * sb;
	A[3] = -sg * cc - cg * sa; A[4] = -sg * cs + cg * ca; A[5] = sg * sb;
	A[6] = sc; A[7] = ss; A[8] = cb;
}

int main(int argc, char **argv)
{
	Geo g{39, 77, 77, -38, -38, 31, 60, 30, 900, 1.f};
	int ndir = 768, npsi = 48, O = ndir * npsi, P = 1860;
	if (argc > 1) { // local-search like geometry: L5 values passed as args
		g.mdlX = atoi(argv[1]); g.mdlY = g.mdlZ = 2 * (g.mdlX - 1) + 1; g.initY = g.initZ = -(g.mdlX - 1);
		g.imgX = atoi(argv[2]); g.imgY = 2 * (g.imgX - 1); g.maxR = g.imgX - 1; g.maxR2 = g.maxR * g.maxR; P = g.imgX * g.imgY;
	}
	// eulers: Fibonacci-spiral directions (spatially sequential like HEALPix ring order), psi fastest
	std::vector<float> e(O * 6);
	for (int d = 0; d < ndir; d++)
	{
		double z = 1 - (d + 0.5) * 2.0 / ndir, tilt = acos(z), rot = fmod(d * 2.399963229728653, 2 * M_PI);
		for (int k = 0; k < npsi; k++)
		{
			double A[9]; euler2mat(rot, tilt, k * 2 * M_PI / npsi, A);
			// kernel uses e0,e1,e3,e4,e6,e7 of the matrix passed (RELION passes the transposed matrix for the projector)
			double B[9] = {A[0], A[3], A[6], A[1], A[4], A[7], A[2], A[5], A[8]};
			float *q = &e[(d * npsi + k) * 6];
			q[0] = B[0]; q[1] = B[1]; q[2] = B[3]; q[3] = B[4]; q[4] = B[6]; q[5] = B[7];
		}
	}
	float *d_e, *d_out; CK(cudaMalloc(&d_e, e.size() * 4)); CK(cudaMalloc(&d_out, 4));
	CK(cudaMemcpy(d_e, e.data(), e.size() * 4, cudaMemcpyHostToDevice));
	size_t nv = (size_t)g.mdlX * g.mdlY * g.mdlZ;
	std::vector<float> vr(nv), vi(nv); std::vector<float2> vc(nv);
	for (size_t i = 0; i < nv; i++) { vr[i] = rand() / (float)RAND_MAX; vi[i] = rand() / (float)RAND_MAX; vc[i] = make_float2(vr[i], vi[i]); }
	cudaExtent ext = make_cudaExtent(g.mdlX, g.mdlY, g.mdlZ);
	auto mk = [&](void *host, cudaChannelFormatDesc desc, size_t esz) {
		cudaArray_t arr; CK(cudaMalloc3DArray(&arr, &desc, ext));
		cudaMemcpy3DParms cp = {0}; cp.srcPtr = make_cudaPitchedPtr(host, g.mdlX * esz, g.mdlX, g.mdlY); cp.dstArray = arr; cp.extent = ext; cp.kind = cudaMemcpyHostToDevice;
		CK(cudaMemcpy3D(&cp));
		cudaResourceDesc rd; memset(&rd, 0, sizeof(rd)); rd.resType = cudaResourceTypeArray; rd.res.array.array = arr;
		cudaTextureDesc td; memset(&td, 0, sizeof(td)); td.filterMode = cudaFilterModeLinear; td.readMode = cudaReadModeElementType; td.normalizedCoords = 0;
		for (int n = 0; n < 3; n++) td.addressMode[n] = cudaAddressModeClamp;
		cudaTextureObject_t t; CK(cudaCreateTextureObject(&t, &rd, &td, NULL)); return t; };
	cudaTextureObject_t tr = mk(vr.data(), cudaCreateChannelDesc<float>(), 4), ti = mk(vi.data(), cudaCreateChannelDesc<float>(), 4),
		tc = mk(vc.data(), cudaCreateChannelDesc<float2>(), 8);
	cudaEvent_t a, b; cudaEventCreate(&a); cudaEventCreate(&b);
	auto timeit = [&](const char *name, auto launch) {
		launch(); CK(cudaDeviceSynchronize());
		cudaEventRecord(a); for (int r = 0; r < 10; r++) launch(); cudaEventRecord(b); CK(cudaEventSynchronize(b));
		float ms; cudaEventElapsedTime(&ms, a, b); ms /= 10;
		printf("%-40s %7.3f ms  %6.2f Gproj/s\n", name, ms, (double)O * P / ms / 1e6);
	};
	printf("O=%d P=%d model %dx%dx%d\n", O, P, g.mdlX, g.mdlY, g.mdlZ);
	{ unsigned long long *d_bad, bad = 0; CK(cudaMalloc(&d_bad, 8)); CK(cudaMemset(d_bad, 0, 8));
	  long n = (long)O * P; kbitcheck<<<(n + 255) / 256, 256>>>(d_e, tr, ti, tc, g, O, P, d_bad); CK(cudaMemcpy(&bad, d_bad, 8, cudaMemcpyDeviceToHost));
	  printf("bitwise mismatches float2-vs-2xfloat: %llu of %ld\n", bad, n); if (getenv("ONLYCHECK")) return 0; }
	timeit("orig-like 2xfloat", [&]{ korig<false><<<O / 16, 128>>>(d_e, tr, ti, tc, g, O, P, d_out); });
	timeit("orig-like float2", [&]{ korig<true><<<O / 16, 128>>>(d_e, tr, ti, tc, g, O, P, d_out); });
#define T(OB, NT, PC, MAP, C) timeit(#OB " " #NT " " #PC " map" #MAP " cplx" #C, [&]{ kproj<OB, NT, PC, MAP, C><<<(O + OB - 1) / OB, NT>>>(d_e, tr, ti, tc, g, O, P, d_out); });
	T(48, 768, 64, 0, false) T(48, 768, 64, 0, true)
	T(48, 768, 32, 0, false) T(48, 768, 32, 0, true)
	T(48, 1024, 64, 0, false) T(48, 1024, 64, 0, true)
	T(48, 512, 64, 0, false) T(48, 512, 64, 0, true)
	T(32, 768, 64, 0, false) T(32, 768, 64, 0, true)
	T(24, 768, 64, 0, false) T(24, 768, 64, 0, true)
	T(96, 768, 32, 0, false) T(96, 768, 32, 0, true)
	T(96, 1024, 32, 0, false) T(96, 1024, 32, 0, true)
	T(16, 512, 128, 0, false) T(16, 512, 128, 0, true)
	if (getenv("CARVE")) {
		int cv = atoi(getenv("CARVE"));
		cudaFuncSetAttribute(kproj<48, 768, 64, 0, false>, cudaFuncAttributePreferredSharedMemoryCarveout, cv);
		cudaFuncSetAttribute(kproj<48, 768, 64, 0, true>, cudaFuncAttributePreferredSharedMemoryCarveout, cv);
		cudaFuncSetAttribute(kproj<48, 512, 64, 0, false>, cudaFuncAttributePreferredSharedMemoryCarveout, cv);
		cudaFuncSetAttribute(kproj<48, 512, 64, 0, true>, cudaFuncAttributePreferredSharedMemoryCarveout, cv);
		printf("carveout %d\n", cv);
		T(48, 768, 64, 0, false) T(48, 768, 64, 0, true)
		T(48, 512, 64, 0, false) T(48, 512, 64, 0, true)
	}
	return 0;
}
