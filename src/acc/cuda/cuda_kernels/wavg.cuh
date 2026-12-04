#ifndef CUDA_WAVG_KERNEL_CUH_
#define CUDA_WAVG_KERNEL_CUH_

#include <cuda_runtime.h>
#include <vector>
#include <iostream>
#include <fstream>
#include "src/acc/acc_projector.h"
#include "src/acc/acc_projectorkernel_impl.h"
#include "src/acc/cuda/cuda_settings.h"
#include "src/acc/cuda/cuda_kernels/cuda_device_utils.cuh"
#include "src/acc/acc_kernel_impl_select.h"

template<bool REFCTF, bool REF3D, bool DATA3D, int block_sz>
__global__ void cuda_kernel_wavg(
		XFLOAT *g_eulers,
		AccProjectorKernel projector,
		unsigned image_size,
		unsigned long orientation_num,
		XFLOAT *g_img_real,
		XFLOAT *g_img_imag,
		XFLOAT *g_trans_x,
		XFLOAT *g_trans_y,
		XFLOAT *g_trans_z,
		XFLOAT* g_weights,
		XFLOAT* g_ctfs,
		XFLOAT *g_wdiff2s_parts,
		XFLOAT *g_wdiff2s_AA,
		XFLOAT *g_wdiff2s_XA,
		unsigned long translation_num,
		XFLOAT weight_norm,
		XFLOAT significant_weight,
		XFLOAT part_scale)
{
	XFLOAT ref_real, ref_imag, img_real, img_imag, trans_real, trans_imag;

	int bid = blockIdx.x; //block ID
	int tid = threadIdx.x;

	extern __shared__ XFLOAT buffer[];

	unsigned pass_num(ceilfracf(image_size,block_sz)),pixel;
	XFLOAT * s_wdiff2s_parts	= &buffer[0];
	XFLOAT * s_sumXA			= &buffer[block_sz];
	XFLOAT * s_sumA2			= &buffer[2*block_sz];
	XFLOAT * s_eulers           = &buffer[3*block_sz];

	if (tid < 9)
		s_eulers[tid] = g_eulers[bid*9+tid];
	__syncthreads();

	for (unsigned pass = 0; pass < pass_num; pass++) // finish a reference proj in each block
	{
		s_wdiff2s_parts[tid] = 0.0f;
		s_sumXA[tid] = 0.0f;
		s_sumA2[tid] = 0.0f;

		pixel = pass * block_sz + tid;

		if(pixel<image_size)
		{
			int x,y,z,xy;
			if(DATA3D)
			{
				z =  floorfracf(pixel, projector.imgX*projector.imgY);
				xy = pixel % (projector.imgX*projector.imgY);
				x =             xy  % projector.imgX;
				y = floorfracf( xy,   projector.imgX);
				if (z > projector.maxR)
				{
					if (z >= projector.imgZ - projector.maxR)
						z = z - projector.imgZ;
					else
						x = projector.maxR;
				}
			}
			else
			{
				x =             pixel % projector.imgX;
				y = floorfracf( pixel , projector.imgX);
			}
			if (y > projector.maxR)
			{
				if (y >= projector.imgY - projector.maxR)
					y = y - projector.imgY;
				else
					x = projector.maxR;
			}

			if(DATA3D)
				projector.project3Dmodel(
					x,y,z,
					s_eulers[0], s_eulers[1], s_eulers[2],
					s_eulers[3], s_eulers[4], s_eulers[5],
					s_eulers[6], s_eulers[7], s_eulers[8],
					ref_real, ref_imag);
			else if(REF3D)
				projector.project3Dmodel(
					x,y,
					s_eulers[0], s_eulers[1],
					s_eulers[3], s_eulers[4],
					s_eulers[6], s_eulers[7],
					ref_real, ref_imag);
			else
				projector.project2Dmodel(
						x,y,
					s_eulers[0], s_eulers[1],
					s_eulers[3], s_eulers[4],
					ref_real, ref_imag);

			if (REFCTF)
			{
				ref_real *= __ldg(&g_ctfs[pixel]);
				ref_imag *= __ldg(&g_ctfs[pixel]);
			}
			else
			{
				ref_real *= part_scale;
				ref_imag *= part_scale;
			}

			img_real = __ldg(&g_img_real[pixel]);
			img_imag = __ldg(&g_img_imag[pixel]);

			for (unsigned long itrans = 0; itrans < translation_num; itrans++)
			{
				XFLOAT weight = __ldg(&g_weights[bid * translation_num + itrans]);

				if (weight >= significant_weight)
				{
					weight /= weight_norm;

					if(DATA3D)
						translatePixel(x, y, z, g_trans_x[itrans], g_trans_y[itrans], g_trans_z[itrans], img_real, img_imag, trans_real, trans_imag);
					else
						translatePixel(x, y,    g_trans_x[itrans], g_trans_y[itrans],                    img_real, img_imag, trans_real, trans_imag);

					XFLOAT diff_real = ref_real - trans_real;
					XFLOAT diff_imag = ref_imag - trans_imag;

					s_wdiff2s_parts[tid] += weight * (diff_real*diff_real + diff_imag*diff_imag);

					s_sumXA[tid] +=  weight * ( ref_real * trans_real + ref_imag * trans_imag);
					s_sumA2[tid] +=  weight * ( ref_real*ref_real  +  ref_imag*ref_imag );
				}
			}

			cuda_atomic_add(&g_wdiff2s_XA[pixel], s_sumXA[tid]);
			cuda_atomic_add(&g_wdiff2s_AA[pixel], s_sumA2[tid]);
			cuda_atomic_add(&g_wdiff2s_parts[pixel], s_wdiff2s_parts[tid]);
		}
	}
}


/*
 * K2: pixel-parallel weighted average (2D images, 3D or 2D reference; not DATA3D).
 *
 * The original cuda_kernel_wavg uses one block per orientation that loops over all
 * pixels; with ~8-48 fine orientations per particle the grid cannot fill the GPU.
 * This variant uses grid = (ceil(image_size/block_sz), orientation_num), compacts the
 * significant translations of the block's orientation into shared memory (ordered,
 * so each per-(orientation,pixel) sum is formed in the same order as the original),
 * skips orientations without significant translations, keeps the per-pixel partial
 * sums in registers and issues the same three global atomics per (orientation,pixel).
 *
 * Dynamic shared memory: 3*translation_num XFLOATs.
 */
template<bool REFCTF, bool REF3D, int block_sz>
__global__ void __launch_bounds__(block_sz) cuda_kernel_wavg_tiled(
		const XFLOAT * __restrict__ g_eulers,
		AccProjectorKernel projector,
		unsigned image_size,
		const XFLOAT * __restrict__ g_img_real,
		const XFLOAT * __restrict__ g_img_imag,
		const XFLOAT * __restrict__ g_trans_x,
		const XFLOAT * __restrict__ g_trans_y,
		const XFLOAT * __restrict__ g_weights,
		const XFLOAT * __restrict__ g_ctfs,
		XFLOAT *g_wdiff2s_parts,
		XFLOAT *g_wdiff2s_AA,
		XFLOAT *g_wdiff2s_XA,
		unsigned long translation_num,
		XFLOAT weight_norm,
		XFLOAT significant_weight,
		XFLOAT part_scale)
{
	extern __shared__ XFLOAT wavg_tiled_smem[];
	XFLOAT *s_w  = wavg_tiled_smem;
	XFLOAT *s_tx = &wavg_tiled_smem[translation_num];
	XFLOAT *s_ty = &wavg_tiled_smem[2*translation_num];
	__shared__ XFLOAT s_eulers[9];
	__shared__ int s_nsig;

	const unsigned tid = threadIdx.x;
	const unsigned bid = blockIdx.y;

	if (tid >= 32 && tid < 41)
		s_eulers[tid-32] = g_eulers[(size_t)bid*9+tid-32];

	// Ordered compaction of the significant translations (warp 0)
	if (tid < 32)
	{
		int base = 0;
		for (unsigned long t0 = 0; t0 < translation_num; t0 += 32)
		{
			unsigned long itrans = t0 + tid;
			XFLOAT w = (XFLOAT)0.;
			bool sig = false;
			if (itrans < translation_num)
			{
				w = g_weights[(size_t)bid * translation_num + itrans];
				sig = (w >= significant_weight);
			}
			unsigned mask = __ballot_sync(0xffffffffu, sig);
			if (sig)
			{
				int pos = base + __popc(mask & ((1u << tid) - 1u));
				s_w [pos] = w / weight_norm;
				s_tx[pos] = g_trans_x[itrans];
				s_ty[pos] = g_trans_y[itrans];
			}
			base += __popc(mask);
		}
		if (tid == 0)
			s_nsig = base;
	}
	__syncthreads();

	const int nsig = s_nsig;
	if (nsig == 0)
		return; // the original adds exact zeros for such orientations

	const unsigned pixel = blockIdx.x * block_sz + tid;
	if (pixel >= image_size)
		return;

	int x = pixel % projector.imgX;
	int y = pixel / projector.imgX;
	if (y > projector.maxR)
	{
		if (y >= projector.imgY - projector.maxR)
			y = y - projector.imgY;
		else
			x = projector.maxR;
	}

	XFLOAT ref_real, ref_imag;
	if(REF3D)
		projector.project3Dmodel(
			x,y,
			s_eulers[0], s_eulers[1],
			s_eulers[3], s_eulers[4],
			s_eulers[6], s_eulers[7],
			ref_real, ref_imag);
	else
		projector.project2Dmodel(
			x,y,
			s_eulers[0], s_eulers[1],
			s_eulers[3], s_eulers[4],
			ref_real, ref_imag);

	if (REFCTF)
	{
		ref_real *= __ldg(&g_ctfs[pixel]);
		ref_imag *= __ldg(&g_ctfs[pixel]);
	}
	else
	{
		ref_real *= part_scale;
		ref_imag *= part_scale;
	}

	XFLOAT img_real = g_img_real[pixel];
	XFLOAT img_imag = g_img_imag[pixel];

	XFLOAT sum_parts = (XFLOAT)0.0, sum_XA = (XFLOAT)0.0, sum_A2 = (XFLOAT)0.0;
	for (int i = 0; i < nsig; i++)
	{
		const XFLOAT weight = s_w[i];
		XFLOAT trans_real, trans_imag;
		translatePixel(x, y, s_tx[i], s_ty[i], img_real, img_imag, trans_real, trans_imag);

		XFLOAT diff_real = ref_real - trans_real;
		XFLOAT diff_imag = ref_imag - trans_imag;

		sum_parts += weight * (diff_real*diff_real + diff_imag*diff_imag);
		sum_XA    += weight * ( ref_real * trans_real + ref_imag * trans_imag);
		sum_A2    += weight * ( ref_real*ref_real  +  ref_imag*ref_imag );
	}

	cuda_atomic_add(&g_wdiff2s_XA[pixel], sum_XA);
	cuda_atomic_add(&g_wdiff2s_AA[pixel], sum_A2);
	cuda_atomic_add(&g_wdiff2s_parts[pixel], sum_parts);
}

/*
 * WV1: orientation-looped weighted average (2D images, 3D or 2D reference; not DATA3D).
 *
 * cuda_kernel_wavg_tiled adds three atomics per (significant orientation, pixel) into the same three image-sized
 * arrays, so with broad posteriors (~100 orientations) every pixel address takes ~300 contended atomics per particle.
 * Here a block takes WV1_THREADS consecutive pixels and loops over the significant orientations of its orientation
 * range (blockIdx.y); each thread keeps its three per-pixel sums in registers and adds them once at the end. Per
 * (orientation, pixel) the projection, CTF/scale, translations and partial sums use the same expressions and order as
 * the tiled kernel; only the association of the sums over orientations changes.
 */
#define WV1_THREADS 128
#define WV1_CAP_PAIRS 512
#define WV1_MAX_ROUND_ORI 128

template<bool REFCTF, bool REF3D>
__global__ void __launch_bounds__(WV1_THREADS) cuda_kernel_wavg_wv1(
		const XFLOAT * __restrict__ g_eulers,
		AccProjectorKernel projector,
		unsigned image_size,
		const XFLOAT * __restrict__ g_img_real,
		const XFLOAT * __restrict__ g_img_imag,
		const XFLOAT * __restrict__ g_trans_x,
		const XFLOAT * __restrict__ g_trans_y,
		const XFLOAT * __restrict__ g_weights,
		const XFLOAT * __restrict__ g_ctfs,
		XFLOAT *g_wdiff2s_parts,
		XFLOAT *g_wdiff2s_AA,
		XFLOAT *g_wdiff2s_XA,
		unsigned translation_num,
		unsigned orientation_num,
		XFLOAT weight_norm,
		XFLOAT significant_weight,
		XFLOAT part_scale)
{
	__shared__ XFLOAT s_pw[WV1_CAP_PAIRS], s_ptx[WV1_CAP_PAIRS], s_pty[WV1_CAP_PAIRS];
	__shared__ unsigned s_po[WV1_CAP_PAIRS];
	__shared__ XFLOAT s_eul[WV1_MAX_ROUND_ORI * 6];
	__shared__ unsigned s_wc[WV1_THREADS / 32];
	__shared__ unsigned s_n;

	const unsigned tid = threadIdx.x;
	const unsigned lane = tid & 31u, warp = tid >> 5;
	const unsigned pixel = blockIdx.x * WV1_THREADS + tid;
	const bool in_img = pixel < image_size;
	const unsigned px = in_img ? pixel : 0u;

	int x = px % projector.imgX;
	int y = px / projector.imgX;
	if (y > projector.maxR)
	{
		if (y >= projector.imgY - projector.maxR)
			y = y - projector.imgY;
		else
			x = projector.maxR;
	}
	XFLOAT img_real = g_img_real[px];
	XFLOAT img_imag = g_img_imag[px];
	const XFLOAT ctf = REFCTF ? __ldg(&g_ctfs[px]) : (XFLOAT)0.;

	XFLOAT tot_parts = (XFLOAT)0.0, tot_XA = (XFLOAT)0.0, tot_A2 = (XFLOAT)0.0;
	bool any = false;

	const unsigned ori_begin = (unsigned)(((unsigned long long)orientation_num * blockIdx.y) / gridDim.y);
	const unsigned ori_end   = (unsigned)(((unsigned long long)orientation_num * (blockIdx.y + 1)) / gridDim.y);
	unsigned round_ori = WV1_CAP_PAIRS / translation_num;
	if (round_ori < 1) round_ori = 1;
	if (round_ori > WV1_MAX_ROUND_ORI) round_ori = WV1_MAX_ROUND_ORI;
	for (unsigned o0 = ori_begin; o0 < ori_end; o0 += round_ori)
	{
		const unsigned o1 = min(ori_end, o0 + round_ori);
		const unsigned nflat = (o1 - o0) * translation_num;
		if (tid == 0) s_n = 0;
		for (unsigned e = tid; e < (o1 - o0) * 6; e += WV1_THREADS)
		{
			const unsigned oo = e / 6, c = e % 6;
			s_eul[e] = g_eulers[(size_t)(o0 + oo) * 9 + (c < 2 ? c : (c < 4 ? c + 1 : c + 2))];   // 0,1,3,4,6,7
		}
		__syncthreads();
		for (unsigned f0 = 0; f0 < nflat; f0 += WV1_THREADS)
		{
			const unsigned f = f0 + tid;
			XFLOAT w = 0.;
			bool sig = false;
			if (f < nflat)
			{
				w = g_weights[(size_t)o0 * translation_num + f];
				sig = (w >= significant_weight);
			}
			const unsigned mask = __ballot_sync(0xffffffffu, sig);
			if (lane == 0) s_wc[warp] = __popc(mask);
			__syncthreads();
			unsigned off = s_n;
			for (unsigned ww = 0; ww < warp; ww++) off += s_wc[ww];
			if (sig)
			{
				const unsigned pos = off + __popc(mask & ((1u << lane) - 1u));
				const unsigned itrans = f % translation_num;
				s_pw [pos] = w / weight_norm;
				s_ptx[pos] = g_trans_x[itrans];
				s_pty[pos] = g_trans_y[itrans];
				s_po [pos] = f / translation_num;
			}
			__syncthreads();
			if (tid == 0) { unsigned t = 0; for (unsigned ww = 0; ww < WV1_THREADS / 32; ww++) t += s_wc[ww]; s_n += t; }
			__syncthreads();
		}
		const unsigned n = s_n;
		unsigned i = 0;
		while (i < n)
		{
			const unsigned o = s_po[i];
			unsigned i_end = i + 1;
			while (i_end < n && s_po[i_end] == o) i_end++;
			if (in_img)
			{
				XFLOAT ref_real, ref_imag;
				if(REF3D)
					projector.project3Dmodel(
						x,y,
						s_eul[o*6+0], s_eul[o*6+1],
						s_eul[o*6+2], s_eul[o*6+3],
						s_eul[o*6+4], s_eul[o*6+5],
						ref_real, ref_imag);
				else
					projector.project2Dmodel(
						x,y,
						s_eul[o*6+0], s_eul[o*6+1],
						s_eul[o*6+2], s_eul[o*6+3],
						ref_real, ref_imag);
				if (REFCTF)
				{
					ref_real *= ctf;
					ref_imag *= ctf;
				}
				else
				{
					ref_real *= part_scale;
					ref_imag *= part_scale;
				}
				XFLOAT sum_parts = (XFLOAT)0.0, sum_XA = (XFLOAT)0.0, sum_A2 = (XFLOAT)0.0;
				for (unsigned j = i; j < i_end; j++)
				{
					const XFLOAT weight = s_pw[j];
					XFLOAT trans_real, trans_imag;
					translatePixel(x, y, s_ptx[j], s_pty[j], img_real, img_imag, trans_real, trans_imag);

					XFLOAT diff_real = ref_real - trans_real;
					XFLOAT diff_imag = ref_imag - trans_imag;

					sum_parts += weight * (diff_real*diff_real + diff_imag*diff_imag);
					sum_XA    += weight * ( ref_real * trans_real + ref_imag * trans_imag);
					sum_A2    += weight * ( ref_real*ref_real  +  ref_imag*ref_imag );
				}
				tot_parts += sum_parts; tot_XA += sum_XA; tot_A2 += sum_A2;
				any = true;
			}
			i = i_end;
		}
		__syncthreads();
	}
	if (in_img && any)
	{
		cuda_atomic_add(&g_wdiff2s_XA[pixel], tot_XA);
		cuda_atomic_add(&g_wdiff2s_AA[pixel], tot_A2);
		cuda_atomic_add(&g_wdiff2s_parts[pixel], tot_parts);
	}
}

#endif /* CUDA_WAVG_KERNEL_CUH_ */
