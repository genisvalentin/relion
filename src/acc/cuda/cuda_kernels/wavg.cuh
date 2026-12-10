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
#include "src/acc/cuda/cuda_kernels/i86_shift_table.cuh"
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
// I86-S2: TAB = 0 stock (translatePixel per pair), 1 = load the translated pixel from g_tab (i86_shift_table.cuh),
// 2 = load it and also evaluate translatePixel, counting bitwise differences in g_chk = {mismatches, comparisons}.
// TAB != 0 needs 4*translation_num XFLOATs of dynamic shared memory (translation indices after s_ty).
// I86 slice 4 check mode: PER_O = true writes orientation bid's sums to g_*[bid * image_size + pixel] (no cross-orientation sum).
template<bool REFCTF, bool REF3D, int block_sz, int TAB = 0, bool PER_O = false>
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
		XFLOAT part_scale,
		const float2 * __restrict__ g_tab = nullptr,
		unsigned long long *g_chk = nullptr,
		const unsigned * __restrict__ g_act = nullptr,   // I93-P1: n_slots consumed pixels (i93act::wavgList), nullptr = all
		unsigned n_slots = 0)
{
	extern __shared__ XFLOAT wavg_tiled_smem[];
	XFLOAT *s_w  = wavg_tiled_smem;
	XFLOAT *s_tx = &wavg_tiled_smem[translation_num];
	XFLOAT *s_ty = &wavg_tiled_smem[2*translation_num];
	unsigned *s_ti = (unsigned *)&wavg_tiled_smem[3*translation_num];   // TAB != 0 only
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
				if (TAB != 1)
				{
					s_tx[pos] = g_trans_x[itrans];
					s_ty[pos] = g_trans_y[itrans];
				}
				if (TAB != 0)
					s_ti[pos] = (unsigned)itrans;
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

	const unsigned slot = blockIdx.x * block_sz + tid;
	if (slot >= (g_act != nullptr ? n_slots : image_size))
		return;
	const unsigned pixel = (g_act != nullptr) ? g_act[slot] : slot;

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
	unsigned long long nmis = 0;
	for (int i = 0; i < nsig; i++)
	{
		const XFLOAT weight = s_w[i];
		XFLOAT trans_real, trans_imag;
		if (TAB == 0)
			translatePixel(x, y, s_tx[i], s_ty[i], img_real, img_imag, trans_real, trans_imag);
		else
		{
			const float2 v = g_tab[(size_t)s_ti[i] * image_size + pixel];
			trans_real = v.x;
			trans_imag = v.y;
			if (TAB == 2)
			{
				XFLOAT cr, ci;
				translatePixel(x, y, s_tx[i], s_ty[i], img_real, img_imag, cr, ci);
				nmis += (__float_as_uint(cr) != __float_as_uint(v.x)) || (__float_as_uint(ci) != __float_as_uint(v.y));
			}
		}

		XFLOAT diff_real = ref_real - trans_real;
		XFLOAT diff_imag = ref_imag - trans_imag;

		sum_parts += weight * (diff_real*diff_real + diff_imag*diff_imag);
		sum_XA    += weight * ( ref_real * trans_real + ref_imag * trans_imag);
		sum_A2    += weight * ( ref_real*ref_real  +  ref_imag*ref_imag );
	}

	if (TAB == 2)
	{
		atomicAdd(&g_chk[0], nmis);
		atomicAdd(&g_chk[1], (unsigned long long)nsig);
	}

	const size_t oidx = PER_O ? (size_t)bid * image_size + pixel : (size_t)pixel;
	cuda_atomic_add(&g_wdiff2s_XA[oidx], sum_XA);
	cuda_atomic_add(&g_wdiff2s_AA[oidx], sum_A2);
	cuda_atomic_add(&g_wdiff2s_parts[oidx], sum_parts);
}

/*
 * I86 slice 4: cuda_kernel_wavg_tiled over WG consecutive orientations per block (table path, TAB = 1 or 2).
 *
 * After slice 2 the per-orientation kernel is bound by L2 traffic: every significant (orientation, translation) pair
 * reloads tab[itrans, pixel]. Here warp 0 compacts, in increasing translation order, the union of the group's
 * significant translations, with a bit mask of the orientations each is significant for and their normalised weights.
 * Each thread loads the table value of a union translation once and applies it to every orientation whose bit is set
 * (the branch is block-uniform). Every per-(orientation, pixel) sum therefore has the same expressions, translations
 * and order as in cuda_kernel_wavg_tiled. The thread adds the group's sums before the three atomics (WG times fewer
 * atomics): only the association of the cross-orientation per-pixel sums changes, which atomics leave unordered anyway.
 * PER_O (check mode only) skips that sum and writes each orientation's sums to g_*[o * image_size + pixel].
 * Dynamic shared memory: (WG + 2) * translation_num XFLOATs, plus 2 * translation_num for TAB == 2 (i86wg::smemBytes).
 */
template<bool REFCTF, bool REF3D, int block_sz, int WG, int TAB, bool PER_O = false>
__global__ void __launch_bounds__(block_sz) cuda_kernel_wavg_tiled_grp(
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
		unsigned long orientation_num,
		XFLOAT weight_norm,
		XFLOAT significant_weight,
		XFLOAT part_scale,
		const float2 * __restrict__ g_tab,
		unsigned long long *g_chk = nullptr,
		const unsigned * __restrict__ g_act = nullptr,   // I93-P1 (see cuda_kernel_wavg_tiled)
		unsigned n_slots = 0)
{
	static_assert(WG >= 2 && WG <= 32 && (TAB == 1 || TAB == 2), "cuda_kernel_wavg_tiled_grp: 2 <= WG <= 32, TAB 1 or 2");
	extern __shared__ XFLOAT wavg_grp_smem[];
	XFLOAT *s_w = wavg_grp_smem;                                              // [WG][translation_num], by union entry
	unsigned *s_t = (unsigned *)&wavg_grp_smem[WG * translation_num];        // union entry -> translation index
	unsigned *s_m = &s_t[translation_num];                                    // union entry -> orientation bit mask
	XFLOAT *s_tx = (XFLOAT *)&s_m[translation_num];                           // TAB == 2 only
	XFLOAT *s_ty = &s_tx[translation_num];
	__shared__ XFLOAT s_eulers[WG * 9];
	__shared__ int s_nu;
	__shared__ unsigned s_any;

	const unsigned tid = threadIdx.x;
	const unsigned long o0 = (unsigned long)blockIdx.y * WG;
	const unsigned long rem = orientation_num - o0;
	const unsigned ng = (unsigned)(rem < (unsigned long)WG ? rem : (unsigned long)WG);

	for (unsigned e = tid; e < ng * 9; e += block_sz)
		s_eulers[e] = g_eulers[o0 * 9 + e];

	// Ordered compaction of the union of the group's significant translations (warp 0)
	if (tid < 32)
	{
		int base = 0;
		unsigned any = 0u;
		for (unsigned long t0 = 0; t0 < translation_num; t0 += 32)
		{
			const unsigned long itrans = t0 + tid;
			XFLOAT w[WG];
			unsigned m = 0u;
#pragma unroll
			for (int g = 0; g < WG; g++)
			{
				w[g] = (XFLOAT)0.;
				if (itrans < translation_num && (unsigned)g < ng)
				{
					w[g] = g_weights[(o0 + g) * translation_num + itrans];
					if (w[g] >= significant_weight)
						m |= 1u << g;
				}
			}
			const unsigned mask = __ballot_sync(0xffffffffu, m != 0u);
			if (m != 0u)
			{
				const int pos = base + __popc(mask & ((1u << tid) - 1u));
				s_t[pos] = (unsigned)itrans;
				s_m[pos] = m;
#pragma unroll
				for (int g = 0; g < WG; g++)
					if (m & (1u << g))
						s_w[g * translation_num + pos] = w[g] / weight_norm;
				if (TAB == 2)
				{
					s_tx[pos] = g_trans_x[itrans];
					s_ty[pos] = g_trans_y[itrans];
				}
			}
			base += __popc(mask);
			any |= m;
		}
		for (int off = 16; off > 0; off >>= 1)
			any |= __shfl_xor_sync(0xffffffffu, any, off);
		if (tid == 0)
		{
			s_nu = base;
			s_any = any;
		}
	}
	__syncthreads();

	const int nu = s_nu;
	if (nu == 0)
		return; // the original adds exact zeros for such orientations
	const unsigned any = s_any;   // bit g: orientation o0 + g has a significant translation

	const unsigned slot = blockIdx.x * block_sz + tid;
	if (slot >= (g_act != nullptr ? n_slots : image_size))
		return;
	const unsigned pixel = (g_act != nullptr) ? g_act[slot] : slot;

	int x = pixel % projector.imgX;
	int y = pixel / projector.imgX;
	if (y > projector.maxR)
	{
		if (y >= projector.imgY - projector.maxR)
			y = y - projector.imgY;
		else
			x = projector.maxR;
	}

	XFLOAT ref_real[WG], ref_imag[WG];
#pragma unroll
	for (int g = 0; g < WG; g++)
	{
		ref_real[g] = (XFLOAT)0.;
		ref_imag[g] = (XFLOAT)0.;
		if (any & (1u << g))
		{
			if (REF3D)
				projector.project3Dmodel(
					x, y,
					s_eulers[g*9+0], s_eulers[g*9+1],
					s_eulers[g*9+3], s_eulers[g*9+4],
					s_eulers[g*9+6], s_eulers[g*9+7],
					ref_real[g], ref_imag[g]);
			else
				projector.project2Dmodel(
					x, y,
					s_eulers[g*9+0], s_eulers[g*9+1],
					s_eulers[g*9+3], s_eulers[g*9+4],
					ref_real[g], ref_imag[g]);
			if (REFCTF)
			{
				ref_real[g] *= __ldg(&g_ctfs[pixel]);
				ref_imag[g] *= __ldg(&g_ctfs[pixel]);
			}
			else
			{
				ref_real[g] *= part_scale;
				ref_imag[g] *= part_scale;
			}
		}
	}

	XFLOAT img_real = (XFLOAT)0., img_imag = (XFLOAT)0.;
	if (TAB == 2)
	{
		img_real = g_img_real[pixel];
		img_imag = g_img_imag[pixel];
	}

	XFLOAT sum_parts[WG], sum_XA[WG], sum_A2[WG];
#pragma unroll
	for (int g = 0; g < WG; g++)
	{
		sum_parts[g] = (XFLOAT)0.0;
		sum_XA[g] = (XFLOAT)0.0;
		sum_A2[g] = (XFLOAT)0.0;
	}
	unsigned long long nmis = 0;
	for (int u = 0; u < nu; u++)
	{
		const unsigned m = s_m[u];
		const float2 v = g_tab[(size_t)s_t[u] * image_size + pixel];
		const XFLOAT trans_real = v.x;
		const XFLOAT trans_imag = v.y;
		if (TAB == 2)
		{
			XFLOAT cr, ci;
			translatePixel(x, y, s_tx[u], s_ty[u], img_real, img_imag, cr, ci);
			nmis += (__float_as_uint(cr) != __float_as_uint(v.x)) || (__float_as_uint(ci) != __float_as_uint(v.y));
		}
#pragma unroll
		for (int g = 0; g < WG; g++)
			if (m & (1u << g))
			{
				const XFLOAT weight = s_w[g * translation_num + u];
				XFLOAT diff_real = ref_real[g] - trans_real;
				XFLOAT diff_imag = ref_imag[g] - trans_imag;

				sum_parts[g] += weight * (diff_real*diff_real + diff_imag*diff_imag);
				sum_XA[g]    += weight * ( ref_real[g] * trans_real + ref_imag[g] * trans_imag);
				sum_A2[g]    += weight * ( ref_real[g]*ref_real[g]  +  ref_imag[g]*ref_imag[g] );
			}
	}

	if (TAB == 2)
	{
		atomicAdd(&g_chk[0], nmis);
		atomicAdd(&g_chk[1], (unsigned long long)nu);
	}

	if (PER_O)
	{
#pragma unroll
		for (int g = 0; g < WG; g++)
			if (any & (1u << g))
			{
				const size_t i = (size_t)(o0 + g) * image_size + pixel;
				cuda_atomic_add(&g_wdiff2s_XA[i], sum_XA[g]);
				cuda_atomic_add(&g_wdiff2s_AA[i], sum_A2[g]);
				cuda_atomic_add(&g_wdiff2s_parts[i], sum_parts[g]);
			}
		return;
	}
	XFLOAT t_parts = (XFLOAT)0.0, t_XA = (XFLOAT)0.0, t_A2 = (XFLOAT)0.0;
#pragma unroll
	for (int g = 0; g < WG; g++)
		if (any & (1u << g))
		{
			t_XA += sum_XA[g];
			t_A2 += sum_A2[g];
			t_parts += sum_parts[g];
		}
	cuda_atomic_add(&g_wdiff2s_XA[pixel], t_XA);
	cuda_atomic_add(&g_wdiff2s_AA[pixel], t_A2);
	cuda_atomic_add(&g_wdiff2s_parts[pixel], t_parts);
}

/*
 * I86 slice 4 host side. RELION_I86_WGRP: unset = 8, 0 or 1 = off (per-orientation table kernel), 2 / 4 / 8 = group
 * size (the largest one whose shared memory fits is used). RELION_I86_WGRP_CHECK=1: for every grouped call, both
 * kernels also write per-(orientation, pixel) sums of the first 64 orientations into scratch, which are compared
 * bitwise; summary line I86_WGRP_CHECK at exit.
 */
namespace i86wg {

inline int groupSize()
{
	static const int g = [] {
		const char *e = std::getenv("RELION_I86_WGRP");
		const int v = (e && *e) ? atoi(e) : 8;   // default 8: J14 -5.5 s vs 4 (I86, runs/I86/s4g8-r1)
		return (v <= 1) ? 1 : (v >= 8 ? 8 : (v >= 4 ? 4 : 2));
	}();
	return g;
}

inline bool check()
{
	static const bool c = [] { const char *e = std::getenv("RELION_I86_WGRP_CHECK"); return e != nullptr && e[0] == '1'; }();
	return c;
}

inline size_t smemBytes(int wg, unsigned long T, bool tabchk)
{
	return ((size_t)wg + 2 + (tabchk ? 2 : 0)) * T * sizeof(XFLOAT);
}

// largest supported group size <= g whose dynamic shared memory fits the default limit (1: none)
inline int fitGroup(int g, unsigned long T, bool tabchk)
{
	for (; g > 1; g /= 2)
		if (smemBytes(g, T, tabchk) <= i86tab::kMaxDynSmem)
			return g;
	return 1;
}

struct Totals
{
	std::atomic<unsigned long long> calls{0}, mism{0}, cmp{0};
	~Totals()
	{
		if (calls.load() == 0)
			return;
		std::fprintf(stderr, "I86_WGRP_CHECK %s calls %llu comparisons %llu mismatches %llu\n", mism.load() ? "mismatch" : "ok",
				calls.load(), cmp.load(), mism.load());
	}
};
inline Totals &totals() { static Totals t; return t; }

// Check mode scratch of one worker thread: six output arrays and two counters.
struct Scratch
{
	XFLOAT *buf = nullptr;
	size_t cap = 0;
	unsigned long long *cnt = nullptr;
};
inline Scratch &scratch() { static thread_local Scratch s; return s; }

template <int D = 0>
__global__ void cuda_kernel_i86wg_compare(const XFLOAT *a, const XFLOAT *b, size_t n, unsigned long long *cnt)
{
	unsigned long long mis = 0, cmp = 0;
	for (size_t i = (size_t)blockIdx.x * blockDim.x + threadIdx.x; i < n; i += (size_t)gridDim.x * blockDim.x)
	{
		cmp++;
		mis += __float_as_uint(a[i]) != __float_as_uint(b[i]);
	}
	atomicAdd(&cnt[0], mis);
	atomicAdd(&cnt[1], cmp);
}

} // namespace i86wg

#endif /* CUDA_WAVG_KERNEL_CUH_ */
