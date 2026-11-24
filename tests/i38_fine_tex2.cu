// Standalone native CUDA regression for the actual fine kernel and projector.
#include <cmath>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include "src/acc/cuda/cuda_kernels/diff2.cuh"

static void check(cudaError_t status)
{
	if (status != cudaSuccess) { std::fprintf(stderr, "%s\n", cudaGetErrorString(status)); std::exit(2); }
}

template<class T> static cudaTextureObject_t texture(const T *data, cudaArray_t &array)
{
	const auto extent = make_cudaExtent(5, 9, 9);
	auto desc = cudaCreateChannelDesc<T>();
	check(cudaMalloc3DArray(&array, &desc, extent));
	cudaMemcpy3DParms copy{};
	copy.srcPtr = make_cudaPitchedPtr(const_cast<T *>(data), 5 * sizeof(T), 5, 9);
	copy.dstArray = array;
	copy.extent = extent;
	copy.kind = cudaMemcpyHostToDevice;
	check(cudaMemcpy3D(&copy));
	cudaResourceDesc res{};
	res.resType = cudaResourceTypeArray;
	res.res.array.array = array;
	cudaTextureDesc td{};
	td.filterMode = cudaFilterModeLinear;
	td.readMode = cudaReadModeElementType;
	for (auto &mode : td.addressMode) mode = cudaAddressModeClamp;
	cudaTextureObject_t result;
	check(cudaCreateTextureObject(&result, &res, &td, nullptr));
	return result;
}

__global__ void projection_edges(AccProjectorKernel p, float2 *out)
{
	const float xcoef[] = {-0.f, 0.f, -1.f, 1.f, 2.f, 2.125f, 2.25f, -2.125f, -2.25f, 0.25f, -0.25f};
	const unsigned i = threadIdx.x;
	// Radius squared is 4; 2.125 still truncates to 4 and 2.25 truncates to 5.
	const float ycoef = i >= 9 ? 0.375f : 0.f;
	const float zcoef = i >= 9 ? -0.125f : 0.f;
	p.project3Dmodel(1, 0, xcoef[i], xcoef[i], ycoef, 0.f, zcoef, 0.f, out[i].x, out[i].y);
	p.project3Dmodel<true>(1, 0, xcoef[i], xcoef[i], ycoef, 0.f, zcoef, 0.f, out[i+11].x, out[i+11].y);
}

int main()
{
	float real[405], imag[405];
	float2 packed[405];
	for (int i = 0; i < 405; ++i)
	{
		real[i] = (i + 1) * 0.03125f;
		imag[i] = (i % 5) < 2 ? 0.f : (i - 255) * 0.015625f;
		packed[i] = make_float2(real[i], imag[i]);
	}
	cudaArray_t arrays[3];
	const auto tr = texture(real, arrays[0]), ti = texture(imag, arrays[1]);
	// 17*18 is a non-aligned two-pass image, also exercises wrapped y.
	AccProjectorKernel p(5,9,9,17,18,1,-4,-4,1.f,2,tr,ti);
	p.mdlCplx = texture(packed, arrays[2]);
	struct Input {
		float2 edges[22];
		float euler[18], re[306], im[306], corr[306], tx[7], ty[7], score[2][9];
		unsigned long rot[9], trans[9], job[2], count[2];
	};
	Input *d;
	check(cudaMallocManaged(&d, sizeof(Input)));
	*d = {};
	projection_edges<<<1,11>>>(p, d->edges);
	check(cudaDeviceSynchronize());
	if (std::memcmp(d->edges, d->edges + 11, 11 * sizeof(float2)) != 0 ||
		std::signbit(d->edges[0].y) || !std::signbit(d->edges[2].y) ||
		!(d->edges[5].x > 0.f) || d->edges[6].x != 0.f ||
		!(d->edges[7].x > 0.f) || std::signbit(d->edges[8].y))
	{
		std::fprintf(stderr, "Projection edge parity/invariants failed\n");
		return 1;
	}
	for (int i = 0; i < 306; ++i)
	{
		d->re[i] = (i % 23 - 11) * 0.125f;
		d->im[i] = (i % 17 - 8) * 0.0625f;
		d->corr[i] = (i % 13 + 1) * 0.03125f;
	}
	for (int i = 0; i < 7; ++i) { d->tx[i] = i * 0.03125f; d->ty[i] = i * -0.125f; }
	const float eulers[] = {1,0,0,0,1,0,0,0,1, -0.48f,0.27f,0,0.36f,0.91f,0,0.55f,-0.22f,0};
	std::memcpy(d->euler, eulers, sizeof(eulers));
	for (int i = 0; i < 9; ++i)
	{
		d->rot[i] = i >= 7;
		d->score[0][i] = d->score[1][i] = 1.25f - i * 0.5f;
	}
	d->job[1] = 7;
	d->count[0] = 7;
	d->count[1] = 2;
	cuda_kernel_diff2_fine<true,false,256,7><<<2,256>>>(d->euler,d->re,d->im,d->tx,d->ty,nullptr,p,d->corr,d->score[0],306,0.3125f,2,7,2,d->rot,d->trans,d->job,d->count);
	cuda_kernel_diff2_fine<true,false,256,7,true><<<2,256>>>(d->euler,d->re,d->im,d->tx,d->ty,nullptr,p,d->corr,d->score[1],306,0.3125f,2,7,2,d->rot,d->trans,d->job,d->count);
	check(cudaDeviceSynchronize());
	if (std::memcmp(d->score[0], d->score[1], sizeof(d->score[0])) != 0 || !(d->score[0][0] > 1.25f))
	{
		std::fprintf(stderr, "Fine score bitwise parity failed\n");
		return 1;
	}
	check(cudaFree(d));
	for (auto t : {tr, ti, p.mdlCplx}) check(cudaDestroyTextureObject(t));
	for (auto a : arrays) check(cudaFreeArray(a));
	std::puts("I38 smoke PASS: 11 complex projection edges and 9 seeded fine scores (bitwise)");
}
