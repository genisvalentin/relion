// B3 M3 rank screen, GPU part: dump the exact production coarse-scoring operands of captured global calls so the
// spectral / rank-r analysis (tests/b3_rank_screen.py) can run on the host in float64.
//
// Reuses the A3 GEMM screen loaders (tests/a3_gemm_screen.cu): production project3D_bf_deferred builds
// Proj[o][p] (complex, exactly the value v3 multiplies by fp), production prep_kernel<false> gives
// fp[p] (= sqrtf(corr/2)) and img_t[p][t] (translated, already fp-scaled image), and the captured
// seed / golden (production v3 direct-form diff2 of the same call).
//
//   diff2(o,t) = seed(o,t) + sum_p |fp[p] Proj[o][p] - img_t[p][t]|^2          (direct form, impl 1)
//              = seed + R(o) + I(t) - 2 X(o,t)                                (expanded form)
//   X(o,t) = sum_p Re(Proj) fp Re(img_t) + Im(Proj) fp Im(img_t)               (K = 2P real GEMM)
//
// Also dumps the full-rank FP32 cuBLAS GEMM result (A3 layout 0, B = 1) as the FP32 GEMM error reference.
//
// Usage: b3_dump <outdir> <capture.bin>...   (captures must share model, O, T, P, eulers)
// Files (little-endian float32): proj.f32 [O][P][2]; per particle i: fp_i.f32 [P], imgt_i.f32 [P][T][2],
//   seed_i.f32 [O][T], golden_i.f32 [O][T], gemm32_i.f32 [O][T]; meta.json.
#include <cuda_runtime.h>
#include <cublas_v2.h>
#include <algorithm>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <string>
#include <vector>
#include "src/acc/cuda/cuda_kernels/diff2_coarse_tiled.cuh"
#include "src/acc/acc_d2c_capture_format.h"

namespace {

using d2c_capture_fmt::Container;
using d2c_capture_fmt::Meta;

struct Fail { std::string what; };
void ck(cudaError_t e, const char *what) { if (e != cudaSuccess) throw Fail{std::string(what) + ": " + cudaGetErrorString(e)}; }
void cb(cublasStatus_t s, const char *what) { if (s != CUBLAS_STATUS_SUCCESS) throw Fail{std::string(what) + ": cublas status " + std::to_string((int)s)}; }

template <class T> cudaTextureObject_t texture3D(const std::vector<T> &host, int x, int y, int z, cudaArray_t &arr)
{
	cudaChannelFormatDesc desc = cudaCreateChannelDesc<T>();
	cudaExtent ext = make_cudaExtent(x, y, z);
	ck(cudaMalloc3DArray(&arr, &desc, ext), "cudaMalloc3DArray");
	cudaMemcpy3DParms p = {};
	p.srcPtr = make_cudaPitchedPtr((void *)host.data(), x * sizeof(T), x, y);
	p.dstArray = arr;
	p.extent = ext;
	p.kind = cudaMemcpyHostToDevice;
	ck(cudaMemcpy3D(&p), "model upload");
	cudaResourceDesc rd;
	std::memset(&rd, 0, sizeof(rd));
	rd.resType = cudaResourceTypeArray;
	rd.res.array.array = arr;
	cudaTextureDesc td;
	std::memset(&td, 0, sizeof(td));
	td.filterMode = cudaFilterModeLinear;
	td.readMode = cudaReadModeElementType;
	td.normalizedCoords = false;
	for (int n = 0; n < 3; n++) td.addressMode[n] = cudaAddressModeClamp;
	cudaTextureObject_t t = 0;
	ck(cudaCreateTextureObject(&t, &rd, &td, nullptr), "cudaCreateTextureObject");
	return t;
}

template <class T> T *dalloc(size_t n)
{
	T *d = nullptr;
	ck(cudaMalloc(&d, std::max<size_t>(1, n) * sizeof(T)), "cudaMalloc");
	return d;
}
template <class T> T *upload(const std::vector<T> &v)
{
	T *d = dalloc<T>(v.size());
	if (!v.empty()) ck(cudaMemcpy(d, v.data(), v.size() * sizeof(T), cudaMemcpyHostToDevice), "upload");
	return d;
}
template <class T> void need(const Container &c, const char *name, size_t n, std::vector<T> &out)
{
	if (!c.get(name, n, out)) throw Fail{std::string("missing or mis-sized section ") + name};
}
template <class T> void dump(const std::string &path, const T *d, size_t n)
{
	std::vector<T> h(n);
	ck(cudaMemcpy(h.data(), d, n * sizeof(T), cudaMemcpyDeviceToHost), "readback");
	FILE *f = std::fopen(path.c_str(), "wb");
	if (!f || std::fwrite(h.data(), sizeof(T), n, f) != n) throw Fail{"write " + path};
	std::fclose(f);
}
template <class T> void dumph(const std::string &path, const std::vector<T> &h)
{
	FILE *f = std::fopen(path.c_str(), "wb");
	if (!f || std::fwrite(h.data(), sizeof(T), h.size(), f) != h.size()) throw Fail{"write " + path};
	std::fclose(f);
}

// identical to tests/a3_gemm_screen.cu
__global__ void build_proj(AccProjectorKernel pk, const XFLOAT *__restrict__ eulers, const float2 *__restrict__ pxy,
		float2 *__restrict__ proj, int O, int P)
{
	const int p = blockIdx.x * blockDim.x + threadIdx.x;
	const int o = blockIdx.y;
	if (p >= P || o >= O) return;
	const XFLOAT *e = eulers + (size_t)o * 9;
	const float2 c = pxy[p];
	float2 raw; XFLOAT sg;
	d2c_tiled::project3D_bf_deferred(pk, c.x, c.y, e[0], e[1], e[3], e[4], e[6], e[7], raw, sg);
	proj[(size_t)o * P + p] = make_float2(raw.x, sg * raw.y);
}
__global__ void abs2(const float2 *__restrict__ proj, XFLOAT *__restrict__ q, size_t n)
{
	const size_t i = (size_t)blockIdx.x * blockDim.x + threadIdx.x;
	if (i < n) { const float2 v = proj[i]; q[i] = v.x * v.x + v.y * v.y; }
}
__global__ void build_rhs(const float2 *__restrict__ img_t, const XFLOAT *__restrict__ fp, float2 *__restrict__ rhs,
		XFLOAT *__restrict__ w, int T, int P)
{
	const int p = blockIdx.x * blockDim.x + threadIdx.x;
	if (p >= P) return;
	const XFLOAT f = fp[p];
	for (int t = 0; t < T; t++)
	{
		const float2 m = img_t[(size_t)p * T + t];
		rhs[(size_t)t * P + p] = make_float2(f * m.x, f * m.y);
	}
	w[p] = f * f;
}
__global__ void image_norm(const float2 *__restrict__ img_t, XFLOAT *__restrict__ inorm, int T, int P)
{
	const int t = blockIdx.x;
	XFLOAT s = 0.f;
	for (int p = threadIdx.x; p < P; p += blockDim.x)
	{
		const float2 m = img_t[(size_t)p * T + t];
		s = fmaf(m.x, m.x, fmaf(m.y, m.y, s));
	}
	__shared__ XFLOAT red[32];
	for (int off = 16; off > 0; off >>= 1) s += __shfl_down_sync(0xffffffff, s, off);
	if ((threadIdx.x & 31) == 0) red[threadIdx.x >> 5] = s;
	__syncthreads();
	if (threadIdx.x < 32)
	{
		s = threadIdx.x < (blockDim.x >> 5) ? red[threadIdx.x] : 0.f;
		for (int off = 16; off > 0; off >>= 1) s += __shfl_down_sync(0xffffffff, s, off);
		if (threadIdx.x == 0) inorm[t] = s;
	}
}
// B = 1, layout 0: X column-major (T x O), i = o*T + t.
__global__ void combine(const XFLOAT *__restrict__ X, const XFLOAT *__restrict__ R, const XFLOAT *__restrict__ inorm,
		const XFLOAT *__restrict__ seed, XFLOAT *__restrict__ out, int O, int T)
{
	const size_t i = (size_t)blockIdx.x * blockDim.x + threadIdx.x;
	if (i >= (size_t)T * O) return;
	const int o = (int)(i / T), t = (int)(i % T);
	out[i] = seed[i] + R[o] + inorm[t] - 2.f * X[i];
}

} // namespace

int main(int argc, char **argv)
{
	if (argc < 3) { std::fprintf(stderr, "usage: %s <outdir> <capture.bin>...\n", argv[0]); return 2; }
	const std::string out = std::string(argv[1]) + "/";
	std::vector<std::string> caps(argv + 2, argv + argc);
	try
	{
		if (getenv("NVIDIA_TF32_OVERRIDE")) throw Fail{"NVIDIA_TF32_OVERRIDE is set; refuse (strict FP32)"};
		const uint64_t cap_bytes = 8ull << 30;
		std::string err;
		std::vector<Container> C(caps.size());
		std::vector<Meta> M(caps.size());
		for (size_t i = 0; i < caps.size(); i++)
		{
			if (!d2c_capture_fmt::read(caps[i], C[i], cap_bytes, err)) throw Fail{"capture: " + err};
			const auto *ms = C[i].find("meta");
			if (!ms || ms->data.size() != sizeof(Meta)) throw Fail{"missing meta"};
			std::memcpy(&M[i], ms->data.data(), sizeof(Meta));
		}
		const Meta &m = M[0];
		if (m.xfloat_bytes != sizeof(XFLOAT)) throw Fail{"XFLOAT width differs"};
		const size_t O = m.O, T = m.T, P = m.P, OT = O * T, V = size_t(m.mdlX) * m.mdlY * m.mdlZ;
		std::vector<XFLOAT> eul0;
		need(C[0], "eulers", O * 9, eul0);
		for (size_t i = 1; i < caps.size(); i++)
		{
			std::vector<XFLOAT> e;
			need(C[i], "eulers", O * 9, e);
			if (M[i].O != m.O || M[i].T != m.T || M[i].P != m.P || M[i].model_hash != m.model_hash || M[i].imgX != m.imgX ||
					M[i].imgY != m.imgY || M[i].maxR != m.maxR || e != eul0)
				throw Fail{"capture " + caps[i] + " does not share O/T/P/model/eulers with the first"};
		}
		const std::string dir = caps[0].substr(0, caps[0].find_last_of('/') + 1);
		char mname[40];
		std::snprintf(mname, sizeof(mname), "model-%016llx.bin", (unsigned long long)m.model_hash);
		Container model;
		if (!d2c_capture_fmt::read(dir + mname, model, cap_bytes, err)) throw Fail{std::string(mname) + ": " + err};
		if (model.combined_hash() != m.model_hash) throw Fail{"model hash mismatch"};
		std::vector<XFLOAT> mre, mim;
		need(model, "mdl_real", V, mre); need(model, "mdl_imag", V, mim);
		std::vector<float2> mcplx;
		if (m.has_cplx) need(model, "mdl_cplx", V, mcplx);
		char buf[32];
		std::snprintf(buf, sizeof(buf), "%lld", (long long)m.impl); setenv("RELION_D2C_IMPL", buf, 1);
		std::snprintf(buf, sizeof(buf), "%lld", (long long)m.cfg); setenv("RELION_D2C_CFG", buf, 1);
		std::snprintf(buf, sizeof(buf), "%lld", (long long)m.ksplit); setenv("RELION_D2C_KSPLIT", buf, 1);
		if (m.impl != 1) throw Fail{"direct form (impl 1) only"};

		cudaArray_t a_re = nullptr, a_im = nullptr, a_cp = nullptr;
		const cudaTextureObject_t t_re = texture3D(mre, m.mdlX, m.mdlY, m.mdlZ, a_re);
		const cudaTextureObject_t t_im = texture3D(mim, m.mdlX, m.mdlY, m.mdlZ, a_im);
		AccProjectorKernel pk(m.mdlX, m.mdlY, m.mdlZ, m.imgX, m.imgY, m.imgZ, m.mdlInitY, m.mdlInitZ,
				(XFLOAT)m.padding_factor, m.maxR, t_re, t_im);
		if (m.has_cplx) pk.mdlCplx = texture3D(mcplx, m.mdlX, m.mdlY, m.mdlZ, a_cp);

		cudaStream_t st = cudaStreamPerThread;
		cublasHandle_t h;
		cb(cublasCreate(&h), "cublasCreate");
		cb(cublasSetStream(h, st), "cublasSetStream");
		cb(cublasSetMathMode(h, CUBLAS_DEFAULT_MATH), "cublasSetMathMode");

		const size_t scratch_n = d2c_tiled::scratchFloats(T, P);
		XFLOAT *d_scr = dalloc<XFLOAT>(scratch_n);
		ck(cudaMemset(d_scr, 0, scratch_n * sizeof(XFLOAT)), "memset");
		XFLOAT *d_eul = upload(eul0);
		float2 *d_proj = dalloc<float2>(O * P);
		XFLOAT *d_q = dalloc<XFLOAT>(O * P);
		float2 *d_rhs = dalloc<float2>(P * T);
		XFLOAT *d_w = dalloc<XFLOAT>(P), *d_X = dalloc<XFLOAT>(OT), *d_R = dalloc<XFLOAT>(O), *d_I = dalloc<XFLOAT>(T);
		XFLOAT *d_out = dalloc<XFLOAT>(OT);
		auto pxy_of = [&](XFLOAT *scr) { return reinterpret_cast<const float2 *>(scr + 2 * T * P); };
		auto fp_of = [&](XFLOAT *scr) { return (const XFLOAT *)(scr + 2 * T * P + 2 * P); };
		auto imgt_of = [&](XFLOAT *scr) { return reinterpret_cast<const float2 *>(scr); };
		const float one = 1.f, zero = 0.f;

		for (size_t i = 0; i < caps.size(); i++)
		{
			std::vector<XFLOAT> tx, ty, corr, re, im, seed, golden;
			need(C[i], "trans_x", T, tx); need(C[i], "trans_y", T, ty);
			need(C[i], "corr", P, corr); need(C[i], "fimg_real", P, re); need(C[i], "fimg_imag", P, im);
			need(C[i], "seed", OT, seed); need(C[i], "golden", OT, golden);
			XFLOAT *d_tx = upload(tx), *d_ty = upload(ty), *d_corr = upload(corr), *d_re = upload(re), *d_im = upload(im);
			XFLOAT *d_seed = upload(seed);
			d2c_tiled::prepare(d_scr, d_tx, d_ty, d_re, d_im, d_corr, T, P, pk, st, false);
			if (i == 0)
			{
				build_proj<<<dim3((P + 127) / 128, O), 128, 0, st>>>(pk, d_eul, pxy_of(d_scr), d_proj, O, P);
				abs2<<<(O * P + 255) / 256, 256, 0, st>>>(d_proj, d_q, O * P);
				ck(cudaGetLastError(), "build_proj");
				dump(out + "proj.f32", reinterpret_cast<const float *>(d_proj), O * P * 2);
				dump(out + "pxy.f32", reinterpret_cast<const float *>(pxy_of(d_scr)), P * 2);
			}
			build_rhs<<<(P + 127) / 128, 128, 0, st>>>(imgt_of(d_scr), fp_of(d_scr), d_rhs, d_w, T, P);
			image_norm<<<T, 256, 0, st>>>(imgt_of(d_scr), d_I, T, P);
			cb(cublasGemmEx(h, CUBLAS_OP_T, CUBLAS_OP_N, T, O, 2 * P, &one, d_rhs, CUDA_R_32F, 2 * P, d_proj, CUDA_R_32F, 2 * P,
					&zero, d_X, CUDA_R_32F, T, CUBLAS_COMPUTE_32F, CUBLAS_GEMM_DEFAULT), "gemm X");
			cb(cublasGemmEx(h, CUBLAS_OP_T, CUBLAS_OP_N, 1, O, P, &one, d_w, CUDA_R_32F, P, d_q, CUDA_R_32F, P, &zero, d_R,
					CUDA_R_32F, 1, CUBLAS_COMPUTE_32F, CUBLAS_GEMM_DEFAULT), "gemm R");
			combine<<<(OT + 255) / 256, 256, 0, st>>>(d_X, d_R, d_I, d_seed, d_out, O, T);
			ck(cudaGetLastError(), "kernels");
			ck(cudaStreamSynchronize(st), "sync");
			const std::string s = std::to_string(i);
			dump(out + "fp_" + s + ".f32", fp_of(d_scr), P);
			dump(out + "imgt_" + s + ".f32", reinterpret_cast<const float *>(imgt_of(d_scr)), P * T * 2);
			dump(out + "gemm32_" + s + ".f32", d_out, OT);
			dumph(out + "seed_" + s + ".f32", seed);
			dumph(out + "golden_" + s + ".f32", golden);
			for (XFLOAT *d : {d_tx, d_ty, d_corr, d_re, d_im, d_seed}) cudaFree(d);
		}
		FILE *f = std::fopen((out + "meta.json").c_str(), "w");
		if (!f) throw Fail{"meta.json"};
		std::fprintf(f, "{\"O\": %zu, \"T\": %zu, \"P\": %zu, \"model\": \"%s\", \"impl\": %lld, \"n\": %zu, \"part_ids\": [", O, T, P, mname,
				(long long)m.impl, caps.size());
		for (size_t i = 0; i < caps.size(); i++) std::fprintf(f, "%lld%s", (long long)M[i].part_id, i + 1 < caps.size() ? ", " : "");
		std::fprintf(f, "], \"captures\": [");
		for (size_t i = 0; i < caps.size(); i++) std::fprintf(f, "\"%s\"%s", caps[i].c_str(), i + 1 < caps.size() ? ", " : "");
		std::fprintf(f, "]}\n");
		std::fclose(f);
		std::printf("dumped O=%zu T=%zu P=%zu n=%zu to %s\n", O, T, P, caps.size(), out.c_str());
		return 0;
	}
	catch (const Fail &e)
	{
		std::fprintf(stderr, "b3_dump: %s\n", e.what.c_str());
		return 2;
	}
}
