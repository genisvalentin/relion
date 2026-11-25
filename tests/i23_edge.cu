// I23 gate 3: synthetic edge cases for the integrated K1 coarse scorer.
// Loads an I21 capture, derives mutated inputs (shift-count / orientation / pixel tails, CTF-weight
// and scale edits, exact ties), and for every case runs on identical inputs:
//   * K1   = the worktree's d2c_tiled::run with its natural (unforced) config and split-K, twice;
//   * LEG  = the original cuda_kernel_diff2_coarse with the production dispatch (ref 3D, data 2D).
// It reports K1 vs LEG and K1 vs K1 agreement. These numbers are the envelope an A3 candidate
// must meet against K1: no worse than K1 vs LEG on every case, the same argmin unless the
// case is a declared tie, and finite values.
//
// Usage: i23_edge <capture.bin> <receipt.json>
// Exit: 0 = all cases ran with finite values and matching argmins (ties: same score up to the bound),
//       1 = a case failed, 2 = invalid input/CUDA error.
#include <cuda_runtime.h>
#include <algorithm>
#include <cmath>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <functional>
#include <string>
#include <vector>
#include "src/acc/cuda/cuda_kernels/diff2_coarse_tiled.cuh"
#include "src/acc/cuda/cuda_kernels/diff2.cuh"
#include "src/acc/acc_d2c_capture_format.h"

namespace {

using d2c_capture_fmt::Container;
using d2c_capture_fmt::Meta;

struct Fail { std::string what; };
void ck(cudaError_t e, const char *what) { if (e != cudaSuccess) throw Fail{std::string(what) + ": " + cudaGetErrorString(e)}; }

template <class T> cudaTextureObject_t texture3D(const std::vector<T> &host, int x, int y, int z, cudaArray_t &arr)
{
	cudaChannelFormatDesc desc = cudaCreateChannelDesc<T>();
	ck(cudaMalloc3DArray(&arr, &desc, make_cudaExtent(x, y, z)), "cudaMalloc3DArray");
	cudaMemcpy3DParms p = {};
	p.srcPtr = make_cudaPitchedPtr((void *)host.data(), x * sizeof(T), x, y);
	p.dstArray = arr;
	p.extent = make_cudaExtent(x, y, z);
	p.kind = cudaMemcpyHostToDevice;
	ck(cudaMemcpy3D(&p), "model upload");
	cudaResourceDesc rd; std::memset(&rd, 0, sizeof(rd));
	rd.resType = cudaResourceTypeArray; rd.res.array.array = arr;
	cudaTextureDesc td; std::memset(&td, 0, sizeof(td));
	td.filterMode = cudaFilterModeLinear; td.readMode = cudaReadModeElementType; td.normalizedCoords = false;
	for (int n = 0; n < 3; n++) td.addressMode[n] = cudaAddressModeClamp;
	cudaTextureObject_t t = 0;
	ck(cudaCreateTextureObject(&t, &rd, &td, nullptr), "cudaCreateTextureObject");
	return t;
}

template <class T> void need(const Container &c, const char *name, size_t n, std::vector<T> &out)
{
	if (!c.get(name, n, out)) throw Fail{std::string("missing or mis-sized section ") + name};
}

// One scoring problem: O orientations x T shifts over P pixels, seeded output.
struct Case
{
	std::string name, note;
	size_t O = 0, T = 0, P = 0;
	std::vector<XFLOAT> tx, ty, tz, corr, re, im, eul, seed;
	long tie_a = -1, tie_b = -1;   // flat indices that must score identically in exact arithmetic
};

struct DevBuf
{
	XFLOAT *p = nullptr;
	explicit DevBuf(const std::vector<XFLOAT> &v)
	{
		ck(cudaMalloc(&p, std::max<size_t>(1, v.size()) * sizeof(XFLOAT)), "cudaMalloc");
		if (!v.empty()) ck(cudaMemcpy(p, v.data(), v.size() * sizeof(XFLOAT), cudaMemcpyHostToDevice), "upload");
	}
	~DevBuf() { cudaFree(p); }
	DevBuf(const DevBuf &) = delete;
};

std::vector<XFLOAT> download(const XFLOAT *d, size_t n)
{
	std::vector<XFLOAT> h(n);
	ck(cudaMemcpy(h.data(), d, n * sizeof(XFLOAT), cudaMemcpyDeviceToHost), "readback");
	return h;
}

// Original coarse kernel, production dispatch of runDiff2KernelCoarse for !do_CC, 3D reference, 2D data, single precision.
template <int M> void legacyLaunch(const Case &c, XFLOAT *eul, XFLOAT *tx, XFLOAT *ty, XFLOAT *tz, XFLOAT *re, XFLOAT *im,
		AccProjectorKernel &pk, XFLOAT *corr, XFLOAT *out, cudaStream_t s)
{
	const unsigned long blocks3D = D2C_BLOCK_SIZE_REF3D;
	const unsigned long rest = c.O % blocks3D, even = c.O - rest;
	if (even != 0)
		cuda_kernel_diff2_coarse<true, false, D2C_BLOCK_SIZE_REF3D * M, D2C_EULERS_PER_BLOCK_REF3D, 4>
			<<<even / (unsigned long)D2C_EULERS_PER_BLOCK_REF3D, D2C_BLOCK_SIZE_REF3D * M, 0, s>>>(
				eul, tx, ty, tz, re, im, pk, corr, out, c.T, c.P);
	if (rest != 0)
		cuda_kernel_diff2_coarse<true, false, D2C_BLOCK_SIZE_REF3D * M, 1, 4>
			<<<rest, D2C_BLOCK_SIZE_REF3D * M, 0, s>>>(
				&eul[9 * even], tx, ty, tz, re, im, pk, corr, &out[c.T * even], c.T, c.P);
}

void legacy(const Case &c, XFLOAT *eul, XFLOAT *tx, XFLOAT *ty, XFLOAT *tz, XFLOAT *re, XFLOAT *im,
		AccProjectorKernel &pk, XFLOAT *corr, XFLOAT *out, cudaStream_t s)
{
	const unsigned long b = D2C_BLOCK_SIZE_REF3D;
	if (c.T <= b) legacyLaunch<1>(c, eul, tx, ty, tz, re, im, pk, corr, out, s);
	else if (c.T <= 2 * b) legacyLaunch<2>(c, eul, tx, ty, tz, re, im, pk, corr, out, s);
	else if (c.T <= 4 * b) legacyLaunch<4>(c, eul, tx, ty, tz, re, im, pk, corr, out, s);
	else if (c.T <= 8 * b) legacyLaunch<8>(c, eul, tx, ty, tz, re, im, pk, corr, out, s);
	else throw Fail{"translation count beyond the legacy limit"};
}

struct Agree
{
	size_t n = 0, bitwise = 0, nonfinite = 0, argmin_a = 0, argmin_b = 0;
	double max_rel = 0, max_rel_shifted = 0, min_a = 0, min_b = 0;
};

Agree agree(const std::vector<XFLOAT> &a, const std::vector<XFLOAT> &b)
{
	Agree r;
	r.n = a.size();
	r.argmin_a = std::min_element(a.begin(), a.end()) - a.begin();
	r.argmin_b = std::min_element(b.begin(), b.end()) - b.begin();
	r.min_a = a[r.argmin_a]; r.min_b = b[r.argmin_b];
	for (size_t i = 0; i < r.n; ++i)
	{
		if (std::memcmp(&a[i], &b[i], sizeof(XFLOAT)) == 0) ++r.bitwise;
		if (!std::isfinite(a[i]) || !std::isfinite(b[i])) { ++r.nonfinite; continue; }
		const double d = std::fabs(double(a[i]) - b[i]);
		r.max_rel = std::max(r.max_rel, d / std::max(1e-30, std::fabs(double(a[i]))));
		const double sa = double(a[i]) - r.min_a, sb = double(b[i]) - r.min_b;
		r.max_rel_shifted = std::max(r.max_rel_shifted, std::fabs(sa - sb) / std::max(1.0, std::fabs(sa)));
	}
	return r;
}

void jagree(FILE *f, const char *key, const Agree &a)
{
	std::fprintf(f, "\"%s\": {\"n\": %zu, \"bitwise_equal\": %zu, \"nonfinite\": %zu, \"max_rel\": %.6g, "
			"\"max_rel_score_minus_min\": %.6g, \"argmin_a\": %zu, \"argmin_b\": %zu, \"min_a\": %.9g, \"min_b\": %.9g}",
			key, a.n, a.bitwise, a.nonfinite, a.max_rel, a.max_rel_shifted, a.argmin_a, a.argmin_b, a.min_a, a.min_b);
}

// ---- case construction ----------------------------------------------------------------------
Case subset(const Case &b, size_t O, size_t T, size_t P, const std::string &name, const std::string &note)
{
	Case c; c.name = name; c.note = note; c.O = O; c.T = T; c.P = P;
	c.tx.assign(b.tx.begin(), b.tx.begin() + T); c.ty.assign(b.ty.begin(), b.ty.begin() + T); c.tz.assign(b.tz.begin(), b.tz.begin() + T);
	c.corr.assign(b.corr.begin(), b.corr.begin() + P); c.re.assign(b.re.begin(), b.re.begin() + P); c.im.assign(b.im.begin(), b.im.begin() + P);
	c.eul.assign(b.eul.begin(), b.eul.begin() + 9 * O);
	c.seed.resize(O * T);
	for (size_t o = 0; o < O; ++o) for (size_t t = 0; t < T; ++t) c.seed[o * T + t] = b.seed[o * b.T + t];
	return c;
}

std::vector<Case> buildCases(const Case &b)
{
	std::vector<Case> cs;
	cs.push_back(subset(b, b.O, b.T, b.P, "base", "captured call, unmodified"));
	if (b.T > 9) cs.push_back(subset(b, b.O, 9, b.P, "T9", "first 9 shifts: K1 config 57 (T<=9)"));
	cs.push_back(subset(b, b.O, 1, b.P, "T1", "one shift"));
	if (b.O > 40) cs.push_back(subset(b, b.O - 7, b.T, b.P, "Otail", "O-7 orientations: partial tiles / legacy rest path"));
	cs.push_back(subset(b, 1, b.T, b.P, "O1", "single orientation"));
	if (b.P > 32) cs.push_back(subset(b, b.O, b.T, b.P - 13, "Ptail", "P-13 pixels: reduction tail"));
	{
		// Production (acc_ml_optimiser_impl.h, buildCorrImage): with refs_are_ctf_corrected, a pixel with
		// |ctf| > 1e-8 has its image divided by the signed ctf and its weight multiplied by ctf^2; at or below
		// 1e-8 the image is left alone and the weight still gets ctf^2. Emulate signed CTF values straddling the
		// cutoff on every 7th pixel: +-1.0001e-8 (corrected) and +-0.9999e-8 (not corrected). corr stays >= 0,
		// as in production (corr = Minvsigma2 * ctf^2 * scale^2).
		Case c = subset(b, b.O, b.T, b.P, "ctf_cutoff", "every 7th pixel: signed CTF just above/below the 1e-8 cutoff");
		for (size_t p = 0, k = 0; p < c.P; p += 7, ++k)
		{
			const double sign = (k & 1) ? -1.0 : 1.0, mag = (k & 2) ? 1.0001e-8 : 0.9999e-8, ctf = sign * mag;
			if (mag > 1e-8) { c.re[p] = XFLOAT(c.re[p] / ctf); c.im[p] = XFLOAT(c.im[p] / ctf); }
			c.corr[p] = XFLOAT(double(c.corr[p]) * ctf * ctf);
		}
		cs.push_back(std::move(c));
	}
	{
		Case c = subset(b, b.O, b.T, b.P, "corr_zero", "every 11th pixel weight exactly 0 (ctf == 0)");
		for (size_t p = 0; p < c.P; p += 11) c.corr[p] = XFLOAT(0);
		cs.push_back(std::move(c));
	}
	{
		Case c = subset(b, b.O, b.T, b.P, "scale", "image x1.37 and weights x0.73 (non-unit scale)");
		for (size_t p = 0; p < c.P; ++p) { c.re[p] *= XFLOAT(1.37); c.im[p] *= XFLOAT(1.37); c.corr[p] *= XFLOAT(0.73); }
		cs.push_back(std::move(c));
	}
	{
		// Exact tie: the last orientation is a copy of the captured best orientation, and shift 1 copies shift 0.
		// Filled in main(): needs the golden to find the best orientation.
		cs.push_back(subset(b, b.O, b.T, b.P, "tie", "last orientation duplicates the best one; shift 1 duplicates shift 0"));
	}
	return cs;
}

} // namespace

int main(int argc, char **argv)
{
	if (argc != 3) { std::fprintf(stderr, "usage: %s <capture.bin> <receipt.json>\n", argv[0]); return 2; }
	const std::string cap_path = argv[1], receipt = argv[2];
	try
	{
		Container cap, model;
		std::string err;
		if (!d2c_capture_fmt::read(cap_path, cap, 8ull << 30, err)) throw Fail{"capture: " + err};
		const auto *ms = cap.find("meta");
		if (!ms || ms->data.size() != sizeof(Meta)) throw Fail{"missing meta"};
		Meta m; std::memcpy(&m, ms->data.data(), sizeof(m));
		if (m.xfloat_bytes != sizeof(XFLOAT)) throw Fail{"XFLOAT width differs from capture"};
		const std::string dir = cap_path.substr(0, cap_path.find_last_of('/') + 1);
		char mname[40];
		std::snprintf(mname, sizeof(mname), "model-%016llx.bin", (unsigned long long)m.model_hash);
		if (!d2c_capture_fmt::read(dir + mname, model, 8ull << 30, err)) throw Fail{std::string(mname) + ": " + err};

		Case b; b.name = "captured"; b.O = m.O; b.T = m.T; b.P = m.P;
		const size_t V = size_t(m.mdlX) * m.mdlY * m.mdlZ;
		std::vector<XFLOAT> golden, mre, mim;
		need(cap, "trans_x", b.T, b.tx); need(cap, "trans_y", b.T, b.ty); need(cap, "trans_z", b.T, b.tz);
		need(cap, "corr", b.P, b.corr); need(cap, "fimg_real", b.P, b.re); need(cap, "fimg_imag", b.P, b.im);
		need(cap, "eulers", b.O * 9, b.eul); need(cap, "seed", b.O * b.T, b.seed); need(cap, "golden", b.O * b.T, golden);
		need(model, "mdl_real", V, mre); need(model, "mdl_imag", V, mim);
		std::vector<float2> mcplx;
		if (m.has_cplx) need(model, "mdl_cplx", V, mcplx);

		// Natural production choice: impl as captured, config and split-K not forced.
		char buf[32];
		std::snprintf(buf, sizeof(buf), "%lld", (long long)m.impl); setenv("RELION_D2C_IMPL", buf, 1);
		unsetenv("RELION_D2C_CFG"); unsetenv("RELION_D2C_KSPLIT");
		unsetenv("RELION_D2C_DBG"); unsetenv("RELION_D2C_CHECK"); unsetenv("RELION_D2C_CARVEOUT");

		cudaArray_t a_re = nullptr, a_im = nullptr, a_cp = nullptr;
		const cudaTextureObject_t t_re = texture3D(mre, m.mdlX, m.mdlY, m.mdlZ, a_re);
		const cudaTextureObject_t t_im = texture3D(mim, m.mdlX, m.mdlY, m.mdlZ, a_im);
		AccProjectorKernel pk(m.mdlX, m.mdlY, m.mdlZ, m.imgX, m.imgY, m.imgZ, m.mdlInitY, m.mdlInitZ,
				(XFLOAT)m.padding_factor, m.maxR, t_re, t_im);
		if (m.has_cplx) pk.mdlCplx = texture3D(mcplx, m.mdlX, m.mdlY, m.mdlZ, a_cp);
		cudaStream_t stream;
		ck(cudaStreamCreate(&stream), "cudaStreamCreate");

		std::vector<Case> cases = buildCases(b);
		// Tie case: copy the best captured orientation into the last slot and shift 0 into shift 1.
		for (Case &c : cases)
			if (c.name == "tie")
			{
				const size_t best = (std::min_element(golden.begin(), golden.end()) - golden.begin()) / b.T;
				const size_t last = c.O - 1;
				if (best != last)
				{
					std::copy(b.eul.begin() + 9 * best, b.eul.begin() + 9 * best + 9, c.eul.begin() + 9 * last);
					for (size_t t = 0; t < c.T; ++t) c.seed[last * c.T + t] = b.seed[best * b.T + t];
				}
				if (c.T > 1) { c.tx[1] = c.tx[0]; c.ty[1] = c.ty[0]; c.tz[1] = c.tz[0];
					for (size_t o = 0; o < c.O; ++o) c.seed[o * c.T + 1] = c.seed[o * c.T + 0]; }
				c.tie_a = long(best); c.tie_b = long(last);   // orientation indices
			}

		FILE *f = std::fopen(receipt.c_str(), "w");
		if (!f) throw Fail{"cannot write receipt"};
		std::fprintf(f, "{\"capture\": \"%s\", \"O\": %zu, \"T\": %zu, \"P\": %zu, \"impl\": %lld, \"cases\": [\n",
				cap_path.c_str(), b.O, b.T, b.P, (long long)m.impl);
		bool all_ok = true;
		for (size_t ci = 0; ci < cases.size(); ++ci)
		{
			const Case &c = cases[ci];
			DevBuf tx(c.tx), ty(c.ty), tz(c.tz), corr(c.corr), re(c.re), im(c.im), eul(c.eul), out(c.seed);
			DevBuf scratch(std::vector<XFLOAT>(d2c_tiled::scratchFloats(c.T, c.P), XFLOAT(0)));
			std::vector<std::vector<XFLOAT>> k1;
			d2c_tiled::LaunchRecord rec;
			for (int r = 0; r < 2; ++r)
			{
				ck(cudaMemcpy(out.p, c.seed.data(), c.seed.size() * sizeof(XFLOAT), cudaMemcpyHostToDevice), "seed");
				if (!d2c_tiled::run(scratch.p, pk, tx.p, ty.p, corr.p, re.p, im.p, eul.p, out.p, c.O, c.T, c.P, stream))
					throw Fail{"d2c_tiled::run declined case " + c.name};
				ck(cudaGetLastError(), "K1 launch"); ck(cudaStreamSynchronize(stream), "K1 sync");
				rec = d2c_tiled::lastLaunch();
				k1.push_back(download(out.p, c.seed.size()));
			}
			ck(cudaMemcpy(out.p, c.seed.data(), c.seed.size() * sizeof(XFLOAT), cudaMemcpyHostToDevice), "seed");
			legacy(c, eul.p, tx.p, ty.p, tz.p, re.p, im.p, pk, corr.p, out.p, stream);
			ck(cudaGetLastError(), "legacy launch"); ck(cudaStreamSynchronize(stream), "legacy sync");
			const std::vector<XFLOAT> leg = download(out.p, c.seed.size());

			const Agree kl = agree(k1[0], leg), kk = agree(k1[0], k1[1]);
			const double eps = std::ldexp(1.0, -24);
			bool ok = kl.nonfinite == 0 && kk.nonfinite == 0;
			bool argmin_ok = kl.argmin_a == kl.argmin_b && kk.argmin_a == kk.argmin_b;
			std::string tie_info = "null";
			if (c.tie_a >= 0 && c.tie_b >= 0 && c.tie_a != c.tie_b)
			{
				// Declared ties: orientation tie_b duplicates tie_a, and shift 1 duplicates shift 0. Which member of
				// a tied group wins is decided by rounding (~1 ulp), even between the two production kernels, so
				// argmins are compared after mapping every tied entry onto one canonical index. K1 must score each
				// duplicated orientation pair within its split-K bound.
				const size_t ta = size_t(c.tie_a), tb_ = size_t(c.tie_b);
				auto canon = [&](size_t i) {
					size_t o = i / c.T, t = i % c.T;
					if (o == tb_) o = ta;
					if (c.T > 1 && t == 1) t = 0;
					return o * c.T + t;
				};
				const double k = std::max(1, rec.grid_y);
				double worst_ratio = 0;
				for (size_t t = 0; t < c.T; ++t)
				{
					const double a = k1[0][ta * c.T + t], bb = k1[0][tb_ * c.T + t];
					const double bound = k * eps * std::fabs(a);
					worst_ratio = std::max(worst_ratio, bound > 0 ? std::fabs(a - bb) / bound : 0.0);
				}
				const bool tie_k1 = worst_ratio <= 1.0;
				const bool argmin_tie = canon(kl.argmin_a) == canon(kl.argmin_b) && canon(kk.argmin_a) == canon(kk.argmin_b);
				char tb[240];
				std::snprintf(tb, sizeof(tb), "{\"k1_pair_within_bound\": %s, \"k1_pair_worst_error_over_bound\": %.4g, "
						"\"argmin_same_tie_group\": %s, \"argmin_exactly_same\": %s}",
						tie_k1 ? "true" : "false", worst_ratio, argmin_tie ? "true" : "false", argmin_ok ? "true" : "false");
				tie_info = tb;
				argmin_ok = argmin_tie && tie_k1;
			}
			ok = ok && argmin_ok;
			all_ok = all_ok && ok;
			std::fprintf(f, "  {\"case\": \"%s\", \"note\": \"%s\", \"O\": %zu, \"T\": %zu, \"P\": %zu, \"k1_cfg\": %d, \"k1_ksplit\": %d, ",
					c.name.c_str(), c.note.c_str(), c.O, c.T, c.P, rec.cfg, rec.grid_y);
			jagree(f, "k1_vs_legacy", kl); std::fprintf(f, ", ");
			jagree(f, "k1_vs_k1", kk);
			std::fprintf(f, ", \"tie\": %s, \"pass\": %s}%s\n", tie_info.c_str(), ok ? "true" : "false", ci + 1 < cases.size() ? "," : "");
			std::printf("%-15s O=%-6zu T=%-3zu P=%-6zu cfg=%d ksplit=%-3d K1~LEG max_rel %.3g shifted %.3g argmin %s | K1~K1 max_rel %.3g  %s\n",
					c.name.c_str(), c.O, c.T, c.P, rec.cfg, rec.grid_y, kl.max_rel, kl.max_rel_shifted,
					kl.argmin_a == kl.argmin_b ? "same" : "DIFF", kk.max_rel, ok ? "PASS" : "FAIL");
		}
		std::fprintf(f, "], \"pass\": %s}\n", all_ok ? "true" : "false");
		std::fclose(f);
		return all_ok ? 0 : 1;
	}
	catch (const Fail &e)
	{
		std::fprintf(stderr, "i23_edge: %s\n", e.what.c_str());
		return 2;
	}
}
