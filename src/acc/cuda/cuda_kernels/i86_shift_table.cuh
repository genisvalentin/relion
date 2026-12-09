#ifndef I86_SHIFT_TABLE_CUH_
#define I86_SHIFT_TABLE_CUH_
/*
 * I86-S2: per-image translated-image tables for the pair loops of cuda_kernel_wavg_tiled and
 * cuda_kernel_backproject3D_bp8.
 *
 * Both kernels evaluate translatePixel (a precise sincosf and four multiply-adds) once per significant
 * (orientation, pixel, translation). The result depends on (pixel, translation) only. At the J14 joined pass of
 * FIX-RIB-MB6K that loop is 83% (BP8) and 92% (wavg) of the executed instructions of a head-body call
 * (runs/I86/ncu-r1). Here it is evaluated once per particle image, with each consumer's own pixel -> (x, y) mapping
 * and the same translatePixel call, and the pair loops load it. Values and the order of every floating-point
 * accumulation are unchanged.
 *
 * Layout: tab[(size_t)itrans * image_size + pixel] = {real, imag}; one table of the masked image (wavg) and one of
 * the unmasked image (back-projection).
 * RELION_I86_TAB: unset/1 = on, 0 = off (stock kernels), 2 = check (the consumers also evaluate translatePixel and
 * count bitwise differences; summary line at exit). RELION_I86_TAB_MAXMB caps the tables of one image (default 128).
 */
#include <cuda_runtime.h>
#include <atomic>
#include <cstdio>
#include <cstdlib>
#include "src/acc/cuda/cuda_kernels/cuda_device_utils.cuh"

namespace i86tab {

struct Ctx
{
	const float2 *wavg = nullptr;        // table of the masked image, wavg_tiled mapping
	const float2 *bp = nullptr;          // table of the unmasked image, BP8 mapping
	const XFLOAT *src_wavg = nullptr;    // the image arrays and translations the tables were built from
	const XFLOAT *src_bp = nullptr;
	const XFLOAT *trans_x = nullptr;
	int wavg_imgX = 0, wavg_imgY = 0, wavg_maxR = 0;   // projector geometry of the wavg table's mapping
	unsigned long T = 0;                 // translation_num
	unsigned long np = 0;                // image_size
	unsigned long long *chk = nullptr;   // check mode: device {mismatches, comparisons}
	bool bp_col = false;                 // slice 6: BP8 builds its own translated column (TAB = 3) instead of bp
};

// Set by storeWeightedSums around its wavg and back-projection launches (worker thread only).
inline Ctx &ctx() { static thread_local Ctx c; return c; }

inline int mode()
{
	static const int m = [] { const char *e = std::getenv("RELION_I86_TAB"); return (e && *e) ? atoi(e) : 1; }();
	return m;
}

// Consumers' limits. The table variant of cuda_kernel_wavg_tiled needs 4 * translation_num XFLOATs of dynamic shared
// memory and is launched without an opt-in attribute, so within the default 48 KB per block: T <= 3072 (the stock
// kernel's 3 * T fit the whole tiled range, ACC_TILED_MAX_TRANSLATIONS = 4000). BP8 takes T <= BP8_CAP_PAIRS (I88
// guard; static_assert in acc_helper_functions_impl.h).
constexpr size_t kMaxDynSmem = 48 * 1024;
constexpr unsigned long kBp8MaxT = 512;
inline bool wavgTabFits(unsigned long T) { return (size_t)4 * T * sizeof(XFLOAT) <= kMaxDynSmem; }

// I86 slice 6: BP8 evaluates each pixel's translated values once into shared memory (BP.cuh, TAB = 3) instead of
// reading the bp table. RELION_I86_BP8COL: 0 = off (table), 1 = column, 2 = column + packed pair entries
// (default: J12 on FIX-RIB-MB6K v3 436.3 / 438.1 s against 467.4 / 459.1 s off, column 437.1 / 440.6 s; runs/I86/s6-r2).
// Only where the tables are built and the column fits: T * 128 threads * 8 bytes <= 40 KB (T <= 40).
inline int bp8Col()
{
	static const int m = [] { const char *e = std::getenv("RELION_I86_BP8COL"); return (e && *e) ? atoi(e) : 2; }();
	return m;
}
constexpr unsigned long kBp8ColMaxBytes = 40 * 1024;
inline bool bp8ColFits(unsigned long T) { return T * 128 * 8 <= kBp8ColMaxBytes; }

inline size_t maxBytes()
{
	static const size_t b = [] { const char *e = std::getenv("RELION_I86_TAB_MAXMB"); return (size_t)((e && *e) ? atol(e) : 128) << 20; }();
	return b;
}

struct Totals
{
	std::atomic<unsigned long long> images{0}, skipped{0}, mism{0}, cmp{0};
	~Totals()
	{
		if (images.load() + skipped.load() == 0)
			return;
		std::fprintf(stderr, "I86_TAB images %llu skipped %llu\n", images.load(), skipped.load());
		if (mode() == 2)
			std::fprintf(stderr, "I86_TAB_CHECK %s comparisons %llu mismatches %llu\n", mism.load() ? "mismatch" : "ok",
					cmp.load(), mism.load());
	}
};
inline Totals &totals() { static Totals t; return t; }

// Check mode: per-thread device counters, zeroed on the per-thread stream.
inline unsigned long long *chkBuffer()
{
	static thread_local unsigned long long *b = nullptr;
	if (b == nullptr && cudaMalloc((void **)&b, 2 * sizeof(unsigned long long)) != cudaSuccess)
		return nullptr;
	cudaMemsetAsync(b, 0, 2 * sizeof(unsigned long long), cudaStreamPerThread);
	return b;
}

// Check mode: add the counters of one image (call after the consumers have completed).
inline void collect(unsigned long long *b)
{
	unsigned long long h[2] = {0, 0};
	if (cudaMemcpy(h, b, sizeof(h), cudaMemcpyDeviceToHost) == cudaSuccess)
	{
		totals().mism += h[0];
		totals().cmp += h[1];
	}
}

// MAP 0: cuda_kernel_backproject3D_bp8 (y > img_y/2 -> y - img_y).
// MAP 1: cuda_kernel_wavg_tiled with projector (imgX, imgY, maxR) = (img_x, img_y, maxR).
template <int MAP>
__global__ void cuda_kernel_i86_shift_table(
		const XFLOAT * __restrict__ g_img_real,
		const XFLOAT * __restrict__ g_img_imag,
		const XFLOAT * __restrict__ g_trans_x,
		const XFLOAT * __restrict__ g_trans_y,
		float2 * __restrict__ g_tab,
		unsigned image_size,
		unsigned img_x,
		unsigned img_y,
		int maxR)
{
	const unsigned pixel = blockIdx.x * blockDim.x + threadIdx.x;
	const unsigned itrans = blockIdx.y;
	if (pixel >= image_size)
		return;
	int x, y;
	if (MAP == 0)
	{
		x = pixel % img_x;
		y = pixel / img_x;
		if (y > (int)(img_y / 2))
			y = y - img_y;
	}
	else
	{
		const int imgX = (int)img_x, imgY = (int)img_y;
		x = pixel % imgX;
		y = pixel / imgX;
		if (y > maxR)
		{
			if (y >= imgY - maxR)
				y = y - imgY;
			else
				x = maxR;
		}
	}
	XFLOAT img_real = g_img_real[pixel], img_imag = g_img_imag[pixel];
	XFLOAT tr, ti;
	translatePixel(x, y, g_trans_x[itrans], g_trans_y[itrans], img_real, img_imag, tr, ti);
	g_tab[(size_t)itrans * image_size + pixel] = make_float2(tr, ti);
}

} // namespace i86tab

#endif /* I86_SHIFT_TABLE_CUH_ */
