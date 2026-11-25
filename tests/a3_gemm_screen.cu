// A3 GEMM screen: ceiling of a shared-view, batched-particle FP32-GEMM formulation of the coarse diff2
// (direct form, RELION_D2C_IMPL=1 semantics) against the production v3 kernel, on captured calls.
//
//   diff2_b(o,t) = seed_b(o,t) + sum_p |f_b[p] proj_o(p) - m_b(p,t)|^2
//                = seed_b + R_b(o) + I_b(t) - 2 X_b(o,t)
//   f_b = fp from prep_kernel<false> (sqrtf(corr/2)), m_b = img_t from prep_kernel<false> (already f-scaled)
//   X_b(o,t) = sum_p proj_o(p).re * f m.re + proj_o(p).im * f m.im    (SGEMM, K = 2P, N = T*B, f folded into RHS)
//   R_b(o)   = sum_p f_b[p]^2 |proj_o(p)|^2                             (SGEMM, K = P,  N = B)
//   I_b(t)   = sum_p |m_b(p,t)|^2
// proj_o(p) is built once per call set with project3D_bf_deferred (production device function, same pixel
// table and Hermitian sign as v3), i.e. exactly the value v3 multiplies by fp.
//
// Usage: a3_gemm_screen <receipt.json> <repeats> <capture.bin>...   (all captures must share model, O, T, P, eulers)
// Exit 0 = ran (numerical verdicts are reported, not gated), 2 = input/CUDA error.
#include <cuda_runtime.h>
#include <cublas_v2.h>
#include <algorithm>
#include <cmath>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <numeric>
#include <string>
#include <vector>
#include <chrono>
#include <thread>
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

size_t g_bytes = 0;  // explicit device allocations of this tool
template <class T> T *dalloc(size_t n)
{
	T *d = nullptr;
	ck(cudaMalloc(&d, std::max<size_t>(1, n) * sizeof(T)), "cudaMalloc");
	g_bytes += std::max<size_t>(1, n) * sizeof(T);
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

// ---------------------------------------------------------------- kernels
// Proj[o][2p..2p+1] = (re, im) exactly as v3's store() before the fp multiply; Q[o][p] = re^2 + im^2.
__global__ void build_proj(AccProjectorKernel pk, const XFLOAT *__restrict__ eulers, const float2 *__restrict__ pxy,
		float2 *__restrict__ proj, XFLOAT *__restrict__ q, int O, int P)
{
	const int p = blockIdx.x * blockDim.x + threadIdx.x;
	const int o = blockIdx.y;
	if (p >= P || o >= O) return;
	const XFLOAT *e = eulers + (size_t)o * 9;
	const float2 c = pxy[p];
	float2 raw; XFLOAT sg;
	d2c_tiled::project3D_bf_deferred(pk, c.x, c.y, e[0], e[1], e[3], e[4], e[6], e[7], raw, sg);
	const float2 v = make_float2(raw.x, sg * raw.y);
	proj[(size_t)o * P + p] = v;
	q[(size_t)o * P + p] = v.x * v.x + v.y * v.y;
}

// RHS column n = b*T + t (column-major, ld = 2P): rows 2p, 2p+1 = f_b[p] * img_t_b[p][t]; W[b][p] = f_b[p]^2.
__global__ void build_rhs(const float2 *__restrict__ img_t, const XFLOAT *__restrict__ fp, float2 *__restrict__ rhs,
		XFLOAT *__restrict__ w, int T, int P, int b)
{
	const int p = blockIdx.x * blockDim.x + threadIdx.x;
	if (p >= P) return;
	const XFLOAT f = fp[p];
	for (int t = 0; t < T; t++)
	{
		const float2 m = img_t[(size_t)p * T + t];
		rhs[(size_t)(b * T + t) * P + p] = make_float2(f * m.x, f * m.y);
	}
	w[(size_t)b * P + p] = f * f;
}

// I[b*T+t] = sum_p |img_t_b[p][t]|^2 ; one block per t.
__global__ void image_norm(const float2 *__restrict__ img_t, XFLOAT *__restrict__ inorm, int T, int P, int b)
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
		if (threadIdx.x == 0) inorm[b * T + t] = s;
	}
}

// out_b[o*T+t] = seed_b[o*T+t] + R[o*B+b] + I[n] - 2 X(o, n), n = b*T+t; R column-major (B x O).
// LAYOUT 0: X column-major (N x O), i = o*N + n.  LAYOUT 1: X column-major (O x N), i = n*O + o.
template <int LAYOUT>
__global__ void combine(const XFLOAT *__restrict__ X, const XFLOAT *__restrict__ R, const XFLOAT *__restrict__ inorm,
		const XFLOAT *__restrict__ seed, XFLOAT *__restrict__ out, int O, int T, int B)
{
	const size_t N = (size_t)T * B;
	const size_t i = (size_t)blockIdx.x * blockDim.x + threadIdx.x;
	if (i >= N * O) return;
	const int o = LAYOUT == 0 ? (int)(i / N) : (int)(i % O);
	const int n = LAYOUT == 0 ? (int)(i % N) : (int)(i / O);
	const int b = n / T, t = n % T;
	const size_t dst = (size_t)b * O * T + (size_t)o * T + t;
	out[dst] = seed[dst] + R[(size_t)o * B + b] + inorm[n] - 2.f * X[i];
}

// FP64 reference of the direct form on the same FP32 inputs (proj, fp, img_t): seed + sum_p (f*re - m)^2.
__global__ void reference_fp64(const float2 *__restrict__ proj, const XFLOAT *__restrict__ fp, const float2 *__restrict__ img_t,
		const XFLOAT *__restrict__ seed, double *__restrict__ out, int O, int T, int P)
{
	const int o = blockIdx.x;
	for (int t = threadIdx.y; t < T; t += blockDim.y)
	{
		double s = 0;
		for (int p = threadIdx.x; p < P; p += 32)
		{
			const float2 r = proj[(size_t)o * P + p];
			const float2 m = img_t[(size_t)p * T + t];
			const double dx = (double)fp[p] * r.x - m.x, dy = (double)fp[p] * r.y - m.y;
			s += dx * dx + dy * dy;
		}
		for (int off = 16; off > 0; off >>= 1) s += __shfl_down_sync(0xffffffff, s, off);
		if (threadIdx.x == 0) out[(size_t)o * T + t] = s + (double)seed[(size_t)o * T + t];
	}
}

// ---------------------------------------------------------------- scoring
struct Score
{
	double max_abs = 0, max_rel = 0, max_smm = 0, max_smm_sig = 0;   // smm = |(a - min a) - (r - min r)|; sig: r - min r < 30
	size_t argmin_ref = 0, argmin = 0;
	double ref_at_argmin_minus_min = 0;     // reference score-minus-min at the candidate's argmin (0 = same or exact tie)
	int top_rank_changed = 0, top_set_missing = 0;        // among the reference's best 1000 (o,t) hypotheses
	int top_o_rank_changed = 0, top_o_set_missing = 0;    // same on orientations (min over t)
	size_t nonfinite = 0;
};

template <class A, class R> Score compare(const std::vector<R> &ref, const std::vector<A> &got, size_t O, size_t T)
{
	Score s;
	const size_t n = ref.size();
	s.argmin_ref = std::min_element(ref.begin(), ref.end()) - ref.begin();
	s.argmin = std::min_element(got.begin(), got.end()) - got.begin();
	const double mr = ref[s.argmin_ref], mg = got[s.argmin];
	s.ref_at_argmin_minus_min = double(ref[s.argmin]) - mr;
	for (size_t i = 0; i < n; i++)
	{
		if (!std::isfinite((double)got[i])) { s.nonfinite++; continue; }
		const double d = std::fabs(double(got[i]) - double(ref[i]));
		s.max_abs = std::max(s.max_abs, d);
		s.max_rel = std::max(s.max_rel, d / std::max(1e-30, std::fabs(double(ref[i]))));
		const double e = std::fabs((double(got[i]) - mg) - (double(ref[i]) - mr));
		s.max_smm = std::max(s.max_smm, e);
		if (double(ref[i]) - mr < 30.) s.max_smm_sig = std::max(s.max_smm_sig, e);
	}
	auto topk = [](const auto &v, size_t k) {
		std::vector<size_t> idx(v.size());
		std::iota(idx.begin(), idx.end(), 0);
		std::partial_sort(idx.begin(), idx.begin() + k, idx.end(), [&](size_t a, size_t b) { return v[a] < v[b] || (v[a] == v[b] && a < b); });
		idx.resize(k);
		return idx;
	};
	auto ranks = [&](const std::vector<size_t> &r, const std::vector<size_t> &g, int &changed, int &missing) {
		changed = 0; missing = 0;
		for (size_t k = 0; k < r.size(); k++)
		{
			if (g[k] != r[k]) changed++;
			if (std::find(g.begin(), g.end(), r[k]) == g.end()) missing++;
		}
	};
	const size_t K = std::min<size_t>(1000, n);
	ranks(topk(ref, K), topk(got, K), s.top_rank_changed, s.top_set_missing);
	std::vector<double> ro(O), go(O);
	for (size_t o = 0; o < O; o++)
	{
		double a = 1e300, b = 1e300;
		for (size_t t = 0; t < T; t++) { a = std::min(a, double(ref[o * T + t])); b = std::min(b, double(got[o * T + t])); }
		ro[o] = a; go[o] = b;
	}
	ranks(topk(ro, std::min<size_t>(1000, O)), topk(go, std::min<size_t>(1000, O)), s.top_o_rank_changed, s.top_o_set_missing);
	return s;
}

void json(FILE *f, const char *key, const Score &s, const char *tail)
{
	std::fprintf(f, "\"%s\": {\"max_abs\": %.6g, \"max_rel\": %.6g, \"max_abs_score_minus_min\": %.6g, "
			"\"max_abs_score_minus_min_sig30\": %.6g, \"argmin_ref\": %zu, \"argmin\": %zu, \"argmin_match\": %s, "
			"\"ref_score_minus_min_at_argmin\": %.6g, \"top1000_rank_changed\": %d, \"top1000_set_missing\": %d, "
			"\"top1000_orient_rank_changed\": %d, \"top1000_orient_set_missing\": %d, \"nonfinite\": %zu}%s",
			key, s.max_abs, s.max_rel, s.max_smm, s.max_smm_sig, s.argmin_ref, s.argmin, s.argmin == s.argmin_ref ? "true" : "false",
			s.ref_at_argmin_minus_min, s.top_rank_changed, s.top_set_missing, s.top_o_rank_changed, s.top_o_set_missing, s.nonfinite, tail);
}

double median(std::vector<double> v) { std::sort(v.begin(), v.end()); return v.empty() ? 0 : v[v.size() / 2]; }

struct Particle
{
	std::vector<XFLOAT> seed, golden;
	XFLOAT *d_tx, *d_ty, *d_corr, *d_re, *d_im, *d_seed, *d_scratch;
};

} // namespace

int main(int argc, char **argv)
{
	if (argc < 4)
	{
		std::fprintf(stderr, "usage: %s <receipt.json> <repeats> <capture.bin>...\n", argv[0]);
		return 2;
	}
	const std::string receipt = argv[1];
	const int repeats = std::max(5, std::atoi(argv[2]));
	std::vector<std::string> caps(argv + 3, argv + argc);
	try
	{
		if (getenv("NVIDIA_TF32_OVERRIDE")) throw Fail{"NVIDIA_TF32_OVERRIDE is set; refuse (screen must be strict FP32)"};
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

		// production dispatch: same impl/cfg/ksplit as captured (direct form)
		char buf[32];
		std::snprintf(buf, sizeof(buf), "%lld", (long long)m.impl); setenv("RELION_D2C_IMPL", buf, 1);
		std::snprintf(buf, sizeof(buf), "%lld", (long long)m.cfg); setenv("RELION_D2C_CFG", buf, 1);
		std::snprintf(buf, sizeof(buf), "%lld", (long long)m.ksplit); setenv("RELION_D2C_KSPLIT", buf, 1);
		unsetenv("RELION_D2C_DBG"); unsetenv("RELION_D2C_CHECK"); unsetenv("RELION_D2C_CARVEOUT");
		if (m.impl != 1) throw Fail{"screen reproduces the direct form (impl 1) only"};

		cudaArray_t a_re = nullptr, a_im = nullptr, a_cp = nullptr;
		const cudaTextureObject_t t_re = texture3D(mre, m.mdlX, m.mdlY, m.mdlZ, a_re);
		const cudaTextureObject_t t_im = texture3D(mim, m.mdlX, m.mdlY, m.mdlZ, a_im);
		AccProjectorKernel pk(m.mdlX, m.mdlY, m.mdlZ, m.imgX, m.imgY, m.imgZ, m.mdlInitY, m.mdlInitZ,
				(XFLOAT)m.padding_factor, m.maxR, t_re, t_im);
		if (m.has_cplx) pk.mdlCplx = texture3D(mcplx, m.mdlX, m.mdlY, m.mdlZ, a_cp);
		const size_t model_bytes = V * sizeof(XFLOAT) * 2 + (m.has_cplx ? V * sizeof(float2) : 0);

		const size_t NP = caps.size();
		const size_t scratch_n = d2c_tiled::scratchFloats(T, P);
		std::vector<Particle> part(NP);
		const size_t bytes_before_particles = g_bytes;
		XFLOAT *d_eul = upload(eul0);
		for (size_t i = 0; i < NP; i++)
		{
			std::vector<XFLOAT> tx, ty, corr, re, im;
			need(C[i], "trans_x", T, tx); need(C[i], "trans_y", T, ty);
			need(C[i], "corr", P, corr); need(C[i], "fimg_real", P, re); need(C[i], "fimg_imag", P, im);
			need(C[i], "seed", OT, part[i].seed); need(C[i], "golden", OT, part[i].golden);
			Particle &q = part[i];
			q.d_tx = upload(tx); q.d_ty = upload(ty); q.d_corr = upload(corr); q.d_re = upload(re); q.d_im = upload(im);
			q.d_seed = upload(q.seed);
			q.d_scratch = dalloc<XFLOAT>(scratch_n);
			ck(cudaMemset(q.d_scratch, 0, scratch_n * sizeof(XFLOAT)), "memset");
		}
		const size_t particle_input_bytes = g_bytes - bytes_before_particles;

		// All work (incl. synchronous cudaMemcpy) on the per-thread default stream, so host copies are ordered with kernels.
		cudaStream_t st = cudaStreamPerThread;
		cublasHandle_t h;
		cb(cublasCreate(&h), "cublasCreate");
		cb(cublasSetStream(h, st), "cublasSetStream");
		cb(cublasSetMathMode(h, CUBLAS_DEFAULT_MATH), "cublasSetMathMode");   // FP32; no TF32 (CUBLAS_COMPUTE_32F below)

		// ---------------- shared projection matrix
		const size_t g0 = g_bytes;
		float2 *d_proj = dalloc<float2>(O * P);
		XFLOAT *d_q = dalloc<XFLOAT>(O * P);
		const size_t proj_bytes = g_bytes - g0;
		// pixel table from production prep of particle 0 (pxy depends only on imgX, imgY, maxR)
		d2c_tiled::prepare(part[0].d_scratch, part[0].d_tx, part[0].d_ty, part[0].d_re, part[0].d_im, part[0].d_corr,
				T, P, pk, st, false);
		auto pxy_of = [&](XFLOAT *scr) { return reinterpret_cast<const float2 *>(scr + 2 * T * P); };
		auto fp_of = [&](XFLOAT *scr) { return (const XFLOAT *)(scr + 2 * T * P + 2 * P); };
		auto imgt_of = [&](XFLOAT *scr) { return reinterpret_cast<const float2 *>(scr); };
		const dim3 pgrid((P + 127) / 128, O);
		auto build = [&]() { build_proj<<<pgrid, 128, 0, st>>>(pk, d_eul, pxy_of(part[0].d_scratch), d_proj, d_q, O, P); };

		cudaEvent_t e0, e1;
		ck(cudaEventCreate(&e0), "ev"); ck(cudaEventCreate(&e1), "ev");
		auto timed = [&](auto &&fn) {
			ck(cudaEventRecord(e0, st), "rec");
			fn();
			ck(cudaEventRecord(e1, st), "rec");
			ck(cudaEventSynchronize(e1), "sync");
			float ms = 0;
			ck(cudaEventElapsedTime(&ms, e0, e1), "elapsed");
			return (double)ms;
		};
		build(); ck(cudaGetLastError(), "build_proj"); ck(cudaStreamSynchronize(st), "sync");
		std::vector<double> t_build;
		for (int r = 0; r < repeats; r++) t_build.push_back(timed(build));

		// ---------------- batch workspace (sized for the largest B)
		const std::vector<int> Bs = {1, 2, 4, 8, 16, 32};
		const int BMAX = Bs.back();
		const size_t g1 = g_bytes;
		float2 *d_rhs = dalloc<float2>(P * T * BMAX);
		XFLOAT *d_w = dalloc<XFLOAT>(P * BMAX);
		XFLOAT *d_X = dalloc<XFLOAT>(OT * BMAX);
		XFLOAT *d_R = dalloc<XFLOAT>(O * BMAX);
		XFLOAT *d_I = dalloc<XFLOAT>(T * BMAX);
		XFLOAT *d_seedB = dalloc<XFLOAT>(OT * BMAX);
		XFLOAT *d_out = dalloc<XFLOAT>(OT * BMAX);
		const size_t work_bytes_bmax = g_bytes - g1;
		std::vector<XFLOAT *> scrB(BMAX);
		const size_t g2 = g_bytes;
		for (int b = 0; b < BMAX; b++) scrB[b] = (b < (int)NP) ? part[b].d_scratch : dalloc<XFLOAT>(scratch_n);
		const size_t extra_scratch_bytes = g_bytes - g2;
		for (int b = 0; b < BMAX; b++) ck(cudaMemcpy(d_seedB + (size_t)b * OT, part[b % NP].d_seed, OT * sizeof(XFLOAT), cudaMemcpyDeviceToDevice), "seedB");

		cublasMath_t math_mode = CUBLAS_DEFAULT_MATH;
		const float one = 1.f, zero = 0.f;
		// Batch of B particles: b uses captured particle b % NP (distinct particles for b < NP).
		int layout = 0;
		auto gemm_x = [&](int B) {
			const int N = T * B;
			if (layout == 0)   // X (N x O, col-major) = RHS^T (N x 2P) * Proj (2P x O)
				cb(cublasGemmEx(h, CUBLAS_OP_T, CUBLAS_OP_N, N, O, 2 * P, &one, d_rhs, CUDA_R_32F, 2 * P,
						d_proj, CUDA_R_32F, 2 * P, &zero, d_X, CUDA_R_32F, N, CUBLAS_COMPUTE_32F, CUBLAS_GEMM_DEFAULT), "gemm X");
			else               // X (O x N, col-major) = Proj^T (O x 2P) * RHS (2P x N)
				cb(cublasGemmEx(h, CUBLAS_OP_T, CUBLAS_OP_N, O, N, 2 * P, &one, d_proj, CUDA_R_32F, 2 * P,
						d_rhs, CUDA_R_32F, 2 * P, &zero, d_X, CUDA_R_32F, O, CUBLAS_COMPUTE_32F, CUBLAS_GEMM_DEFAULT), "gemm X");
			// R (B x O) = W^T (B x P) * Q (P x O)
			cb(cublasGemmEx(h, CUBLAS_OP_T, CUBLAS_OP_N, B, O, P, &one, d_w, CUDA_R_32F, P,
					d_q, CUDA_R_32F, P, &zero, d_R, CUDA_R_32F, B, CUBLAS_COMPUTE_32F, CUBLAS_GEMM_DEFAULT), "gemm R");
		};
		auto combine_all = [&](int B) {
			const size_t n = (size_t)T * B * O;
			if (layout == 0) combine<0><<<(n + 255) / 256, 256, 0, st>>>(d_X, d_R, d_I, d_seedB, d_out, O, T, B);
			else combine<1><<<(n + 255) / 256, 256, 0, st>>>(d_X, d_R, d_I, d_seedB, d_out, O, T, B);
		};
		auto gemm_batch = [&](int B) {
			for (int b = 0; b < B; b++)
			{
				const Particle &q = part[b % NP];
				d2c_tiled::prepare(scrB[b], q.d_tx, q.d_ty, q.d_re, q.d_im, q.d_corr, T, P, pk, st, false);
				build_rhs<<<(P + 127) / 128, 128, 0, st>>>(imgt_of(scrB[b]), fp_of(scrB[b]), d_rhs, d_w, T, P, b);
				image_norm<<<T, 256, 0, st>>>(imgt_of(scrB[b]), d_I, T, P, b);
			}
			gemm_x(B);
			combine_all(B);
		};
		XFLOAT *d_prod = dalloc<XFLOAT>(OT);
		int prod_i = 0;
		auto production = [&]() {
			const Particle &q = part[prod_i % NP];
			ck(cudaMemcpyAsync(d_prod, q.d_seed, OT * sizeof(XFLOAT), cudaMemcpyDeviceToDevice, st), "seed");
			const double ms = timed([&] {
				if (!d2c_tiled::run(q.d_scratch, pk, q.d_tx, q.d_ty, q.d_corr, q.d_re, q.d_im, d_eul, d_prod, O, T, P, st))
					throw Fail{"d2c_tiled::run declined"};
			});
			prod_i++;
			return ms;
		};

		// ---------------- numerics: each captured particle at B = 1 (both GEMM layouts) and inside one batch of B = NP
		std::vector<Score> s_gemm[2], s_prod(NP), s_gemm64[2], s_gold64(NP), s_prod64(NP);
		double batch_vs_b1_max_abs[2] = {0, 0}, pedantic_max_abs[2] = {-1, -1};
		for (int L = 0; L < 2; L++)
		{
			layout = L;
			s_gemm[L].resize(NP); s_gemm64[L].resize(NP);
			std::vector<std::vector<XFLOAT>> gemm_b1(NP);
			for (size_t i = 0; i < NP; i++)
			{
				ck(cudaMemcpy(d_seedB, part[i].d_seed, OT * sizeof(XFLOAT), cudaMemcpyDeviceToDevice), "seed");
				const Particle &q = part[i];
				d2c_tiled::prepare(scrB[0], q.d_tx, q.d_ty, q.d_re, q.d_im, q.d_corr, T, P, pk, st, false);
				build_rhs<<<(P + 127) / 128, 128, 0, st>>>(imgt_of(scrB[0]), fp_of(scrB[0]), d_rhs, d_w, T, P, 0);
				image_norm<<<T, 256, 0, st>>>(imgt_of(scrB[0]), d_I, T, P, 0);
				gemm_x(1);
				combine_all(1);
				ck(cudaStreamSynchronize(st), "sync");
				gemm_b1[i].resize(OT);
				ck(cudaMemcpy(gemm_b1[i].data(), d_out, OT * sizeof(XFLOAT), cudaMemcpyDeviceToHost), "rb");
				// FP64 reference of the direct form on the same FP32 inputs (proj, fp, img_t)
				double *d_ref = dalloc<double>(OT);
				reference_fp64<<<O, dim3(32, 8), 0, st>>>(d_proj, fp_of(scrB[0]), imgt_of(scrB[0]), part[i].d_seed, d_ref, O, T, P);
				ck(cudaGetLastError(), "ref64");
				std::vector<double> ref64(OT);
				ck(cudaMemcpy(ref64.data(), d_ref, OT * sizeof(double), cudaMemcpyDeviceToHost), "rb64");
				ck(cudaFree(d_ref), "free"); g_bytes -= OT * sizeof(double);
				s_gemm[L][i] = compare(part[i].golden, gemm_b1[i], O, T);
				s_gemm64[L][i] = compare(ref64, gemm_b1[i], O, T);
				if (L == 0)
				{
					// production direct kernel on the same inputs
					prod_i = (int)i;
					production();
					std::vector<XFLOAT> prod(OT);
					ck(cudaMemcpy(prod.data(), d_prod, OT * sizeof(XFLOAT), cudaMemcpyDeviceToHost), "rbp");
					s_prod[i] = compare(part[i].golden, prod, O, T);
					s_gold64[i] = compare(ref64, part[i].golden, O, T);
					s_prod64[i] = compare(ref64, prod, O, T);
				}
			}
			for (int b = 0; b < BMAX; b++) ck(cudaMemcpy(d_seedB + (size_t)b * OT, part[b % NP].d_seed, OT * sizeof(XFLOAT), cudaMemcpyDeviceToDevice), "seedB");
			std::vector<XFLOAT> a(OT * NP), bb(OT * NP);
			gemm_batch((int)NP);
			ck(cudaMemcpy(a.data(), d_out, a.size() * sizeof(XFLOAT), cudaMemcpyDeviceToHost), "rb");
			for (size_t i = 0; i < NP; i++)
				for (size_t k = 0; k < OT; k++)
					batch_vs_b1_max_abs[L] = std::max(batch_vs_b1_max_abs[L], (double)std::fabs(a[i * OT + k] - gemm_b1[i][k]));
			// pedantic-math cross-check: same batch with CUBLAS_PEDANTIC_MATH (no reduced-precision shortcuts allowed)
			cb(cublasSetMathMode(h, CUBLAS_PEDANTIC_MATH), "pedantic");
			gemm_batch((int)NP);
			ck(cudaMemcpy(bb.data(), d_out, bb.size() * sizeof(XFLOAT), cudaMemcpyDeviceToHost), "rb");
			cb(cublasSetMathMode(h, math_mode), "default math");
			pedantic_max_abs[L] = 0;
			for (size_t k = 0; k < a.size(); k++) pedantic_max_abs[L] = std::max(pedantic_max_abs[L], (double)std::fabs(a[k] - bb[k]));
		}

		// ---------------- timing
		size_t free_b = 0, total_b = 0;
		ck(cudaMemGetInfo(&free_b, &total_b), "meminfo");
		for (int L = 0; L < 2; L++) { layout = L; for (int B : Bs) { gemm_batch(B); production(); } }   // warm-up
		ck(cudaStreamSynchronize(st), "sync");
		// isolated production (back-to-back, before the interleaved loop) and prep-only cost
		std::vector<double> t_prod_iso, t_prep;
		for (int r = 0; r < 2 * repeats; r++) t_prod_iso.push_back(production());
		for (int r = 0; r < 2 * repeats; r++)
		{
			const Particle &q = part[r % NP];
			t_prep.push_back(timed([&] { d2c_tiled::prepare(q.d_scratch, q.d_tx, q.d_ty, q.d_re, q.d_im, q.d_corr, T, P, pk, st, false); }));
		}
		// interleaved: per repeat, per B: GEMM batch (layout 0, layout 1), GEMM-only, one production call
		std::vector<std::vector<double>> t_batch[2], t_gemm_only[2];
		for (int L = 0; L < 2; L++) { t_batch[L].resize(Bs.size()); t_gemm_only[L].resize(Bs.size()); }
		std::vector<double> t_prod;
		for (int r = 0; r < repeats; r++)
			for (size_t k = 0; k < Bs.size(); k++)
			{
				const int B = Bs[k];
				for (int L = 0; L < 2; L++)
				{
					layout = L;
					t_batch[L][k].push_back(timed([&] { gemm_batch(B); }));
					t_gemm_only[L][k].push_back(timed([&] { gemm_x(B); }));   // both GEMMs (X and R) only
				}
				t_prod.push_back(production());
			}
		for (int r = 0; r < repeats; r++) t_build.push_back(timed(build));   // second build sample set after the loop
		// duty-cycled pass (layout 0): idle gap before every sample, so the 35 W laptop GPU is not held at its power cap
		// (closer to the in-RELION duty cycle, where the coarse kernel is a fraction of the E-step)
		const int gap_ms = 40;
		auto gap = [&] { ck(cudaStreamSynchronize(st), "sync"); std::this_thread::sleep_for(std::chrono::milliseconds(gap_ms)); };
		std::vector<std::vector<double>> t_batch_gap(Bs.size());
		std::vector<double> t_prod_gap, t_build_gap;
		layout = 0;
		for (int r = 0; r < repeats; r++)
		{
			for (size_t k = 0; k < Bs.size(); k++)
			{
				gap(); t_batch_gap[k].push_back(timed([&] { gemm_batch(Bs[k]); }));
				gap(); t_prod_gap.push_back(production());
			}
			gap(); t_build_gap.push_back(timed(build));
		}
		// square SGEMM reference throughput on this GPU (same math mode / compute type)
		double sgemm_tflops = 0;
		{
			const int n = 4096;
			float *A = nullptr, *Bm = nullptr, *Cm = nullptr;
			ck(cudaMalloc(&A, sizeof(float) * n * n), "a"); ck(cudaMalloc(&Bm, sizeof(float) * n * n), "b"); ck(cudaMalloc(&Cm, sizeof(float) * n * n), "c");
			ck(cudaMemset(A, 0, sizeof(float) * n * n), "m"); ck(cudaMemset(Bm, 0, sizeof(float) * n * n), "m");
			auto sg = [&] { cb(cublasGemmEx(h, CUBLAS_OP_N, CUBLAS_OP_N, n, n, n, &one, A, CUDA_R_32F, n, Bm, CUDA_R_32F, n, &zero, Cm,
					CUDA_R_32F, n, CUBLAS_COMPUTE_32F, CUBLAS_GEMM_DEFAULT), "sgemm"); };
			sg();
			std::vector<double> ts;
			for (int r = 0; r < 5; r++) ts.push_back(timed(sg));
			sgemm_tflops = 2.0 * n * n * (double)n / (median(ts) * 1e9);
			cudaFree(A); cudaFree(Bm); cudaFree(Cm);
		}
		ck(cudaGetLastError(), "final");

		int dev = 0; cudaGetDevice(&dev);
		cudaDeviceProp prop; cudaGetDeviceProperties(&prop, dev);

		const double prod_ms = median(t_prod), build_ms = median(t_build);
		FILE *f = std::fopen(receipt.c_str(), "w");
		if (!f) throw Fail{"cannot write receipt"};
		std::fprintf(f, "{\n\"tool\": \"a3_gemm_screen\", \"device\": \"%s\", \"captures\": [", prop.name);
		for (size_t i = 0; i < NP; i++) std::fprintf(f, "\"%s\"%s", caps[i].c_str(), i + 1 < NP ? ", " : "");
		std::fprintf(f, "],\n\"model\": \"%s\", \"O\": %zu, \"T\": %zu, \"P\": %zu, \"impl\": %lld, \"cfg\": %lld, \"ksplit\": %lld,\n"
				"\"batching\": \"slot b uses captured particle b %% %zu (distinct particles up to B=%zu, cycled beyond); eulers and translations identical across captures\",\n"
				"\"gemm\": \"cublasGemmEx FP32 in/out, CUBLAS_COMPUTE_32F, CUBLAS_DEFAULT_MATH, CUBLAS_GEMM_DEFAULT; layout0 X: m=T*B n=O k=2P (X^T = RHS^T Proj); layout1 X: m=O n=T*B k=2P; R: m=B n=O k=P\",\n"
				"\"repeats\": %d, \"timing\": \"CUDA events, median; GEMM batch = per-particle production prep_kernel + RHS build + image norm + X and R GEMMs + combine (seed + R + I - 2X into per-particle [o*T+t] layout); production = d2c_tiled::run (prep + v3), interleaved with the GEMM batches\",\n",
				mname, O, T, P, (long long)m.impl, (long long)m.cfg, (long long)m.ksplit, NP, NP, repeats);
		std::fprintf(f, "\"proj_build_ms\": %.4f, \"production_v3_ms\": %.4f, \"production_v3_samples\": %zu, \"production_v3_isolated_ms\": %.4f, "
				"\"prep_kernel_ms\": %.4f, \"sgemm4096_tflops\": %.3f,\n", build_ms, prod_ms, t_prod.size(), median(t_prod_iso), median(t_prep), sgemm_tflops);
		const double prod_gap_ms = median(t_prod_gap);
		std::fprintf(f, "\"duty_cycled\": {\"gap_ms\": %d, \"proj_build_ms\": %.4f, \"production_v3_ms\": %.4f, \"batches\": [", gap_ms,
				median(t_build_gap), prod_gap_ms);
		for (size_t k = 0; k < Bs.size(); k++)
			std::fprintf(f, "{\"layout\": 0, \"B\": %d, \"batch_ms\": %.4f, \"per_particle_ms\": %.4f, \"speedup_vs_v3\": %.3f}%s", Bs[k],
					median(t_batch_gap[k]), median(t_batch_gap[k]) / Bs[k], prod_gap_ms / (median(t_batch_gap[k]) / Bs[k]), k + 1 < Bs.size() ? ", " : "");
		std::fprintf(f, "]},\n");
		std::fprintf(f, "\"batches\": [\n");
		for (size_t k = 0; k < Bs.size(); k++)
			for (int L = 0; L < 2; L++)
			{
				const double bm = median(t_batch[L][k]), gm = median(t_gemm_only[L][k]);
				std::fprintf(f, "  {\"layout\": %d, \"B\": %d, \"batch_ms\": %.4f, \"batch_ms_min\": %.4f, \"batch_ms_max\": %.4f, \"per_particle_ms\": %.4f, "
						"\"gemm_only_ms\": %.4f, \"gemm_only_per_particle_ms\": %.4f, \"speedup_vs_v3\": %.3f, "
						"\"gemm_xr_tflops\": %.3f}%s\n", L, Bs[k], bm, *std::min_element(t_batch[L][k].begin(), t_batch[L][k].end()),
						*std::max_element(t_batch[L][k].begin(), t_batch[L][k].end()), bm / Bs[k], gm, gm / Bs[k], prod_ms / (bm / Bs[k]),
						(2.0 * O * T * Bs[k] * 2.0 * P + 2.0 * O * Bs[k] * P) / (gm * 1e9), (k + 1 < Bs.size() || L == 0) ? "," : "");
			}
		std::fprintf(f, "],\n\"memory_bytes\": {\"proj_plus_absq\": %zu, \"proj\": %zu, \"absq\": %zu, \"batch_workspace_Bmax32\": %zu, "
				"\"extra_prep_scratch_Bmax32\": %zu, \"particle_inputs\": %zu, \"model_textures\": %zu, \"device_free_after_alloc\": %zu, \"device_total\": %zu},\n",
				proj_bytes, O * P * sizeof(float2), O * P * sizeof(XFLOAT), work_bytes_bmax, extra_scratch_bytes, particle_input_bytes,
				model_bytes, free_b, total_b);
		std::fprintf(f, "\"batch_vs_b1_max_abs\": [%.6g, %.6g], \"pedantic_vs_default_math_max_abs\": [%.6g, %.6g],\n",
				batch_vs_b1_max_abs[0], batch_vs_b1_max_abs[1], pedantic_max_abs[0], pedantic_max_abs[1]);
		std::fprintf(f, "\"numerics\": [\n");
		for (size_t i = 0; i < NP; i++)
		{
			std::fprintf(f, "  {\"capture\": \"%s\", \"part_id\": %lld, ", caps[i].c_str(), (long long)M[i].part_id);
			json(f, "gemm_l0_vs_golden", s_gemm[0][i], ", ");
			json(f, "gemm_l1_vs_golden", s_gemm[1][i], ", ");
			json(f, "production_vs_golden", s_prod[i], ", ");
			json(f, "gemm_l0_vs_fp64", s_gemm64[0][i], ", ");
			json(f, "gemm_l1_vs_fp64", s_gemm64[1][i], ", ");
			json(f, "golden_vs_fp64", s_gold64[i], ", ");
			json(f, "production_vs_fp64", s_prod64[i], "");
			std::fprintf(f, "}%s\n", i + 1 < NP ? "," : "");
		}
		std::fprintf(f, "]\n}\n");
		std::fclose(f);
		std::printf("O=%zu T=%zu P=%zu  build %.3f ms  v3 %.3f ms/particle (isolated %.3f, prep %.3f)  sgemm4096 %.2f TFLOP/s\n",
				O, T, P, build_ms, prod_ms, median(t_prod_iso), median(t_prep), sgemm_tflops);
		for (size_t k = 0; k < Bs.size(); k++)
			for (int L = 0; L < 2; L++)
				std::printf("  L%d B=%2d batch %8.3f ms  per-particle %.3f ms  (gemm-only %.3f)  speedup %.2fx\n", L, Bs[k], median(t_batch[L][k]),
						median(t_batch[L][k]) / Bs[k], median(t_gemm_only[L][k]) / Bs[k], prod_ms / (median(t_batch[L][k]) / Bs[k]));
		std::printf("duty-cycled (gap %d ms): build %.3f ms, v3 %.3f ms\n", gap_ms, median(t_build_gap), median(t_prod_gap));
		for (size_t k = 0; k < Bs.size(); k++)
			std::printf("  gap L0 B=%2d per-particle %.3f ms speedup %.2fx\n", Bs[k], median(t_batch_gap[k]) / Bs[k],
					median(t_prod_gap) / (median(t_batch_gap[k]) / Bs[k]));
		for (size_t i = 0; i < NP; i++)
			std::printf("  p%zu L0 rel %.2e smm %.3g argmin %s top1000 chg %d | L1 rel %.2e smm %.3g | prod-vs-golden rel %.2e | smm vs fp64: L0 %.3g golden %.3g\n",
					i, s_gemm[0][i].max_rel, s_gemm[0][i].max_smm, s_gemm[0][i].argmin == s_gemm[0][i].argmin_ref ? "same" : "DIFF",
					s_gemm[0][i].top_rank_changed, s_gemm[1][i].max_rel, s_gemm[1][i].max_smm, s_prod[i].max_rel, s_gemm64[0][i].max_smm, s_gold64[i].max_smm);
		return 0;
	}
	catch (const Fail &e)
	{
		std::fprintf(stderr, "a3_gemm_screen: %s\n", e.what.c_str());
		return 2;
	}
}
