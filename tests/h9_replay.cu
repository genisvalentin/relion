// H9 step 1 (replay falsifier): BP9's tile/shared-hash back-projection with int32 fixed-point shared accumulators
// (native ATOMS.ADD on sm_89) vs the production BP8 kernel, on captured calls (RELION_BP8_DUMP files).
//  - accuracy: BP8 and H9 accumulated over all dumps vs a double-precision host reference (bp8_accum formula);
//  - speed: mean kernel time per dump over REPS repetitions (cudaEvent), H9 vs BP8 with production grid shapes.
// Fixed-point scale per block and component: S = 2^floor(log2(2^(30-H) / B)), B = bound of any voxel's tile sum:
//   data:   B_d = sum_{p in tile} |img_p| * m_p      (|translated pixel| = |img_p|, trilinear fractions sum to 1,
//   weight: B_w = sum_{p in tile} |ctf_p| * m_p       normalised significant weights of a particle sum to <= 1)
//   with m_p = Minvsigma2_p (CTF premultiplied) or |ctf_p| * Minvsigma2_p.  H = headroom bits (env H9_HEADROOM, default 1).
// usage: h9_replay REPS dump1 [dump2 ...]
#include "src/acc/acc_ptr.h"
#include "src/acc/acc_projector.h"
#include "src/acc/acc_projectorkernel_impl.h"
#include "src/acc/cuda/cuda_kernels/BP.cuh"
#include <cstdio>
#include <cmath>
#include <vector>
#include <string>
#include <algorithm>

#define H9_TW 16
#define H9_TH 8
#define H9_THREADS (H9_TW * H9_TH)
#define H9_HASH_LOG2 11
#define H9_HASH (1u << H9_HASH_LOG2)
#define H9_PROBES 32
#define H9_EMPTY 0xffffffffu

__device__ unsigned long long g_h9_fallback;   // corners that found no hash slot (went to global float atomics)

__device__ __forceinline__ void h9_add_cell(unsigned i000, unsigned mdl_x, unsigned mdl_xy,
		const float *acc_r, const float *acc_i, const float *acc_w, float Sd, float Sw,
		unsigned *s_key, int *s_vr, int *s_vi, int *s_vw, float *g_r, float *g_i, float *g_w)
{
	const unsigned i010 = i000 + mdl_x, i100 = i000 + mdl_xy, i110 = i100 + mdl_x;
	const unsigned idx[8] = { i000, i000 + 1, i010, i010 + 1, i100, i100 + 1, i110, i110 + 1 };
#pragma unroll
	for (int k = 0; k < 8; k++)
	{
		const unsigned v = idx[k];
		unsigned h = (v * 2654435761u) >> (32 - H9_HASH_LOG2);
		bool done = false;
		for (int probe = 0; probe < H9_PROBES; probe++)
		{
			unsigned key = ((volatile unsigned *)s_key)[h];
			if (key == H9_EMPTY)
				key = atomicCAS(&s_key[h], H9_EMPTY, v);
			if (key == H9_EMPTY || key == v)
			{
				atomicAdd(&s_vr[h], __float2int_rn(acc_r[k] * Sd));
				atomicAdd(&s_vi[h], __float2int_rn(acc_i[k] * Sd));
				atomicAdd(&s_vw[h], __float2int_rn(acc_w[k] * Sw));
				done = true;
				break;
			}
			h = (h + 1) & (H9_HASH - 1);
		}
		if (!done)
		{
			atomicAdd(&g_r[v], acc_r[k]); atomicAdd(&g_i[v], acc_i[k]); atomicAdd(&g_w[v], acc_w[k]);
			atomicAdd(&g_h9_fallback, 1ull);
		}
	}
}

template < bool CTF_PREMULTIPLIED >
__global__ void __launch_bounds__(H9_THREADS) h9_backproject(
		const float * __restrict__ g_img_real, const float * __restrict__ g_img_imag,
		const float * __restrict__ g_trans_x, const float * __restrict__ g_trans_y,
		const float * __restrict__ g_weights, const float * __restrict__ g_Minvsigma2s, const float * __restrict__ g_ctfs,
		unsigned translation_num, unsigned orientation_num, float significant_weight, float weight_norm,
		const float * __restrict__ g_eulers, float *g_model_real, float *g_model_imag, float *g_model_weight,
		int max_r2, float padding_factor, unsigned img_x, unsigned img_y, unsigned img_xy,
		unsigned mdl_x, unsigned mdl_y, int mdl_inity, int mdl_initz, int headroom)
{
	__shared__ float s_pw[BP8_CAP_PAIRS], s_ptx[BP8_CAP_PAIRS], s_pty[BP8_CAP_PAIRS];
	__shared__ unsigned s_po[BP8_CAP_PAIRS];
	__shared__ float s_eul[BP8_MAX_ROUND_ORI * 6];
	__shared__ unsigned s_wc[H9_THREADS / 32];
	__shared__ unsigned s_key[H9_HASH];
	__shared__ int s_vr[H9_HASH], s_vi[H9_HASH], s_vw[H9_HASH];
	__shared__ float s_bd[H9_THREADS / 32], s_bw[H9_THREADS / 32];
	__shared__ unsigned s_n;

	const unsigned tid = threadIdx.x;
	const unsigned lane = tid & 31u, warp = tid >> 5;
	const unsigned tiles_x = (img_x + H9_TW - 1) / H9_TW;
	const unsigned gx = (blockIdx.x % tiles_x) * H9_TW + tid % H9_TW;
	const unsigned gy = (blockIdx.x / tiles_x) * H9_TH + tid / H9_TW;
	const bool in_img = gx < img_x && gy < img_y;
	const unsigned px = in_img ? gy * img_x + gx : 0u;
	const int x = px % img_x;
	int y = px / img_x;
	if (y > (int)(img_y / 2)) y = y - img_y;

	const int max_r2_vol = max_r2 * padding_factor * padding_factor;
	const bool maybe_inside = in_img &&
			(float)(x * x + y * y) * padding_factor * padding_factor <= (float)max_r2_vol * 1.001f + 2.f;
	if (!__syncthreads_or(maybe_inside))
		return;
	for (unsigned e = tid; e < H9_HASH; e += H9_THREADS) { s_key[e] = H9_EMPTY; s_vr[e] = 0; s_vi[e] = 0; s_vw[e] = 0; }

	float img_real = 0.f, img_imag = 0.f, minvsigma2 = 0.f, ctf = 0.f;
	if (in_img) { img_real = g_img_real[px]; img_imag = g_img_imag[px]; minvsigma2 = g_Minvsigma2s[px]; ctf = g_ctfs[px]; }
	// per-block bounds -> power-of-two scales
	const float m = CTF_PREMULTIPLIED ? fabsf(minvsigma2) : fabsf(ctf) * fabsf(minvsigma2);
	float bd = maybe_inside ? sqrtf(img_real * img_real + img_imag * img_imag) * m : 0.f;
	float bw = maybe_inside ? fabsf(ctf) * m : 0.f;
	for (int o = 16; o > 0; o >>= 1) { bd += __shfl_xor_sync(0xffffffffu, bd, o); bw += __shfl_xor_sync(0xffffffffu, bw, o); }
	if (lane == 0) { s_bd[warp] = bd; s_bw[warp] = bw; }
	__syncthreads();
	bd = 0.f; bw = 0.f;
	for (unsigned w = 0; w < H9_THREADS / 32; w++) { bd += s_bd[w]; bw += s_bw[w]; }
	bd *= 1.0001f; bw *= 1.0001f;   // float rounding of the bound itself
	const float lim = ldexpf(1.f, 30 - headroom);
	const float Sd = bd > 0.f ? exp2f(floorf(log2f(lim / bd))) : 1.f, Sw = bw > 0.f ? exp2f(floorf(log2f(lim / bw))) : 1.f;
	const unsigned mdl_xy = mdl_x * mdl_y;

	bool have = false; unsigned cur = 0;
	float acc_r[8], acc_i[8], acc_w[8];
#pragma unroll
	for (int k = 0; k < 8; k++) { acc_r[k] = 0.f; acc_i[k] = 0.f; acc_w[k] = 0.f; }
	bool have2 = false; unsigned cur2 = 0;
	float acc2_r[8], acc2_i[8], acc2_w[8];
#pragma unroll
	for (int k = 0; k < 8; k++) { acc2_r[k] = 0.f; acc2_i[k] = 0.f; acc2_w[k] = 0.f; }

	const unsigned ori_begin = (unsigned)(((unsigned long long)orientation_num * blockIdx.y) / gridDim.y);
	const unsigned ori_end   = (unsigned)(((unsigned long long)orientation_num * (blockIdx.y + 1)) / gridDim.y);
	unsigned round_ori = BP8_CAP_PAIRS / translation_num;
	if (round_ori < 1) round_ori = 1;
	if (round_ori > BP8_MAX_ROUND_ORI) round_ori = BP8_MAX_ROUND_ORI;
	for (unsigned o0 = ori_begin; o0 < ori_end; o0 += round_ori)
	{
		const unsigned o1 = min(ori_end, o0 + round_ori);
		const unsigned nflat = (o1 - o0) * translation_num;
		if (tid == 0) s_n = 0;
		for (unsigned e = tid; e < (o1 - o0) * 6; e += H9_THREADS)
		{
			const unsigned oo = e / 6, c = e % 6;
			s_eul[e] = g_eulers[(size_t)(o0 + oo) * 9 + (c < 2 ? c : (c < 4 ? c + 1 : c + 2))];
		}
		__syncthreads();
		for (unsigned f0 = 0; f0 < nflat; f0 += H9_THREADS)
		{
			const unsigned f = f0 + tid;
			float w = 0.f; bool sig = false;
			if (f < nflat) { w = g_weights[(size_t)o0 * translation_num + f]; sig = (w >= significant_weight); }
			const unsigned mask = __ballot_sync(0xffffffffu, sig);
			if (lane == 0) s_wc[warp] = __popc(mask);
			__syncthreads();
			unsigned off = s_n;
			for (unsigned ww = 0; ww < warp; ww++) off += s_wc[ww];
			if (sig)
			{
				const unsigned pos = off + __popc(mask & ((1u << lane) - 1u));
				const unsigned itrans = f % translation_num;
				s_pw[pos] = w / weight_norm; s_ptx[pos] = g_trans_x[itrans]; s_pty[pos] = g_trans_y[itrans];
				s_po[pos] = f / translation_num;
			}
			__syncthreads();
			if (tid == 0) { unsigned t = 0; for (unsigned ww = 0; ww < H9_THREADS / 32; ww++) t += s_wc[ww]; s_n += t; }
			__syncthreads();
		}
		const unsigned n = s_n;
		unsigned i = 0;
		while (i < n)
		{
			const unsigned o = s_po[i];
			unsigned i_end = i + 1;
			while (i_end < n && s_po[i_end] == o) i_end++;
			bool contrib = false; unsigned base = 0;
			float d_r = 0.f, d_i = 0.f, d_w = 0.f, fx = 0.f, fy = 0.f, fz = 0.f;
			if (maybe_inside)
			{
				const float e0 = s_eul[o*6+0], e1 = s_eul[o*6+1], e3 = s_eul[o*6+2], e4 = s_eul[o*6+3], e6 = s_eul[o*6+4], e7 = s_eul[o*6+5];
				float xp = (e0 * x + e1 * y) * padding_factor, yp = (e3 * x + e4 * y) * padding_factor, zp = (e6 * x + e7 * y) * padding_factor;
				if ((xp * xp + yp * yp + zp * zp) <= max_r2_vol)
				{
					float Fweight = 0.f, real = 0.f, imag = 0.f;
					for (unsigned j = i; j < i_end; j++)
					{
						float weight;
						if (CTF_PREMULTIPLIED) { weight = s_pw[j] * minvsigma2; Fweight += weight * ctf; }
						else { weight = s_pw[j] * ctf * minvsigma2; Fweight += weight * ctf; }
						float temp_real, temp_imag;
						translatePixel(x, y, s_ptx[j], s_pty[j], img_real, img_imag, temp_real, temp_imag);
						real += temp_real * weight; imag += temp_imag * weight;
					}
					if (Fweight > 0.f)
					{
						if (xp < 0.f) { xp = -xp; yp = -yp; zp = -zp; imag = -imag; }
						int x0 = floorf(xp); fx = xp - x0;
						int y0 = floorf(yp); fy = yp - y0; y0 -= mdl_inity;
						int z0 = floorf(zp); fz = zp - z0; z0 -= mdl_initz;
						base = z0 * mdl_xy + y0 * mdl_x + x0;
						d_r = real; d_i = imag; d_w = Fweight; contrib = true;
					}
				}
			}
			if (contrib)
			{
				const float mfx = 1.f - fx, mfy = 1.f - fy, mfz = 1.f - fz;
				const float dd[8] = { mfz * mfy * mfx, mfz * mfy * fx, mfz * fy * mfx, mfz * fy * fx,
				                      fz * mfy * mfx,  fz * mfy * fx,  fz * fy * mfx,  fz * fy * fx };
				if (have2 && base == cur2 && base != cur)
				{
#pragma unroll
					for (int k = 0; k < 8; k++) { acc2_r[k] += dd[k] * d_r; acc2_i[k] += dd[k] * d_i; acc2_w[k] += dd[k] * d_w; }
				}
				else
				{
					if (have && base != cur)
					{
						if (have2) h9_add_cell(cur2, mdl_x, mdl_xy, acc2_r, acc2_i, acc2_w, Sd, Sw, s_key, s_vr, s_vi, s_vw, g_model_real, g_model_imag, g_model_weight);
#pragma unroll
						for (int k = 0; k < 8; k++) { acc2_r[k] = acc_r[k]; acc2_i[k] = acc_i[k]; acc2_w[k] = acc_w[k]; acc_r[k] = 0.f; acc_i[k] = 0.f; acc_w[k] = 0.f; }
						cur2 = cur; have2 = true;
					}
#pragma unroll
					for (int k = 0; k < 8; k++) { acc_r[k] += dd[k] * d_r; acc_i[k] += dd[k] * d_i; acc_w[k] += dd[k] * d_w; }
					cur = base; have = true;
				}
			}
			i = i_end;
		}
		__syncthreads();
	}
	if (have) h9_add_cell(cur, mdl_x, mdl_xy, acc_r, acc_i, acc_w, Sd, Sw, s_key, s_vr, s_vi, s_vw, g_model_real, g_model_imag, g_model_weight);
	if (have2) h9_add_cell(cur2, mdl_x, mdl_xy, acc2_r, acc2_i, acc2_w, Sd, Sw, s_key, s_vr, s_vi, s_vw, g_model_real, g_model_imag, g_model_weight);
	__syncthreads();
	const float iSd = 1.f / Sd, iSw = 1.f / Sw;   // exact: powers of two
	for (unsigned e = tid; e < H9_HASH; e += H9_THREADS)
	{
		const unsigned v = s_key[e];
		if (v != H9_EMPTY)
		{
			if (s_vr[e]) atomicAdd(&g_model_real[v], (float)s_vr[e] * iSd);
			if (s_vi[e]) atomicAdd(&g_model_imag[v], (float)s_vi[e] * iSd);
			if (s_vw[e]) atomicAdd(&g_model_weight[v], (float)s_vw[e] * iSw);
		}
	}
}

struct Dump { unsigned img_x, img_y, T, O, mdl_x, mdl_y, mdl_z; int max_r2, initY, initZ; bool prem; float sc[3]; std::vector<float> h; };

static bool readDump(const char *fn, Dump &D)
{
	FILE *f = fopen(fn, "rb"); if (!f) return false;
	long hd[12];
	if (fread(hd, sizeof(long), 12, f) != 12 || fread(D.sc, 4, 3, f) != 3) { fclose(f); return false; }
	D.img_x = hd[0]; D.img_y = hd[1]; D.T = hd[2]; D.O = hd[3]; D.max_r2 = hd[4];
	D.mdl_x = hd[5]; D.mdl_y = hd[6]; D.mdl_z = hd[7]; D.initY = hd[8]; D.initZ = hd[9]; D.prem = hd[10];
	const size_t np = (size_t)D.img_x * D.img_y, nw = (size_t)D.O * D.T;
	D.h.resize(np * 4 + 2 * D.T + nw + 9 * D.O);
	const bool ok = fread(D.h.data(), 4, D.h.size(), f) == D.h.size();
	fclose(f);
	return ok;
}

// double reference (bp8_accum formula)
static void refAccumulate(const Dump &D, std::vector<double> *R)
{
	const size_t np = (size_t)D.img_x * D.img_y, nw = (size_t)D.O * D.T;
	const float *hre = D.h.data(), *him = hre + np, *hmis = hre + 2 * np, *hctf = hre + 3 * np, *htx = hre + 4 * np, *hty = htx + D.T, *hw = hty + D.T, *heu = hw + nw;
	const double mr2 = (double)D.max_r2 * D.sc[2] * D.sc[2];
	for (unsigned o = 0; o < D.O; o++)
	{
		bool any = false; for (unsigned t = 0; t < D.T; t++) if (hw[o * D.T + t] >= D.sc[0]) { any = true; break; }
		if (!any) continue;
		const float *e = heu + 9 * o;
		for (size_t p = 0; p < np; p++)
		{
			const int x = p % D.img_x; int y = p / D.img_x; if (y > (int)(D.img_y / 2)) y -= D.img_y;
			double xp = ((double)e[0] * x + (double)e[1] * y) * D.sc[2], yp = ((double)e[3] * x + (double)e[4] * y) * D.sc[2], zp = ((double)e[6] * x + (double)e[7] * y) * D.sc[2];
			if (xp * xp + yp * yp + zp * zp > mr2) continue;
			double Fw = 0, rr = 0, ii = 0;
			for (unsigned t = 0; t < D.T; t++)
			{
				const double ww = hw[o * D.T + t]; if (ww < D.sc[0]) continue;
				const double wt = D.prem ? ww / D.sc[1] * hmis[p] : ww / D.sc[1] * hctf[p] * hmis[p];
				Fw += wt * hctf[p];
				const double a = x * (double)htx[t] + y * (double)hty[t], cs = cos(a), sn = sin(a);
				rr += (cs * hre[p] - sn * him[p]) * wt; ii += (cs * him[p] + sn * hre[p]) * wt;
			}
			if (!(Fw > 0)) continue;
			if (xp < 0) { xp = -xp; yp = -yp; zp = -zp; ii = -ii; }
			const int x0 = (int)floor(xp), y0f = (int)floor(yp), z0f = (int)floor(zp);
			const double fx = xp - x0, fy = yp - y0f, fz = zp - z0f;
			const long base = (long)(z0f - D.initZ) * D.mdl_x * D.mdl_y + (long)(y0f - D.initY) * D.mdl_x + x0;
			const double dd[8] = { (1-fz)*(1-fy)*(1-fx), (1-fz)*(1-fy)*fx, (1-fz)*fy*(1-fx), (1-fz)*fy*fx, fz*(1-fy)*(1-fx), fz*(1-fy)*fx, fz*fy*(1-fx), fz*fy*fx };
			const long off[8] = { 0, 1, (long)D.mdl_x, (long)D.mdl_x + 1, (long)D.mdl_x * D.mdl_y, (long)D.mdl_x * D.mdl_y + 1, (long)D.mdl_x * D.mdl_y + D.mdl_x, (long)D.mdl_x * D.mdl_y + D.mdl_x + 1 };
			for (int k = 0; k < 8; k++) { R[0][base + off[k]] += dd[k] * rr; R[1][base + off[k]] += dd[k] * ii; R[2][base + off[k]] += dd[k] * Fw; }
		}
	}
}

int main(int argc, char **argv)
{
	if (argc < 3) { fprintf(stderr, "usage: h9_replay REPS dump...\n"); return 1; }
	const int reps = atoi(argv[1]);
	const int headroom = getenv("H9_HEADROOM") ? atoi(getenv("H9_HEADROOM")) : 1;
	std::vector<Dump> dumps;
	for (int i = 2; i < argc; i++) { Dump D; if (!readDump(argv[i], D)) { fprintf(stderr, "bad dump %s\n", argv[i]); return 2; } dumps.push_back(std::move(D)); }
	const Dump &D0 = dumps[0];
	const size_t NV = (size_t)D0.mdl_x * D0.mdl_y * D0.mdl_z;
	for (auto &D : dumps) if ((size_t)D.mdl_x * D.mdl_y * D.mdl_z != NV) { fprintf(stderr, "dumps with different volumes\n"); return 3; }
	std::vector<double> R[3]; for (int c = 0; c < 3; c++) R[c].assign(NV, 0.);
	float *acc[2][3], *scratch[3];
	for (int a = 0; a < 2; a++) for (int c = 0; c < 3; c++) { cudaMalloc(&acc[a][c], NV * 4); cudaMemset(acc[a][c], 0, NV * 4); }
	for (int c = 0; c < 3; c++) { cudaMalloc(&scratch[c], NV * 4); cudaMemset(scratch[c], 0, NV * 4); }
	cudaEvent_t e0, e1; cudaEventCreate(&e0); cudaEventCreate(&e1);
	double t8 = 0, t9 = 0;
	unsigned long long zero = 0; cudaMemcpyToSymbol(g_h9_fallback, &zero, sizeof(zero));
	printf("headroom %d bits, reps %d, dumps %zu, volume %ux%ux%u\n", headroom, reps, dumps.size(), D0.mdl_x, D0.mdl_y, D0.mdl_z);
	for (size_t di = 0; di < dumps.size(); di++)
	{
		const Dump &D = dumps[di];
		refAccumulate(D, R);
		const size_t np = (size_t)D.img_x * D.img_y, nw = (size_t)D.O * D.T;
		float *d; cudaMalloc(&d, D.h.size() * 4); cudaMemcpy(d, D.h.data(), D.h.size() * 4, cudaMemcpyHostToDevice);
		float *re = d, *im = d + np, *mis = d + 2 * np, *ctf = d + 3 * np, *tx = d + 4 * np, *ty = tx + D.T, *w = ty + D.T, *eu = w + nw;
		// production BP8 grid (acc_helper_functions_impl.h): ny = clamp((600 + npxb - 1) / npxb, 1, 4), <= O
		const unsigned npxb = (np + BP8_THREADS - 1) / BP8_THREADS;
		unsigned ny8 = std::max(1u, std::min(4u, (600u + npxb - 1) / npxb)); if (ny8 > D.O) ny8 = std::max(1u, D.O);
		const unsigned ntiles = ((D.img_x + H9_TW - 1) / H9_TW) * ((D.img_y + H9_TH - 1) / H9_TH);
		unsigned ny9 = std::max(1u, std::min(4u, (600u + ntiles - 1) / ntiles)); if (ny9 > D.O) ny9 = std::max(1u, D.O);
		auto bp8 = [&](float **v) {
			if (D.prem) cuda_kernel_backproject3D_bp8<true><<<dim3(npxb, ny8), BP8_THREADS>>>(re, im, tx, ty, w, mis, ctf, D.T, D.O, D.sc[0], D.sc[1], eu,
				v[0], v[1], v[2], D.max_r2, D.sc[2], D.img_x, D.img_y, np, D.mdl_x, D.mdl_y, D.initY, D.initZ);
			else cuda_kernel_backproject3D_bp8<false><<<dim3(npxb, ny8), BP8_THREADS>>>(re, im, tx, ty, w, mis, ctf, D.T, D.O, D.sc[0], D.sc[1], eu,
				v[0], v[1], v[2], D.max_r2, D.sc[2], D.img_x, D.img_y, np, D.mdl_x, D.mdl_y, D.initY, D.initZ); };
		auto h9 = [&](float **v) {
			if (D.prem) h9_backproject<true><<<dim3(ntiles, ny9), H9_THREADS>>>(re, im, tx, ty, w, mis, ctf, D.T, D.O, D.sc[0], D.sc[1], eu,
				v[0], v[1], v[2], D.max_r2, D.sc[2], D.img_x, D.img_y, np, D.mdl_x, D.mdl_y, D.initY, D.initZ, headroom);
			else h9_backproject<false><<<dim3(ntiles, ny9), H9_THREADS>>>(re, im, tx, ty, w, mis, ctf, D.T, D.O, D.sc[0], D.sc[1], eu,
				v[0], v[1], v[2], D.max_r2, D.sc[2], D.img_x, D.img_y, np, D.mdl_x, D.mdl_y, D.initY, D.initZ, headroom); };
		bp8(acc[0]); h9(acc[1]);
		if (reps > 0)
		{
			bp8(scratch); h9(scratch);   // warm-up
			float ms;
			cudaEventRecord(e0); for (int r = 0; r < reps; r++) bp8(scratch); cudaEventRecord(e1); cudaEventSynchronize(e1);
			cudaEventElapsedTime(&ms, e0, e1); const double a8 = ms / reps; t8 += a8;
			cudaEventRecord(e0); for (int r = 0; r < reps; r++) h9(scratch); cudaEventRecord(e1); cudaEventSynchronize(e1);
			cudaEventElapsedTime(&ms, e0, e1); const double a9 = ms / reps; t9 += a9;
			size_t nsig = 0; for (size_t k = 0; k < nw; k++) nsig += D.h[np * 4 + 2 * D.T + k] >= D.sc[0];
			printf("dump %-44s img %ux%u O %u T %u sigpairs %zu prem %d | bp8 %.4f ms (grid %ux%u) h9 %.4f ms (grid %ux%u) ratio %.3f\n",
				argv[2 + di], D.img_x, D.img_y, D.O, D.T, nsig, (int)D.prem, a8, npxb, ny8, a9, ntiles, ny9, a8 / a9);
		}
		cudaFree(d);
	}
	printf("sync: %s\n", cudaGetErrorString(cudaDeviceSynchronize()));
	unsigned long long fb = 0; cudaMemcpyFromSymbol(&fb, g_h9_fallback, sizeof(fb));
	if (reps > 0) printf("TOTAL kernel time: bp8 %.4f ms  h9 %.4f ms  speedup %.3fx\n", t8, t9, t8 / t9);
	const char *nm[3] = {"real", "imag", "weight"};
	std::vector<float> A[2][3];
	for (int a = 0; a < 2; a++) for (int c = 0; c < 3; c++) { A[a][c].resize(NV); cudaMemcpy(A[a][c].data(), acc[a][c], NV * 4, cudaMemcpyDeviceToHost); }
	for (int c = 0; c < 3; c++)
	{
		double e8 = 0, e9 = 0, dr = 0, m8 = 0, m9 = 0, rm = 0; size_t zp = 0;
		for (size_t i = 0; i < NV; i++) { dr += R[c][i] * R[c][i]; rm = fmax(rm, fabs(R[c][i])); }
		for (size_t i = 0; i < NV; i++)
		{
			const double d8 = A[0][c][i] - R[c][i], d9 = A[1][c][i] - R[c][i];
			e8 += d8 * d8; e9 += d9 * d9; m8 = fmax(m8, fabs(d8)); m9 = fmax(m9, fabs(d9));
			zp += (A[1][c][i] == 0) != (A[0][c][i] == 0);
		}
		printf("%-6s vs double ref: bp8 rel_rms %.3e max/maxref %.3e | h9 rel_rms %.3e max/maxref %.3e | zero-pattern mismatches %zu\n",
			nm[c], sqrt(e8 / dr), m8 / rm, sqrt(e9 / dr), m9 / rm, zp);
	}
	// ratio real/weight where weight is non-negligible (what the reconstruction divides)
	{
		double wmax = 0; for (size_t i = 0; i < NV; i++) wmax = fmax(wmax, R[2][i]);
		double den = 0, e8 = 0, e9 = 0; size_t n = 0;
		for (size_t i = 0; i < NV; i++) if (R[2][i] > 1e-6 * wmax)
		{
			const double rr = R[0][i] / R[2][i], r8 = A[0][0][i] / A[0][2][i], r9 = A[1][0][i] / A[1][2][i];
			den += rr * rr; e8 += (r8 - rr) * (r8 - rr); e9 += (r9 - rr) * (r9 - rr); n++;
		}
		printf("ratio real/weight over %zu voxels: bp8 rel_rms %.3e  h9 rel_rms %.3e\n", n, sqrt(e8 / den), sqrt(e9 / den));
	}
	printf("hash fallbacks (corners to global float atomics): %llu\n", fb);
	return 0;
}
