// I21: offline replay of a captured integrated K1 tiled coarse diff2 call.
// Launches the worktree's actual d2c_tiled::run (prep kernel + v3 tiled kernel)
// with the captured inputs, tile config and split-K, and scores it against the
// same-call golden written by the production capture.
//
// Usage: i21_replay <capture.bin> <receipt.json> [repeats=3]
// Exit: 0 = replay ran and met the contract, 1 = contract failed, 2 = invalid input/CUDA error.
#include <cuda_runtime.h>
#include <algorithm>
#include <cmath>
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
	// Same descriptors as AccProjector::setMdlDim / initMdl.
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

template <class T> T *upload(const std::vector<T> &v)
{
	T *d = nullptr;
	ck(cudaMalloc(&d, std::max<size_t>(1, v.size()) * sizeof(T)), "cudaMalloc");
	if (!v.empty()) ck(cudaMemcpy(d, v.data(), v.size() * sizeof(T), cudaMemcpyHostToDevice), "upload");
	return d;
}

template <class T> void need(const Container &c, const char *name, size_t n, std::vector<T> &out)
{
	if (!c.get(name, n, out)) throw Fail{std::string("missing or mis-sized section ") + name};
}

struct Score
{
	size_t n = 0, bitwise = 0, nonfinite = 0, over_bound = 0, over_bound_shifted = 0;
	double worst_bound_ratio = 0;
	double max_abs = 0, max_rel = 0, max_rel_shifted = 0;
	size_t argmin_ref = 0, argmin_new = 0;
	double min_ref = 0, min_new = 0;
};

// Split-K adds ksplit partial sums per value with atomicAdd in arbitrary order; FP32
// reassociation of k terms bounds the difference by about k * 2^-24 * |value|.
Score compare(const std::vector<XFLOAT> &ref, const std::vector<XFLOAT> &got, long long ksplit)
{
	const double eps = std::ldexp(1.0, -24), k = double(std::max(1LL, ksplit));
	Score s;
	s.n = ref.size();
	s.argmin_ref = std::min_element(ref.begin(), ref.end()) - ref.begin();
	s.argmin_new = std::min_element(got.begin(), got.end()) - got.begin();
	s.min_ref = ref[s.argmin_ref];
	s.min_new = got[s.argmin_new];
	for (size_t i = 0; i < s.n; ++i)
	{
		if (std::memcmp(&ref[i], &got[i], sizeof(XFLOAT)) == 0) ++s.bitwise;
		if (!std::isfinite(got[i]) || !std::isfinite(ref[i])) { ++s.nonfinite; continue; }
		const double d = std::fabs(double(got[i]) - ref[i]);
		s.max_abs = std::max(s.max_abs, d);
		s.max_rel = std::max(s.max_rel, d / std::max(1e-30, std::fabs(double(ref[i]))));
		// Score-minus-minimum is what the significance/weight consumers use.
		const double shifted_ref = double(ref[i]) - s.min_ref, shifted_new = double(got[i]) - s.min_new;
		s.max_rel_shifted = std::max(s.max_rel_shifted,
				std::fabs(shifted_new - shifted_ref) / std::max(1.0, std::fabs(shifted_ref)));
		const double bound = k * eps * std::fabs(double(ref[i]));
		const double bound_shifted = bound + k * eps * std::fabs(s.min_ref);
		if (d > bound) ++s.over_bound;
		if (std::fabs(shifted_new - shifted_ref) > bound_shifted) ++s.over_bound_shifted;
		if (bound > 0) s.worst_bound_ratio = std::max(s.worst_bound_ratio, d / bound);
	}
	return s;
}

void json(FILE *f, const char *key, const Score &s, bool last)
{
	std::fprintf(f, "  \"%s\": {\"n\": %zu, \"bitwise_equal\": %zu, \"nonfinite\": %zu, \"max_abs\": %.9g, "
			"\"max_rel\": %.9g, \"max_rel_score_minus_min\": %.9g, \"over_bound\": %zu, \"over_bound_score_minus_min\": %zu, "
			"\"worst_error_over_bound\": %.4g, \"argmin_ref\": %zu, \"argmin\": %zu, "
			"\"min_ref\": %.9g, \"min\": %.9g}%s\n", key, s.n, s.bitwise, s.nonfinite, s.max_abs, s.max_rel,
			s.max_rel_shifted, s.over_bound, s.over_bound_shifted, s.worst_bound_ratio, s.argmin_ref, s.argmin_new, s.min_ref, s.min_new, last ? "" : ",");
}

} // namespace

int main(int argc, char **argv)
{
	if (argc < 3 || argc > 4)
	{
		std::fprintf(stderr, "usage: %s <capture.bin> <receipt.json> [repeats=3]\n", argv[0]);
		return 2;
	}
	const std::string cap_path = argv[1], receipt = argv[2];
	const int repeats = argc == 4 ? std::max(1, std::atoi(argv[3])) : 3;
	try
	{
		Container cap, model;
		std::string err;
		const uint64_t cap_bytes = 8ull << 30;
		if (!d2c_capture_fmt::read(cap_path, cap, cap_bytes, err)) throw Fail{"capture: " + err};
		const auto *ms = cap.find("meta");
		if (!ms || ms->data.size() != sizeof(Meta)) throw Fail{"missing meta"};
		Meta m;
		std::memcpy(&m, ms->data.data(), sizeof(m));
		if (m.xfloat_bytes != sizeof(XFLOAT)) throw Fail{"XFLOAT width differs from capture"};
		const std::string dir = cap_path.substr(0, cap_path.find_last_of('/') + 1);
		char mname[40];
		std::snprintf(mname, sizeof(mname), "model-%016llx.bin", (unsigned long long)m.model_hash);
		if (!d2c_capture_fmt::read(dir + mname, model, cap_bytes, err)) throw Fail{std::string(mname) + ": " + err};
		if (model.combined_hash() != m.model_hash) throw Fail{"model hash mismatch"};

		const size_t O = m.O, T = m.T, P = m.P, OT = O * T, V = size_t(m.mdlX) * m.mdlY * m.mdlZ;
		std::vector<XFLOAT> tx, ty, tz, corr, re, im, eul, seed, golden, mre, mim;
		need(cap, "trans_x", T, tx); need(cap, "trans_y", T, ty); need(cap, "trans_z", T, tz);
		need(cap, "corr", P, corr); need(cap, "fimg_real", P, re); need(cap, "fimg_imag", P, im);
		need(cap, "eulers", O * 9, eul); need(cap, "seed", OT, seed); need(cap, "golden", OT, golden);
		need(model, "mdl_real", V, mre); need(model, "mdl_imag", V, mim);
		std::vector<float2> mcplx;
		if (m.has_cplx) need(model, "mdl_cplx", V, mcplx);

		// Reproduce the production dispatch exactly: same impl, resolved config and split-K.
		// d2c_tiled caches these on first use, so set them before any d2c_tiled call.
		char buf[32];
		std::snprintf(buf, sizeof(buf), "%lld", (long long)m.impl); setenv("RELION_D2C_IMPL", buf, 1);
		std::snprintf(buf, sizeof(buf), "%lld", (long long)m.cfg); setenv("RELION_D2C_CFG", buf, 1);
		std::snprintf(buf, sizeof(buf), "%lld", (long long)m.ksplit); setenv("RELION_D2C_KSPLIT", buf, 1);
		unsetenv("RELION_D2C_DBG"); unsetenv("RELION_D2C_CHECK"); unsetenv("RELION_D2C_CARVEOUT");

		cudaArray_t a_re = nullptr, a_im = nullptr, a_cp = nullptr;
		const cudaTextureObject_t t_re = texture3D(mre, m.mdlX, m.mdlY, m.mdlZ, a_re);
		const cudaTextureObject_t t_im = texture3D(mim, m.mdlX, m.mdlY, m.mdlZ, a_im);
		AccProjectorKernel pk(m.mdlX, m.mdlY, m.mdlZ, m.imgX, m.imgY, m.imgZ, m.mdlInitY, m.mdlInitZ,
				(XFLOAT)m.padding_factor, m.maxR, t_re, t_im);
		if (m.has_cplx) pk.mdlCplx = texture3D(mcplx, m.mdlX, m.mdlY, m.mdlZ, a_cp);

		XFLOAT *d_tx = upload(tx), *d_ty = upload(ty), *d_corr = upload(corr), *d_re = upload(re),
			*d_im = upload(im), *d_eul = upload(eul), *d_out = upload(seed);
		std::vector<XFLOAT> scratch_init(d2c_tiled::scratchFloats(T, P), XFLOAT(0));
		XFLOAT *d_scratch = upload(scratch_init);
		cudaStream_t stream;
		ck(cudaStreamCreate(&stream), "cudaStreamCreate");

		std::vector<std::vector<XFLOAT>> runs;
		bool geometry_ok = true;
		d2c_tiled::LaunchRecord rec;
		for (int r = 0; r < repeats; ++r)
		{
			ck(cudaMemcpy(d_out, seed.data(), OT * sizeof(XFLOAT), cudaMemcpyHostToDevice), "seed");
			if (!d2c_tiled::run(d_scratch, pk, d_tx, d_ty, d_corr, d_re, d_im, d_eul, d_out, O, T, P, stream))
				throw Fail{"d2c_tiled::run declined the call"};
			ck(cudaGetLastError(), "launch");
			ck(cudaStreamSynchronize(stream), "sync");
			rec = d2c_tiled::lastLaunch();
			geometry_ok = geometry_ok && rec.cfg == m.cfg && rec.grid_x == m.grid_x && rec.grid_y == m.grid_y &&
				rec.grid_z == m.grid_z && rec.threads == m.threads && rec.cps == m.cps;
			std::vector<XFLOAT> got(OT);
			ck(cudaMemcpy(got.data(), d_out, OT * sizeof(XFLOAT), cudaMemcpyDeviceToHost), "readback");
			runs.push_back(std::move(got));
		}
		const Score first = compare(golden, runs[0], m.ksplit);
		Score worst = first, repeat;
		bool argmin_same = first.argmin_new == first.argmin_ref, finite = first.nonfinite == 0;
		bool within = first.over_bound == 0 && first.over_bound_shifted == 0;
		for (size_t r = 1; r < runs.size(); ++r)
		{
			const Score s = compare(golden, runs[r], m.ksplit);
			argmin_same = argmin_same && s.argmin_new == s.argmin_ref;
			finite = finite && s.nonfinite == 0;
			within = within && s.over_bound == 0 && s.over_bound_shifted == 0;
			if (s.worst_bound_ratio > worst.worst_bound_ratio) worst = s;
			const Score rr = compare(runs[0], runs[r], m.ksplit);
			if (r == 1 || rr.bitwise < repeat.bitwise) repeat = rr;
		}
		// Map the argmin through the captured class/orientation table (what mapAllWeightsToMweights writes).
		std::vector<unsigned long> map;
		const bool have_map = cap.get("iorientclasses", O, map);
		auto mapped = [&](size_t idx) {
			return have_map ? (long long)(map[idx / T] * T + idx % T) : -1LL;
		};
		int sms = 0, dev = 0;
		cudaGetDevice(&dev);
		cudaDeviceGetAttribute(&sms, cudaDevAttrMultiProcessorCount, dev);

		// Contract: identical dispatch geometry, finite values, same argmin in every repeat, and every
		// value and score-minus-minimum within the split-K reassociation bound ksplit * 2^-24 * |value|.
		const double rel_limit = double(std::max(1LL, (long long)m.ksplit)) * std::ldexp(1.0, -24);
		const bool pass = geometry_ok && finite && argmin_same && within;

		FILE *f = std::fopen(receipt.c_str(), "w");
		if (!f) throw Fail{"cannot write receipt"};
		std::fprintf(f, "{\n  \"capture\": \"%s\",\n  \"model\": \"%s\",\n  \"entry_point\": \"d2c_tiled::run\",\n"
				"  \"impl\": %lld, \"cfg\": %lld, \"ksplit\": %lld, \"cps\": %lld,\n"
				"  \"captured_grid\": [%lld, %lld, %lld], \"replay_grid\": [%d, %d, %d], \"threads\": %d,\n"
				"  \"captured_num_sms\": %lld, \"replay_num_sms\": %d, \"geometry_identical\": %s,\n"
				"  \"O\": %zu, \"T\": %zu, \"P\": %zu, \"iter\": %lld, \"part_id\": %lld, \"iclass\": %lld, \"rank\": %lld,\n"
				"  \"repeats\": %d, \"rel_bound_per_value\": %g,\n  \"argmin_mapped_ref\": %lld, \"argmin_mapped\": %lld,\n",
				cap_path.c_str(), mname, (long long)m.impl, (long long)m.cfg, (long long)m.ksplit, (long long)m.cps,
				(long long)m.grid_x, (long long)m.grid_y, (long long)m.grid_z, rec.grid_x, rec.grid_y, rec.grid_z,
				rec.threads, (long long)m.num_sms, sms, geometry_ok ? "true" : "false", O, T, P, (long long)m.iter,
				(long long)m.part_id, (long long)m.iclass, (long long)m.rank, repeats, rel_limit,
				mapped(first.argmin_ref), mapped(first.argmin_new));
		json(f, "first_vs_golden", first, false);
		json(f, "worst_vs_golden", worst, false);
		if (runs.size() > 1) json(f, "repeat_vs_first", repeat, false);
		std::fprintf(f, "  \"pass\": %s\n}\n", pass ? "true" : "false");
		std::fclose(f);
		std::printf("%s: %s bitwise %zu/%zu max_rel %.3g argmin %s geometry %s\n", cap_path.c_str(),
				pass ? "PASS" : "FAIL", first.bitwise, first.n, worst.max_rel,
				argmin_same ? "same" : "DIFFERENT", geometry_ok ? "same" : "DIFFERENT");
		return pass ? 0 : 1;
	}
	catch (const Fail &e)
	{
		std::fprintf(stderr, "i21_replay: %s\n", e.what.c_str());
		return 2;
	}
}
