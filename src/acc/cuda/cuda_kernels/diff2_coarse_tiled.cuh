#ifndef CUDA_DIFF2_COARSE_TILED_CUH_
#define CUDA_DIFF2_COARSE_TILED_CUH_
/*
 * Register-tiled replacement for cuda_kernel_diff2_coarse (REF3D && !DATA3D, i.e. 3D reference, 2D data).
 *
 * Selected at run time with the environment variable RELION_D2C_IMPL:
 *   0 = original kernel (cuda_kernel_diff2_coarse)
 *   1 = tiled, direct form      sum_p (s_p*ref - s_p*img_t)^2 ,           s_p = sqrt(corr_p/2)   (4 FP32 instr / (o,t,p))
 *   2 = tiled, expanded form    sum_p c_p/2|ref|^2 + c_p/2|img_t|^2 - c_p Re(ref conj img_t)   (2 FP32 instr / (o,t,p))
 * Default: D2C_IMPL_DEFAULT (below).
 * RELION_D2C_CFG=<n>    force tile configuration n (see launch()), for tuning.
 * RELION_D2C_KSPLIT=<n> force the number of pixel splits (split-K), for tuning.
 * RELION_D2C_CHECK=1    also run the original kernel on a copy and report diff2 deviations at exit (slow, debug).
 *
 * Per particle-image and class, a preparation kernel computes the T translated, weighted particle images once
 * (accurate sincosf, same arithmetic as translatePixel) into a scratch buffer, instead of every block recomputing
 * sincosf for every (pixel, translation). The main kernel then tiles (orientations x translations) per thread:
 * each projected reference value and each translated image value loaded from shared memory is reused RT resp. RO
 * times from registers. Orientation tail is handled in the same launch (bounds checks), pixels are split over
 * gridDim.y (split-K) so that small local searches still fill the GPU; partial sums are atomically added to
 * g_diff2s (which, as for the original kernel, is pre-initialised by the caller).
 */
#include <cuda_runtime.h>
#include <cstdlib>
#include <cstdio>
#include <mutex>
#include <atomic>
#include <vector>
#include <cmath>
#include "src/acc/acc_projector.h"
#include "src/acc/acc_projectorkernel_impl.h"
#include "src/acc/cuda/cuda_settings.h"
#include <cuda_fp16.h>

#ifndef D2C_R2_VARIANT
#define D2C_R2_VARIANT 1
#endif
#ifndef D2C_IMPL_DEFAULT
#define D2C_IMPL_DEFAULT 1
#endif

namespace d2c_tiled {

inline int envInt(const char *name, int dflt)
{
	const char *s = getenv(name);
	return (s && *s) ? atoi(s) : dflt;
}
inline int impl()      { static const int v = envInt("RELION_D2C_IMPL", D2C_IMPL_DEFAULT); return v; }
inline int forcedCfg() { static const int v = envInt("RELION_D2C_CFG", -1); return v; }
inline int forcedKsplit() { static const int v = envInt("RELION_D2C_KSPLIT", 0); return v; }
inline int checkMode() { static const int v = envInt("RELION_D2C_CHECK", 0); return v; }
inline int dbgMode() { static const int v = envInt("RELION_D2C_DBG", 0); return v; }   // tuning only: 1 = skip projection, 2 = skip FMA loop
inline int projlibMode() { static const int v = envInt("RELION_D2C_PROJLIB", 0); return v; }   // 0=off, 1=fp32, 2=fp16

// Scratch layout (in XFLOATs): [ img_t : float2[P][T] ][ fp : P ][ pxy : int P (x | y<<16) ][ Bt : T ]
inline size_t scratchFloats(size_t T, size_t P) { return 2*T*P + 2*P + T + 8; }

/*
 * Preparation: img_t[p][t] = f_img(p) * translate(img_p, t)
 *   direct   (EXPANDED=false): f_img = sqrt(c/2), fp[p] = sqrt(c/2)  (ref is scaled by fp at projection time)
 *   expanded (EXPANDED=true ): f_img = c,         fp[p] = c/2,  Bt[t] = sum_p c/2 |translate(img_p,t)|^2
 */
template<bool EXPANDED>
__global__ void __launch_bounds__(128) prep_kernel(
		const XFLOAT *__restrict__ trans_x,
		const XFLOAT *__restrict__ trans_y,
		const XFLOAT *__restrict__ g_real,
		const XFLOAT *__restrict__ g_imag,
		const XFLOAT *__restrict__ g_corr,
		float2 *__restrict__ img_t,
		XFLOAT *__restrict__ fp,
		XFLOAT *__restrict__ Bt,
		int *__restrict__ pxy,
		int T, int P, int imgX, int imgY, int maxR)
{
	int p = blockIdx.x * blockDim.x + threadIdx.x;
	bool valid = p < P;
	int x = 0, y = 0;
	XFLOAT re = 0.f, im = 0.f, c2 = 0.f, f = 0.f;
	if (valid)
	{
		x = p % imgX;
		y = p / imgX;
		if (y > maxR)
			y -= imgY;
		re = g_real[p];
		im = g_imag[p];
		c2 = g_corr[p] / 2;
		f = EXPANDED ? g_corr[p] : sqrtf(c2);
		fp[p] = EXPANDED ? c2 : f;
		pxy[p] = (x & 0xffff) | (y << 16);
	}
	for (int t = 0; t < T; t++)
	{
		XFLOAT tr = 0.f, ti = 0.f;
		if (valid)
		{
			XFLOAT s, c;
			sincosf(x * trans_x[t] + y * trans_y[t], &s, &c);   // identical to translatePixel()
			tr = c * re - s * im;
			ti = c * im + s * re;
			img_t[(size_t)p * T + t] = make_float2(tr * f, ti * f);
		}
		if (EXPANDED)
		{
			XFLOAT b = c2 * (tr * tr + ti * ti);
			for (int off = 16; off > 0; off >>= 1)
				b += __shfl_down_sync(0xffffffff, b, off);
			if ((threadIdx.x & 31) == 0)
				atomicAdd(&Bt[t], b);
		}
	}
}


/*
 * Same arithmetic as AccProjectorKernel::project3Dmodel(x,y,e0,e1,e3,e4,e6,e7) (texture path), but branch-free:
 * the Hermitian-conjugate case is handled with a sign factor instead of an if/else, so a warp issues 2 instead of
 * 4 (predicated) texture instructions per projection. Results are bitwise identical (negation is exact).
 */
__device__ __forceinline__ void project3D_bf(const AccProjectorKernel &pk, int x, int y,
		XFLOAT e0, XFLOAT e1, XFLOAT e3, XFLOAT e4, XFLOAT e6, XFLOAT e7, XFLOAT &real, XFLOAT &imag)
{
#ifdef PROJECTOR_NO_TEXTURES
	pk.project3Dmodel(x, y, e0, e1, e3, e4, e6, e7, real, imag);
#else
	// explicit rounding/contraction (instead of leaving FMA contraction to the compiler, which may choose
	// differently per kernel): r2 is truncated to int and texture weights are quantised, so 1-ulp coordinate
	// differences can change results; this order reproduces the original kernel's SASS.
	const XFLOAT fx = (XFLOAT)x, fy = (XFLOAT)y;
	XFLOAT xp = __fmul_rn(__fmaf_rn(e0, fx, __fmul_rn(e1, fy)), pk.padding_factor);
	XFLOAT yp = __fmul_rn(__fmaf_rn(e3, fx, __fmul_rn(e4, fy)), pk.padding_factor);
	XFLOAT zp = __fmul_rn(__fmaf_rn(e6, fx, __fmul_rn(e7, fy)), pk.padding_factor);
	int r2 = D2C_R2_VARIANT ? (int)__fmaf_rn(zp, zp, __fmaf_rn(xp, xp, __fmul_rn(yp, yp)))
	                        : (int)__fmaf_rn(zp, zp, __fmaf_rn(yp, yp, __fmul_rn(xp, xp)));
	real = (XFLOAT)0;
	imag = (XFLOAT)0;
	if (r2 <= pk.maxR2_padded)
	{
		XFLOAT sgn = (xp < 0) ? (XFLOAT)-1 : (XFLOAT)1;
		xp *= sgn;
		yp *= sgn;
		zp *= sgn;
		yp -= pk.mdlInitY;
		zp -= pk.mdlInitZ;
		if (pk.mdlCplx)
		{   // one float2 fetch; bitwise identical to the two float fetches (same filter weights per channel)
			float2 v = tex3D<float2>(pk.mdlCplx, xp + (XFLOAT)0.5, yp + (XFLOAT)0.5, zp + (XFLOAT)0.5);
			real = v.x;
			imag = sgn * v.y;
		}
		else
		{
			real =       tex3D<XFLOAT>(pk.mdlReal, xp + (XFLOAT)0.5, yp + (XFLOAT)0.5, zp + (XFLOAT)0.5);
			imag = sgn * tex3D<XFLOAT>(pk.mdlImag, xp + (XFLOAT)0.5, yp + (XFLOAT)0.5, zp + (XFLOAT)0.5);
		}
	}
#endif
}

/*
 * Projection library (K1b): the raw projected reference ref[o,p] = (re,im) for every (orientation, pixel)
 * pair, computed ONCE per class and iteration for exhaustive (global) searches and consumed by the diff2
 * kernel instead of re-interpolating per particle. Layout is o-major (ref[o*P+p]) for coalesced reads in the
 * consuming kernel. FMT: 0 = float2 (exact FP32), 1 = __half2 (FP16). Same arithmetic as project3D_bf.
 */
template<int FMT>
__global__ void projlib_build_kernel(
		const XFLOAT *__restrict__ g_eulers,
		AccProjectorKernel projector,
		void *__restrict__ ref_lib,
		int O, int P, int n)
{
	for (int i = blockIdx.x * blockDim.x + threadIdx.x; i < n; i += gridDim.x * blockDim.x)
	{
		int o = i / P;
		int p = i - o * P;
		int x = p % projector.imgX;
		int y = p / projector.imgX;
		if (y > projector.maxR)
			y -= projector.imgY;
		const XFLOAT *e = &g_eulers[(size_t)o * 9];
		XFLOAT re = 0.f, im = 0.f;
		project3D_bf(projector, x, y, e[0], e[1], e[3], e[4], e[6], e[7], re, im);
		if (FMT == 0)
			((float2 *)ref_lib)[i] = make_float2(re, im);
		else
			((__half2 *)ref_lib)[i] = __floats2half2_rn(re, im);
	}
}

/*
 * Main kernel. Block tile: OB = TO*RO orientations x TB = TT*RT translations. G groups of TO*TT threads; each
 * thread holds a RO x RT register tile; group g processes pixel sub-chunk g of every super-chunk of G*PC pixels
 * (in-block split-K, so that a block covers few orientations -> small texture working set) and the group partial
 * sums are reduced in shared memory at the end. Pixel range additionally split over gridDim.y.
 */
template<int RO, int RT, int TO, int TT, int PC, int G, bool EXPANDED>
__global__ void __launch_bounds__(TO*TT*G) diff2_coarse_tiled_kernel(
		const XFLOAT *__restrict__ g_eulers,
		const float2 *__restrict__ img_t,
		const XFLOAT *__restrict__ fp,
		const XFLOAT *__restrict__ Bt,
		AccProjectorKernel projector,
		XFLOAT *__restrict__ g_diff2s,
		int O, int T, int P, int chunks_per_split, int dbg)
{
	constexpr int NT1 = TO * TT;
	constexpr int NT = NT1 * G;
	constexpr int OB = TO * RO;
	constexpr int TB = TT * RT;
	constexpr int SPC = PC * G;
	constexpr int OBP = OB + 4;  // padded row (float2) -> conflict-free projection stores; keeps 16-byte alignment
	static_assert(SPC % 8 == 0, "G*PC must be a multiple of 8");
	static_assert(OB % 4 == 0, "OB must be a multiple of 4");
	static_assert((OB * SPC) % 32 == 0, "OB*SPC must be a multiple of 32");
	constexpr int MAIN_BYTES = SPC * OBP * 8 + (EXPANDED ? SPC * OBP * 4 : 0) + SPC * TB * 8;
	constexpr int RED_BYTES = (G - 1) * NT1 * RO * RT * 4;
	constexpr int SMEM_BYTES = MAIN_BYTES > RED_BYTES ? MAIN_BYTES : RED_BYTES;

	__shared__ XFLOAT s_e[OB * 6];
	__shared__ __align__(16) unsigned char s_raw[SMEM_BYTES];
	float2 *s_ref = reinterpret_cast<float2 *>(s_raw);
	float2 *s_img = reinterpret_cast<float2 *>(s_raw + SPC * OBP * 8);
	XFLOAT *s_w   = reinterpret_cast<XFLOAT *>(s_raw + SPC * OBP * 8 + SPC * TB * 8);
	XFLOAT *s_red = reinterpret_cast<XFLOAT *>(s_raw);

	const int tid = threadIdx.x;
	const int grp = tid / NT1;
	const int ltid = tid % NT1;
	const int tt = ltid % TT;
	const int to = ltid / TT;
	const int o0 = blockIdx.x * OB;
	const int t0 = blockIdx.z * TB;

	for (int i = tid; i < OB * 6; i += NT)
	{
		int o = i / 6, k = i % 6;
		int kk = (k >> 1) * 3 + (k & 1);   // e0,e1,e3,e4,e6,e7
		s_e[i] = (o0 + o < O) ? g_eulers[(size_t)(o0 + o) * 9 + kk] : (XFLOAT)0;
	}

	XFLOAT acc[RO][RT];
	XFLOAT aw[RO];
#pragma unroll
	for (int k = 0; k < RO; k++)
	{
		aw[k] = 0.f;
#pragma unroll
		for (int j = 0; j < RT; j++)
			acc[k][j] = 0.f;
	}

	const int pbeg = blockIdx.y * chunks_per_split * SPC;
	const int pend = min(P, pbeg + chunks_per_split * SPC);

	for (int pc = pbeg; pc < pend; pc += SPC)
	{
		__syncthreads();
		// --- project OB orientations x SPC pixels into shared memory (warp = 8 pixels x 4 orientations)
#pragma unroll 4
		for (int i = tid; i < OB * SPC; i += NT)
		{
			int wg = i >> 5, lane = i & 31;
			int pl = (wg % (SPC / 8)) * 8 + (lane & 7);
			int ol = (wg / (SPC / 8)) * 4 + (lane >> 3);
			int p = pc + pl;
			XFLOAT re = 0.f, im = 0.f, w = 0.f;
			if (p < pend && o0 + ol < O && !(dbg & 1))
			{
				int x = p % projector.imgX;
				int y = p / projector.imgX;
				if (y > projector.maxR)
					y -= projector.imgY;
				const XFLOAT *e = &s_e[ol * 6];
				project3D_bf(projector, x, y, e[0], e[1], e[2], e[3], e[4], e[5], re, im);
				XFLOAT f = fp[p];
				if (EXPANDED)
					w = f * (re * re + im * im);
				else
				{
					re *= f;
					im *= f;
				}
			}
			s_ref[pl * OBP + ol] = make_float2(re, im);
			if (EXPANDED)
				s_w[pl * OBP + ol] = w;
		}
		// --- translated images for this pixel super-chunk / translation tile
		for (int i = tid; i < SPC * TB; i += NT)
		{
			int pl = i / TB, tl = i % TB;
			int p = pc + pl, t = t0 + tl;
			s_img[i] = (p < pend && t < T) ? img_t[(size_t)p * T + t] : make_float2(0.f, 0.f);
		}
		__syncthreads();
		if (dbg & 2) continue;

#pragma unroll 2
		for (int pl = grp * PC; pl < grp * PC + PC; pl++)
		{
			float2 r[RO], m[RT];
			const float2 *rp = &s_ref[pl * OBP + to * RO];
			const float2 *mp = &s_img[pl * TB + tt * RT];
			if (RO % 2 == 0)
			{
#pragma unroll
				for (int k = 0; k < RO; k += 2)
				{
					float4 v = *reinterpret_cast<const float4 *>(rp + k);
					r[k] = make_float2(v.x, v.y);
					r[k + 1] = make_float2(v.z, v.w);
				}
			}
			else
			{
#pragma unroll
				for (int k = 0; k < RO; k++)
					r[k] = rp[k];
			}
			if (RT % 2 == 0 && TB % 2 == 0)
			{
#pragma unroll
				for (int j = 0; j < RT; j += 2)
				{
					float4 v = *reinterpret_cast<const float4 *>(mp + j);
					m[j] = make_float2(v.x, v.y);
					m[j + 1] = make_float2(v.z, v.w);
				}
			}
			else
			{
#pragma unroll
				for (int j = 0; j < RT; j++)
					m[j] = mp[j];
			}
			if (EXPANDED)
			{
#pragma unroll
				for (int k = 0; k < RO; k++)
					aw[k] += s_w[pl * OBP + to * RO + k];
			}
#pragma unroll
			for (int k = 0; k < RO; k++)
#pragma unroll
				for (int j = 0; j < RT; j++)
				{
					if (EXPANDED)
					{
						acc[k][j] = fmaf(r[k].x, m[j].x, acc[k][j]);
						acc[k][j] = fmaf(r[k].y, m[j].y, acc[k][j]);
					}
					else
					{
						XFLOAT dx = r[k].x - m[j].x;
						XFLOAT dy = r[k].y - m[j].y;
						acc[k][j] = fmaf(dx, dx, acc[k][j]);
						acc[k][j] = fmaf(dy, dy, acc[k][j]);
					}
				}
		}
	}

	// per-thread partial result (expanded: |ref|^2 term minus cross term)
#pragma unroll
	for (int k = 0; k < RO; k++)
#pragma unroll
		for (int j = 0; j < RT; j++)
			if (EXPANDED)
				acc[k][j] = aw[k] - acc[k][j];

	if (G > 1)
	{
		__syncthreads();
		if (grp > 0)
		{
#pragma unroll
			for (int k = 0; k < RO; k++)
#pragma unroll
				for (int j = 0; j < RT; j++)
					s_red[((grp - 1) * RO * RT + k * RT + j) * NT1 + ltid] = acc[k][j];
		}
		__syncthreads();
		if (grp > 0)
			return;
#pragma unroll
		for (int g = 1; g < G; g++)
#pragma unroll
			for (int k = 0; k < RO; k++)
#pragma unroll
				for (int j = 0; j < RT; j++)
					acc[k][j] += s_red[((g - 1) * RO * RT + k * RT + j) * NT1 + ltid];
	}

#pragma unroll
	for (int k = 0; k < RO; k++)
	{
		int o = o0 + to * RO + k;
#pragma unroll
		for (int j = 0; j < RT; j++)
		{
			int t = t0 + tt * RT + j;
			if (o < O && t < T)
			{
				XFLOAT v = acc[k][j];
				if (EXPANDED && blockIdx.y == 0)
					v += Bt[t];
				atomicAdd(&g_diff2s[(size_t)o * T + t], v);
			}
		}
	}
}

/*
 * v3 (default): software-pipelined kernel with a static projection mapping. Same (orientation x translation)
 * register tiling and in-block pixel groups as diff2_coarse_tiled_kernel, plus:
 *  - every thread projects ONE fixed orientation (rotation coefficients kept in registers) for NPROJ fixed pixel
 *    offsets per super-chunk (8 consecutive pixels per 8 lanes); pixel coordinates come from a precomputed table
 *    (no integer division per projection);
 *  - the reduction over pixel groups runs in G-1 rounds through a small shared buffer;
 *  - the texture fetches (projections) of
 * super-chunk n+1 are issued into registers before the FMA loop of super-chunk n, so texture latency/throughput and
 * FP32 work overlap inside every thread; shared memory is double-buffered (one __syncthreads per super-chunk).
 */
template<int RO, int RT, int TO, int TT, int PC, int G, bool EXPANDED, int SRC = 0>
__global__ void __launch_bounds__(TO*TT*G) diff2_coarse_v3_kernel(
		const XFLOAT *__restrict__ g_eulers,
		const float2 *__restrict__ img_t,
		const XFLOAT *__restrict__ fp,
		const XFLOAT *__restrict__ Bt,
		const int *__restrict__ pxy,
		AccProjectorKernel projector,
		XFLOAT *__restrict__ g_diff2s,
		int O, int T, int P, int chunks_per_split, int dbg,
		const float2 *__restrict__ ref_lib = nullptr,
		const __half2 *__restrict__ ref_lib_h = nullptr)
{
	constexpr int NT1 = TO * TT;
	constexpr int NT = NT1 * G;
	constexpr int OB = TO * RO;
	constexpr int TB = TT * RT;
	constexpr int SPC = PC * G;
	constexpr int OBP = OB + 4;
	constexpr int MG = NT / 8 / OB;                   // pixel groups per orientation
	static_assert(NT % (8 * OB) == 0, "NT must be a multiple of 8*OB");
	static_assert(SPC % (8 * MG) == 0, "SPC must be a multiple of 8*MG");
	constexpr int NPROJ = SPC / (8 * MG);             // projections per thread per super-chunk
	constexpr int NIMG = (SPC * TB + NT - 1) / NT;    // translated-image values per thread per super-chunk
	static_assert(SPC % 8 == 0, "G*PC must be a multiple of 8");
	static_assert(OB % 4 == 0, "OB must be a multiple of 4");
	static_assert((OB * SPC) % 32 == 0, "OB*SPC must be a multiple of 32");
	constexpr int BUF_FLOATS = SPC * OBP * 2 + (EXPANDED ? SPC * OBP : 0) + SPC * TB * 2;
	constexpr int MAIN_BYTES = 2 * BUF_FLOATS * 4;
	constexpr int RED_BYTES = NT1 * RO * RT * 4;   // reduction in G-1 rounds
	constexpr int SMEM_BYTES = MAIN_BYTES > RED_BYTES ? MAIN_BYTES : RED_BYTES;

	__shared__ XFLOAT s_e[OB * 6];
	__shared__ __align__(16) unsigned char s_raw[SMEM_BYTES];
	XFLOAT *s_red = reinterpret_cast<XFLOAT *>(s_raw);

	const int tid = threadIdx.x;
	const int grp = tid / NT1;
	const int ltid = tid % NT1;
	const int tt = ltid % TT;
	const int to = ltid / TT;
	const int o0 = blockIdx.x * OB;
	const int t0 = blockIdx.z * TB;

	for (int i = tid; i < OB * 6; i += NT)
	{
		int o = i / 6, k = i % 6;
		int kk = (k >> 1) * 3 + (k & 1);
		s_e[i] = (o0 + o < O) ? g_eulers[(size_t)(o0 + o) * 9 + kk] : (XFLOAT)0;
	}
	__syncthreads();

	XFLOAT acc[RO][RT];
	XFLOAT aw[RO];
#pragma unroll
	for (int k = 0; k < RO; k++)
	{
		aw[k] = 0.f;
#pragma unroll
		for (int j = 0; j < RT; j++)
			acc[k][j] = 0.f;
	}

	const int pbeg = blockIdx.y * chunks_per_split * SPC;
	const int pend = min(P, pbeg + chunks_per_split * SPC);

	float2 pre[NPROJ];
	float2 pim[NIMG];

	const int pq = tid & 7;
	const int ol_me = (tid >> 3) % OB;
	const int mg_me = (tid >> 3) / OB;
	const bool o_ok = (o0 + ol_me < O) && !(dbg & 1);
	XFLOAT me0 = s_e[ol_me * 6 + 0], me1 = s_e[ol_me * 6 + 1], me2 = s_e[ol_me * 6 + 2],
	       me3 = s_e[ol_me * 6 + 3], me4 = s_e[ol_me * 6 + 4], me5 = s_e[ol_me * 6 + 5];
	auto fetch = [&](int pc) {
#pragma unroll
		for (int q = 0; q < NPROJ; q++)
		{
			int pl = (mg_me * NPROJ + q) * 8 + pq;
			int p = pc + pl;
			XFLOAT re = 0.f, im = 0.f;
			if (o_ok && p < pend)
			{
				if (SRC == 0)
				{
					int xy = pxy[p];
					int x = (short)(xy & 0xffff);
					int y = xy >> 16;
					project3D_bf(projector, x, y, me0, me1, me2, me3, me4, me5, re, im);
				}
				else
				{
					float2 v = (SRC == 1)
						? ref_lib[(size_t)(o0 + ol_me) * P + p]
						: __half22float2(ref_lib_h[(size_t)(o0 + ol_me) * P + p]);
					re = v.x;
					im = v.y;
				}
			}
			pre[q] = make_float2(re, im);
		}
#pragma unroll
		for (int q = 0; q < NIMG; q++)
		{
			int i = tid + q * NT;
			int pl = i / TB, tl = i % TB;
			int p = pc + pl, t = t0 + tl;
			pim[q] = ((NIMG * NT == SPC * TB || i < SPC * TB) && p < pend && t < T) ? img_t[(size_t)p * T + t] : make_float2(0.f, 0.f);
		}
	};
	auto store = [&](int pc, int buf) {
		XFLOAT *base = reinterpret_cast<XFLOAT *>(s_raw) + buf * BUF_FLOATS;
		float2 *s_ref = reinterpret_cast<float2 *>(base);
		float2 *s_img = reinterpret_cast<float2 *>(base + SPC * OBP * 2);
		XFLOAT *s_w = base + SPC * OBP * 2 + SPC * TB * 2;
#pragma unroll
		for (int q = 0; q < NPROJ; q++)
		{
			int pl = (mg_me * NPROJ + q) * 8 + pq;
			int p = pc + pl;
			XFLOAT f = (p < pend) ? fp[p] : (XFLOAT)0;
			float2 v = pre[q];
			if (EXPANDED)
				s_w[pl * OBP + ol_me] = f * (v.x * v.x + v.y * v.y);
			else
			{
				v.x *= f;
				v.y *= f;
			}
			s_ref[pl * OBP + ol_me] = v;
		}
#pragma unroll
		for (int q = 0; q < NIMG; q++)
		{
			int i = tid + q * NT;
			if (NIMG * NT == SPC * TB || i < SPC * TB)
				s_img[i] = pim[q];
		}
	};

	if (pbeg < pend)
	{
		fetch(pbeg);
		store(pbeg, 0);
	}
	__syncthreads();
	int buf = 0;
	for (int pc = pbeg; pc < pend; pc += SPC, buf ^= 1)
	{
		const bool more = pc + SPC < pend;
		if (more)
			fetch(pc + SPC);   // texture fetches in flight during the FMA loop below

		const XFLOAT *base = reinterpret_cast<const XFLOAT *>(s_raw) + buf * BUF_FLOATS;
		const float2 *s_ref = reinterpret_cast<const float2 *>(base);
		const float2 *s_img = reinterpret_cast<const float2 *>(base + SPC * OBP * 2);
		const XFLOAT *s_w = base + SPC * OBP * 2 + SPC * TB * 2;
#pragma unroll 2
		for (int pl = grp * PC; pl < grp * PC + PC; pl++)
		{
			float2 r[RO], m[RT];
			const float2 *rp = &s_ref[pl * OBP + to * RO];
			const float2 *mp = &s_img[pl * TB + tt * RT];
			if (RO % 2 == 0)
			{
#pragma unroll
				for (int k = 0; k < RO; k += 2)
				{
					float4 v = *reinterpret_cast<const float4 *>(rp + k);
					r[k] = make_float2(v.x, v.y);
					r[k + 1] = make_float2(v.z, v.w);
				}
			}
			else
			{
#pragma unroll
				for (int k = 0; k < RO; k++)
					r[k] = rp[k];
			}
			if (RT % 2 == 0 && TB % 2 == 0)
			{
#pragma unroll
				for (int j = 0; j < RT; j += 2)
				{
					float4 v = *reinterpret_cast<const float4 *>(mp + j);
					m[j] = make_float2(v.x, v.y);
					m[j + 1] = make_float2(v.z, v.w);
				}
			}
			else
			{
#pragma unroll
				for (int j = 0; j < RT; j++)
					m[j] = mp[j];
			}
			if (EXPANDED)
			{
#pragma unroll
				for (int k = 0; k < RO; k++)
					aw[k] += s_w[pl * OBP + to * RO + k];
			}
#pragma unroll
			for (int k = 0; k < RO; k++)
#pragma unroll
				for (int j = 0; j < RT; j++)
				{
					if (EXPANDED)
					{
						acc[k][j] = fmaf(r[k].x, m[j].x, acc[k][j]);
						acc[k][j] = fmaf(r[k].y, m[j].y, acc[k][j]);
					}
					else
					{
						XFLOAT dx = r[k].x - m[j].x;
						XFLOAT dy = r[k].y - m[j].y;
						acc[k][j] = fmaf(dx, dx, acc[k][j]);
						acc[k][j] = fmaf(dy, dy, acc[k][j]);
					}
				}
		}
		if (more)
			store(pc + SPC, buf ^ 1);
		__syncthreads();
	}

#pragma unroll
	for (int k = 0; k < RO; k++)
#pragma unroll
		for (int j = 0; j < RT; j++)
			if (EXPANDED)
				acc[k][j] = aw[k] - acc[k][j];

	if (G > 1)
	{
		// s_red aliases the buffers: the loop ended with __syncthreads(), so all reads are done
		for (int g = 1; g < G; g++)
		{
			if (grp == g)
			{
#pragma unroll
				for (int k = 0; k < RO; k++)
#pragma unroll
					for (int j = 0; j < RT; j++)
						s_red[(k * RT + j) * NT1 + ltid] = acc[k][j];
			}
			__syncthreads();
			if (grp == 0)
			{
#pragma unroll
				for (int k = 0; k < RO; k++)
#pragma unroll
					for (int j = 0; j < RT; j++)
						acc[k][j] += s_red[(k * RT + j) * NT1 + ltid];
			}
			__syncthreads();
		}
		if (grp > 0)
			return;
	}

#pragma unroll
	for (int k = 0; k < RO; k++)
	{
		int o = o0 + to * RO + k;
#pragma unroll
		for (int j = 0; j < RT; j++)
		{
			int t = t0 + tt * RT + j;
			if (o < O && t < T)
			{
				XFLOAT v = acc[k][j];
				if (EXPANDED && blockIdx.y == 0)
					v += Bt[t];
				atomicAdd(&g_diff2s[(size_t)o * T + t], v);
			}
		}
	}
}


// kernel selection: V = 0 tiled (v1/v2), 2 = v3
template<int V, int RO, int RT, int TO, int TT, int PC, int G, bool EXPANDED, int SRC = 0> struct KSel;
template<int RO, int RT, int TO, int TT, int PC, int G, bool EXPANDED, int SRC> struct KSel<0, RO, RT, TO, TT, PC, G, EXPANDED, SRC>
{
	static constexpr auto fn = diff2_coarse_tiled_kernel<RO, RT, TO, TT, PC, G, EXPANDED>;
	static void launch(dim3 grid, int nt, cudaStream_t st, const XFLOAT *e, const float2 *it, const XFLOAT *fp, const XFLOAT *Bt, const int *pxy,
			AccProjectorKernel &pk, XFLOAT *d, int O, int T, int P, int cps, int dbg,
			const float2 *rl = nullptr, const __half2 *rh = nullptr)
	{ fn<<<grid, nt, 0, st>>>(e, it, fp, Bt, pk, d, O, T, P, cps, dbg); }
};
template<int RO, int RT, int TO, int TT, int PC, int G, bool EXPANDED, int SRC> struct KSel<2, RO, RT, TO, TT, PC, G, EXPANDED, SRC>
{
	static constexpr auto fn = diff2_coarse_v3_kernel<RO, RT, TO, TT, PC, G, EXPANDED, SRC>;
	static void launch(dim3 grid, int nt, cudaStream_t st, const XFLOAT *e, const float2 *it, const XFLOAT *fp, const XFLOAT *Bt, const int *pxy,
			AccProjectorKernel &pk, XFLOAT *d, int O, int T, int P, int cps, int dbg,
			const float2 *rl = nullptr, const __half2 *rh = nullptr)
	{ fn<<<grid, nt, 0, st>>>(e, it, fp, Bt, pxy, pk, d, O, T, P, cps, dbg, rl, rh); }
};

inline int numSMs()
{
	static int n = 0;
	if (n == 0)
	{
		int dev = 0;
		cudaGetDevice(&dev);
		cudaDeviceGetAttribute(&n, cudaDevAttrMultiProcessorCount, dev);
		if (n <= 0) n = 1;
	}
	return n;
}

template<int RO, int RT, int TO, int TT, int PC, int G, int PIPE, bool EXPANDED, int SRC = 0>
void launchCfg(const XFLOAT *eulers, const float2 *img_t, const XFLOAT *fp, const XFLOAT *Bt, const int *pxy,
		AccProjectorKernel &projector, XFLOAT *diff2s, int O, int T, int P, cudaStream_t stream,
		const float2 *ref_lib = nullptr, const __half2 *ref_lib_h = nullptr)
{
	constexpr int NT = TO * TT * G, OB = TO * RO, TB = TT * RT, SPC = PC * G;
	static int bps = 0;
	if (bps == 0)
	{
		auto kfn = KSel<PIPE, RO, RT, TO, TT, PC, G, EXPANDED, SRC>::fn;
		if (envInt("RELION_D2C_CARVEOUT", -1) >= 0)
			cudaFuncSetAttribute(kfn, cudaFuncAttributePreferredSharedMemoryCarveout, envInt("RELION_D2C_CARVEOUT", -1));
		cudaOccupancyMaxActiveBlocksPerMultiprocessor(&bps, kfn, NT, 0);
		if (bps <= 0) bps = 1;
	}
	int gx = (O + OB - 1) / OB;
	int gz = (T + TB - 1) / TB;
	int chunks = (P + SPC - 1) / SPC;
	int base = gx * gz;
	int target = 2 * numSMs() * bps;             // aim for ~2 full waves
	int ksplit = forcedKsplit() > 0 ? forcedKsplit() : (target + base - 1) / base;
	int maxsplit = (chunks + 1) / 2;              // keep >= 2 super-chunks per split
	if (ksplit > maxsplit) ksplit = maxsplit;
	if (ksplit < 1) ksplit = 1;
	int cps = (chunks + ksplit - 1) / ksplit;
	ksplit = (chunks + cps - 1) / cps;
	dim3 grid(gx, ksplit, gz);
	KSel<PIPE, RO, RT, TO, TT, PC, G, EXPANDED, SRC>::launch(grid, NT, stream,
			eulers, img_t, fp, Bt, pxy, projector, diff2s, O, T, P, cps, dbgMode(), ref_lib, ref_lib_h);
}

template<bool EXPANDED>
void launchAll(int cfg, const XFLOAT *eulers, const float2 *img_t, const XFLOAT *fp, const XFLOAT *Bt, const int *pxy,
		AccProjectorKernel &projector, XFLOAT *diff2s, int O, int T, int P, cudaStream_t stream)
{
	if (cfg < 0)
		cfg = (T <= 9) ? 57 : 50;   // v3 kernel; translations beyond 21 are tiled over gridDim.z
	switch (cfg)
	{
#define D2C_CFG(n, RO, RT, TO, TT, PC, G) case n: launchCfg<RO, RT, TO, TT, PC, G, 0, EXPANDED>(eulers, img_t, fp, Bt, pxy, projector, diff2s, O, T, P, stream); break;
#define D2C_VCFG(n, RO, RT, TO, TT, PC, G) case n: launchCfg<RO, RT, TO, TT, PC, G, 2, EXPANDED>(eulers, img_t, fp, Bt, pxy, projector, diff2s, O, T, P, stream); break;
	//          RO RT  TO TT  PC  G      block tile (orient x trans), threads
	D2C_CFG( 0, 4, 5, 16, 8, 32, 1)   // 64 x 40, 128
	D2C_CFG( 1, 8, 5, 16, 8, 16, 1)   // 128 x 40, 128
	D2C_CFG( 2, 4, 5, 16, 8, 16, 2)   // 64 x 40, 256
	D2C_CFG( 3, 2, 9, 64, 1, 16, 1)   // 128 x 9, 64
	D2C_CFG( 4, 4, 3, 32, 3, 16, 1)   // 128 x 9, 96
	D2C_CFG( 5, 3, 3, 16, 3,  8, 4)   // 48 x 9, 192
	D2C_CFG( 6, 2, 3, 16, 3,  8, 8)   // 32 x 9, 384
	D2C_CFG( 7, 4, 3, 16, 3,  8, 4)   // 64 x 9, 192
	D2C_CFG( 8, 4, 3, 16, 7, 16, 1)   // 64 x 21, 112
	D2C_CFG( 9, 3, 3, 16, 7,  8, 4)   // 48 x 21, 448
	D2C_CFG(10, 4, 7, 32, 3, 16, 1)   // 128 x 21, 96
	D2C_CFG(11, 3, 3, 16, 7, 16, 2)   // 48 x 21, 224
	D2C_CFG(12, 2, 3, 16, 7,  8, 4)   // 32 x 21, 448
	D2C_CFG(13, 3, 7, 16, 3,  8, 4)   // 48 x 21, 192
	D2C_CFG(14, 3, 7, 16, 3,  8, 6)   // 48 x 21, 288
	D2C_CFG(15, 4, 3, 16, 7, 16, 2)   // 64 x 21, 224
	D2C_CFG(16, 3, 3, 16, 7,  8, 6)   // 48 x 21, 672
	D2C_CFG(17, 3, 3, 16, 7,  8, 7)   // 48 x 21, 784
	D2C_CFG(18, 3, 3, 16, 3,  4, 16)  // 48 x 9, 768
	D2C_CFG(19, 4, 3, 16, 3,  4, 12)  // 64 x 9, 576
	D2C_CFG(20, 3, 3, 16, 3,  4, 8)   // 48 x 9, 384
	D2C_CFG(21, 3, 3, 16, 3,  8, 8)   // 48 x 9, 384 (PC 8)
	D2C_CFG(22, 2, 3, 16, 7,  8, 6)   // 32 x 21, 672
	D2C_CFG(23, 3, 7, 16, 3,  4, 12)  // 48 x 21, 576
	// v3: NT must be a multiple of 8*OB, G*PC a multiple of 8*NT/(8*OB)
	D2C_VCFG(50, 3, 7, 16, 3,  3, 8)  // 48 x 21, 384, SPC 24, NPROJ 3
	D2C_VCFG(51, 3, 7, 16, 3,  2, 8)  // 48 x 21, 384, SPC 16, NPROJ 2
	D2C_VCFG(52, 3, 7, 16, 3,  1, 16) // 48 x 21, 768, SPC 16, NPROJ 1
	D2C_VCFG(53, 3, 7, 16, 3,  1, 8)  // 48 x 21, 384, SPC 8, NPROJ 1
	D2C_VCFG(54, 3, 3, 16, 3,  4, 8)  // 48 x 9, 384, SPC 32, NPROJ 4
	D2C_VCFG(55, 3, 3, 16, 3,  2, 8)  // 48 x 9, 384, SPC 16, NPROJ 2
	D2C_VCFG(56, 3, 3, 16, 3,  2, 16) // 48 x 9, 768, SPC 32, NPROJ 2
	D2C_VCFG(57, 3, 3, 16, 3,  3, 8)  // 48 x 9, 384, SPC 24, NPROJ 3
#undef D2C_CFG
#undef D2C_VCFG
	default: launchCfg<4, 5, 16, 8, 32, 1, 0, EXPANDED>(eulers, img_t, fp, Bt, pxy, projector, diff2s, O, T, P, stream); break;
	}
}

inline void prepare(XFLOAT *scratch, const XFLOAT *trans_x, const XFLOAT *trans_y,
		const XFLOAT *g_real, const XFLOAT *g_imag, const XFLOAT *g_corr,
		int T, int P, const AccProjectorKernel &projector, cudaStream_t stream, bool expanded)
{
	float2 *img_t = reinterpret_cast<float2 *>(scratch);
	XFLOAT *fp = scratch + 2 * (size_t)T * P;
	int *pxy = reinterpret_cast<int *>(fp + P);
	XFLOAT *Bt = fp + 2 * (size_t)P;
	int blocks = (P + 127) / 128;
	if (expanded)
	{
		cudaMemsetAsync(Bt, 0, sizeof(XFLOAT) * T, stream);
		prep_kernel<true><<<blocks, 128, 0, stream>>>(trans_x, trans_y, g_real, g_imag, g_corr, img_t, fp, Bt, pxy,
				T, P, projector.imgX, projector.imgY, projector.maxR);
	}
	else
		prep_kernel<false><<<blocks, 128, 0, stream>>>(trans_x, trans_y, g_real, g_imag, g_corr, img_t, fp, Bt, pxy,
				T, P, projector.imgX, projector.imgY, projector.maxR);
}

/* Returns true if the tiled kernel handled the call. */
inline bool run(XFLOAT *scratch, AccProjectorKernel &projector,
		const XFLOAT *trans_x, const XFLOAT *trans_y,
		const XFLOAT *corr_img, const XFLOAT *Fimg_real, const XFLOAT *Fimg_imag,
		const XFLOAT *eulers, XFLOAT *diff2s,
		unsigned long orientation_num, unsigned long translation_num, unsigned long image_size,
		cudaStream_t stream)
{
	int mode = impl();
	if (mode <= 0 || scratch == nullptr || orientation_num == 0)
		return false;
	if (envInt("RELION_D2C_VERBOSE", 0))
	{
		static std::mutex m; static int nprint = 0;
		std::lock_guard<std::mutex> lk(m);
		if (nprint++ < 5)
			fprintf(stderr, "D2C O=%lu T=%lu P=%lu imgX=%d imgY=%d maxR=%d mdlX=%d mdlXY=%d mdlZ=%d initY=%d initZ=%d pad=%g\n",
				orientation_num, translation_num, image_size, projector.imgX, projector.imgY, projector.maxR,
				projector.mdlX, projector.mdlXY, projector.mdlZ, projector.mdlInitY, projector.mdlInitZ, (double)projector.padding_factor);
	}
	bool expanded = (mode == 2);
	int O = (int)orientation_num, T = (int)translation_num, P = (int)image_size;
	prepare(scratch, trans_x, trans_y, Fimg_real, Fimg_imag, corr_img, T, P, projector, stream, expanded);
	const float2 *img_t = reinterpret_cast<const float2 *>(scratch);
	const XFLOAT *fp = scratch + 2 * (size_t)T * P;
	const int *pxy = reinterpret_cast<const int *>(fp + P);
	const XFLOAT *Bt = fp + 2 * (size_t)P;
	if (expanded)
		launchAll<true>(forcedCfg(), eulers, img_t, fp, Bt, pxy, projector, diff2s, O, T, P, stream);
	else
		launchAll<false>(forcedCfg(), eulers, img_t, fp, Bt, pxy, projector, diff2s, O, T, P, stream);
	return true;
}

/* Launch the projection-library build kernel (fmt: 1 = fp32/float2, 2 = fp16/__half2). */
inline void buildProjLib(void *ref_lib, int fmt, const XFLOAT *eulers, const AccProjectorKernel &projector, int O, int P, cudaStream_t stream)
{
	size_t n = (size_t)O * P;
	int threads = 256;
	int blocks = (int)((n + threads - 1) / threads);
	int cap = 8 * numSMs() * 32;   // grid-stride: a few waves to fill the GPU
	if (blocks > cap) blocks = cap;
	if (fmt == 1)
		projlib_build_kernel<0><<<blocks, threads, 0, stream>>>(eulers, projector, ref_lib, O, P, (int)n);
	else
		projlib_build_kernel<1><<<blocks, threads, 0, stream>>>(eulers, projector, ref_lib, O, P, (int)n);
}

/* Projection-library diff2: same tiled/pipelined v3 kernel, but reads the precomputed raw projected
 * references from ref_lib instead of doing texture projection. fmt: 1 = FP32 (float2), 2 = FP16 (half2). */
inline bool runLib(const void *ref_lib, int fmt, XFLOAT *scratch, AccProjectorKernel &projector,
		const XFLOAT *trans_x, const XFLOAT *trans_y,
		const XFLOAT *corr_img, const XFLOAT *Fimg_real, const XFLOAT *Fimg_imag,
		const XFLOAT *eulers, XFLOAT *diff2s,
		unsigned long orientation_num, unsigned long translation_num, unsigned long image_size,
		cudaStream_t stream)
{
	int O = (int)orientation_num, T = (int)translation_num, P = (int)image_size;
	prepare(scratch, trans_x, trans_y, Fimg_real, Fimg_imag, corr_img, T, P, projector, stream, false);
	const float2 *img_t = reinterpret_cast<const float2 *>(scratch);
	const XFLOAT *fp = scratch + 2 * (size_t)T * P;
	const int *pxy = reinterpret_cast<const int *>(fp + P);
	const XFLOAT *Bt = fp + 2 * (size_t)P;
	const float2 *rl = (fmt == 1) ? reinterpret_cast<const float2 *>(ref_lib) : nullptr;
	const __half2 *rh = (fmt == 2) ? reinterpret_cast<const __half2 *>(ref_lib) : nullptr;
	bool small_t = (T <= 9);
	if (fmt == 1)
	{
		if (small_t) launchCfg<3, 3, 16, 3, 3, 8, 2, false, 1>(eulers, img_t, fp, Bt, pxy, projector, diff2s, O, T, P, stream, rl, rh);
		else         launchCfg<3, 7, 16, 3, 3, 8, 2, false, 1>(eulers, img_t, fp, Bt, pxy, projector, diff2s, O, T, P, stream, rl, rh);
	}
	else
	{
		if (small_t) launchCfg<3, 3, 16, 3, 3, 8, 2, false, 2>(eulers, img_t, fp, Bt, pxy, projector, diff2s, O, T, P, stream, rl, rh);
		else         launchCfg<3, 7, 16, 3, 3, 8, 2, false, 2>(eulers, img_t, fp, Bt, pxy, projector, diff2s, O, T, P, stream, rl, rh);
	}
	return true;
}

/* ---------------- debug comparison against the original kernel (RELION_D2C_CHECK=1) ---------------- */
struct CheckStats
{
	std::mutex mtx;
	long calls = 0, values = 0;
	double max_abs = 0, max_rel = 0;          // on raw diff2 values
	double max_abs_rel_to_min = 0;            // on diff2 - min(diff2) (what the weights see), all values
	double max_abs_rel_to_min_sig = 0;        // same, only where orig - min < 30 (non-negligible weights)
	double sum_abs = 0;
	double max_val = 0;
	~CheckStats()
	{
		if (calls)
			fprintf(stderr, "D2C_CHECK impl=%d calls=%ld values=%ld max_abs=%.6g max_rel=%.6g mean_abs=%.6g "
					"max_abs(d2-min)=%.6g max_abs(d2-min | d2-min<30)=%.6g max_diff2=%.6g\n",
					impl(), calls, values, max_abs, max_rel, sum_abs / (double)values,
					max_abs_rel_to_min, max_abs_rel_to_min_sig, max_val);
	}
};
inline CheckStats &checkStats() { static CheckStats s; return s; }

inline void compare(const XFLOAT *d_orig, const XFLOAT *d_new, size_t n, cudaStream_t stream)
{
	std::vector<XFLOAT> a(n), b(n);
	cudaMemcpyAsync(a.data(), d_orig, n * sizeof(XFLOAT), cudaMemcpyDeviceToHost, stream);
	cudaMemcpyAsync(b.data(), d_new, n * sizeof(XFLOAT), cudaMemcpyDeviceToHost, stream);
	cudaStreamSynchronize(stream);
	double mina = 1e300, minb = 1e300;
	for (size_t i = 0; i < n; i++) { mina = std::min(mina, (double)a[i]); minb = std::min(minb, (double)b[i]); }
	double mabs = 0, mrel = 0, mmin = 0, mmins = 0, sabs = 0, mval = 0;
	for (size_t i = 0; i < n; i++)
	{
		double d = fabs((double)a[i] - (double)b[i]);
		if (d > 0.05 && envInt("RELION_D2C_CHECKPRINT", 0))
		{
			static std::atomic<int> np(0);
			if (np++ < 40) fprintf(stderr, "D2C_DEV n=%zu i=%zu orig=%.6f new=%.6f\n", n, i, (double)a[i], (double)b[i]);
		}
		mabs = std::max(mabs, d);
		sabs += d;
		mval = std::max(mval, fabs((double)a[i]));
		if (a[i] != 0) mrel = std::max(mrel, d / fabs((double)a[i]));
		double dm = fabs(((double)a[i] - mina) - ((double)b[i] - minb));
		mmin = std::max(mmin, dm);
		if ((double)a[i] - mina < 30.) mmins = std::max(mmins, dm);
	}
	CheckStats &s = checkStats();
	std::lock_guard<std::mutex> lk(s.mtx);
	s.calls++; s.values += n; s.sum_abs += sabs;
	s.max_abs = std::max(s.max_abs, mabs); s.max_rel = std::max(s.max_rel, mrel);
	s.max_abs_rel_to_min = std::max(s.max_abs_rel_to_min, mmin);
	s.max_abs_rel_to_min_sig = std::max(s.max_abs_rel_to_min_sig, mmins);
	s.max_val = std::max(s.max_val, mval);
}

} // namespace d2c_tiled

#endif
