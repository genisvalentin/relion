#ifndef H8_D2F_SITE_CUH_
#define H8_D2F_SITE_CUH_
// H7-S8 slice 2, collective site 1: fine-pass diff2 (cuda_kernel_diff2_fine_pre, one block per job, 24 blocks per
// particle at the median in local searches). In a lockstep group the members' launches become one launch of
// cuda_kernel_diff2_fine_pre_batch, which runs every job with the same per-block code (diff2_fine_pre_block).
// RELION_H7_COLLECTIVE=2 also recomputes every member with the per-particle kernel into a scratch copy and aborts on
// any bit difference (check mode).
// Included once, by acc_helper_functions_impl.h in the CUDA translation unit cuda_helper_functions.cu.
#include "src/acc/cuda/h8_lockstep.h"
#include "src/acc/cuda/cuda_kernels/diff2.cuh"
#include <algorithm>
#include <atomic>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <vector>

namespace h8d2f {

struct Args
{
	unsigned long blocks;
	size_t diff2s_n;           // elements of diff2s (check mode)
	alignas(16) unsigned char proj[sizeof(AccProjectorKernel)];
	XFLOAT *eulers;
	const XFLOAT *shifted;
	XFLOAT *corr_img;
	XFLOAT *diff2s;
	unsigned long *rot_idx, *trans_idx, *job_idx, *job_num;
	unsigned image_size;
	XFLOAT sum_init;
};

static std::atomic<unsigned long long> g_checked{0};

static void check(const Args *m, int n, cudaStream_t s, const std::vector<XFLOAT *> &ref)
{
	HANDLE_ERROR(cudaStreamSynchronize(s));
	for (int i = 0; i < n; i++)
	{
		std::vector<XFLOAT> a(m[i].diff2s_n), b(m[i].diff2s_n);
		HANDLE_ERROR(cudaMemcpy(a.data(), m[i].diff2s, a.size() * sizeof(XFLOAT), cudaMemcpyDeviceToHost));
		HANDLE_ERROR(cudaMemcpy(b.data(), ref[i], b.size() * sizeof(XFLOAT), cudaMemcpyDeviceToHost));
		if (std::memcmp(a.data(), b.data(), a.size() * sizeof(XFLOAT)) != 0)
		{
			size_t k = 0;
			while (k < a.size() && std::memcmp(&a[k], &b[k], sizeof(XFLOAT)) == 0)
				k++;
			std::fprintf(stderr, "H8 CHECK FAILED: diff2_fine_pre batch member %d of %d differs at %zu: %.9g vs %.9g\n",
					i, n, k, (double) a[k], (double) b[k]);
			std::abort();
		}
		HANDLE_ERROR(cudaFree(ref[i]));
	}
	const unsigned long long c = g_checked.fetch_add(n) + n;
	if ((c & (c - 1)) == 0 || c % 100000 < (unsigned long long) n)
		std::fprintf(stderr, "H8 CHECK diff2_fine_pre: %llu members bitwise identical\n", c);
}

static void launch(const void *a, int n, cudaStream_t s)
{
	const Args *m = (const Args *) a;
	const bool chk = h8::collectivesOn() == 2;
	std::vector<XFLOAT *> ref;
	if (chk)
	{
		// reference: the per-particle kernel on a copy of every member's diff2s (the kernel accumulates into it)
		for (int i = 0; i < n; i++)
		{
			XFLOAT *r = nullptr;
			HANDLE_ERROR(cudaMalloc((void **) &r, std::max<size_t>(1, m[i].diff2s_n) * sizeof(XFLOAT)));
			HANDLE_ERROR(cudaMemcpyAsync(r, m[i].diff2s, m[i].diff2s_n * sizeof(XFLOAT), cudaMemcpyDeviceToDevice, s));
			AccProjectorKernel p(*reinterpret_cast<const AccProjectorKernel *>(m[i].proj));
			if (m[i].blocks > 0)
				cuda_kernel_diff2_fine_pre<D2F_BLOCK_SIZE_REF3D, D2F_CHUNK_REF3D><<<m[i].blocks, D2F_BLOCK_SIZE_REF3D, 0, s>>>(
						m[i].eulers, m[i].shifted, p, m[i].corr_img, r, m[i].image_size, m[i].sum_init, m[i].rot_idx,
						m[i].trans_idx, m[i].job_idx, m[i].job_num);
			ref.push_back(r);
		}
	}
	for (int base = 0; base < n; base += H8_D2F_MAXB)
	{
		D2FPreBatch b;
		b.n = std::min(H8_D2F_MAXB, n - base);
		unsigned tot = 0;
		for (int i = 0; i < b.n; i++)
		{
			const Args &x = m[base + i];
			b.first[i] = tot;
			tot += (unsigned) x.blocks;
			std::memcpy(b.proj[i], x.proj, sizeof(AccProjectorKernel));
			b.eulers[i] = x.eulers;
			b.shifted[i] = x.shifted;
			b.corr_img[i] = x.corr_img;
			b.diff2s[i] = x.diff2s;
			b.rot_idx[i] = x.rot_idx;
			b.trans_idx[i] = x.trans_idx;
			b.job_idx[i] = x.job_idx;
			b.job_num[i] = x.job_num;
			b.image_size[i] = x.image_size;
			b.sum_init[i] = x.sum_init;
		}
		b.first[b.n] = tot;
		if (tot > 0)
			cuda_kernel_diff2_fine_pre_batch<D2F_BLOCK_SIZE_REF3D, D2F_CHUNK_REF3D><<<tot, D2F_BLOCK_SIZE_REF3D, 0, s>>>(b);
		LAUNCH_HANDLE_ERROR(cudaGetLastError());
	}
	if (chk)
		check(m, n, s, ref);
}

static const h8::Site site{"diff2_fine_pre", sizeof(Args), &launch};

// In a lockstep fiber: register this launch with the group and return true (the group launches it). Otherwise
// return false and the caller launches the per-particle kernel.
inline bool collective(AccProjectorKernel &projector, XFLOAT *eulers, const XFLOAT *shifted, XFLOAT *corr_img,
		XFLOAT *diff2s, unsigned image_size, XFLOAT sum_init, unsigned long *rot_idx, unsigned long *trans_idx,
		unsigned long *job_idx, unsigned long *job_num, unsigned long blocks, size_t diff2s_n)
{
	if (h8::current() == nullptr)
		return false;
	Args a;
	a.blocks = blocks;
	a.diff2s_n = diff2s_n;
	std::memcpy(a.proj, &projector, sizeof(AccProjectorKernel));
	a.eulers = eulers;
	a.shifted = shifted;
	a.corr_img = corr_img;
	a.diff2s = diff2s;
	a.rot_idx = rot_idx;
	a.trans_idx = trans_idx;
	a.job_idx = job_idx;
	a.job_num = job_num;
	a.image_size = image_size;
	a.sum_init = sum_init;
	return h8::collective(&site, &a);
}

} // namespace h8d2f
#endif
