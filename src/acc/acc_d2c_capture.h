#ifndef ACC_D2C_CAPTURE_H_
#define ACC_D2C_CAPTURE_H_
// I21: opt-in, bounded capture of the integrated K1 tiled coarse diff2 call
// (runDiff2KernelCoarse, ordinary non-CC 2D data / 3D reference) with its
// same-call golden output, for offline replay of the actual kernel.
//
//   RELION_D2C_CAPTURE_DIR=<dir>      enable; files go here (must exist or be creatable)
//   RELION_D2C_CAPTURE_MAX=<n>        captured calls per rank (default 8)
//   RELION_D2C_CAPTURE_SKIP=<k>       skip the first k eligible calls per rank (default 0)
//   RELION_D2C_CAPTURE_ITER=<i>       only capture during iteration i (default: any)
//   RELION_D2C_CAPTURE_BYTE_CAP=<b>   total bytes written per rank (default 2 GiB)
//
// Off (unset/empty DIR): one cached static check per call, no other work.
// On: device copies run on the call's stream with host synchronisation before
// and after the launch; inputs are only read, so results are unchanged.
#include <cuda_runtime.h>
#include <atomic>
#include <cerrno>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <mutex>
#include <set>
#include <string>
#include <thread>
#include <vector>
#include <sys/stat.h>
#include "src/acc/cuda/cuda_kernels/diff2_coarse_tiled.cuh"
#include "src/acc/acc_d2c_capture_format.h"

namespace d2c_capture {

using d2c_capture_fmt::Reason;

inline const char *env(const char *name)
{
	const char *v = std::getenv(name);
	return (v && *v) ? v : nullptr;
}
inline long long envLL(const char *name, long long dflt)
{
	const char *v = env(name);
	return v ? std::atoll(v) : dflt;
}
inline bool enabled()
{
	static const bool on = env("RELION_D2C_CAPTURE_DIR") != nullptr;
	return on;
}

// Caller-side provenance, set around the runDiff2KernelCoarse call on the same host thread.
struct Context
{
	const unsigned long *d_iorientclasses = nullptr;
	long long iter = -1, part_id = -1, iclass = -1, img_id = -1, ibody = 0;
	long long nr_images = 0, nr_bodies = 0, nr_active_classes = 0;
	bool set = false;
};
inline Context &context() { thread_local Context c; return c; }
struct ContextScope
{
	bool active;
	ContextScope(const unsigned long *d_iorientclasses, long long iter, long long part_id, long long iclass,
			long long img_id, long long ibody, long long nr_images, long long nr_bodies, long long nr_active_classes)
		: active(enabled())
	{
		if (!active) return;
		Context &c = context();
		c.d_iorientclasses = d_iorientclasses;
		c.iter = iter; c.part_id = part_id; c.iclass = iclass; c.img_id = img_id; c.ibody = ibody;
		c.nr_images = nr_images; c.nr_bodies = nr_bodies; c.nr_active_classes = nr_active_classes;
		c.set = true;
	}
	~ContextScope() { if (active) context() = Context(); }
};

class Recorder
{
	std::string dir;
	long long rank = 0, max_calls = 8, skip = 0, only_iter = -1;
	uint64_t byte_cap = 2ull << 30;
	std::atomic<long long> eligible{0};
	std::atomic<uint64_t> bytes{0};
	std::atomic<unsigned long long> counts[d2c_capture_fmt::reason_count];
	std::mutex model_mutex, summary_mutex;
	std::set<uint64_t> models;

	Recorder()
	{
		for (auto &c : counts) c = 0;
		if (!enabled()) return;
		dir = env("RELION_D2C_CAPTURE_DIR");
		const char *r = env("OMPI_COMM_WORLD_RANK");
		if (!r) r = env("PMIX_RANK");
		if (!r) r = env("PMI_RANK");
		rank = r ? std::atoll(r) : 0;
		max_calls = envLL("RELION_D2C_CAPTURE_MAX", 8);
		skip = envLL("RELION_D2C_CAPTURE_SKIP", 0);
		only_iter = envLL("RELION_D2C_CAPTURE_ITER", -1);
		byte_cap = uint64_t(envLL("RELION_D2C_CAPTURE_BYTE_CAP", (long long)(2ull << 30)));
		if (mkdir(dir.c_str(), 0775) != 0 && errno != EEXIST)
			std::fprintf(stderr, "I21 capture: cannot create %s\n", dir.c_str());
	}

	std::string stem(long long call) const
	{
		return dir + "/rank" + std::to_string(rank) + "-call" + std::to_string(call);
	}

	template <class T> static void d2h(std::vector<T> &out, const T *src, size_t n, cudaStream_t s)
	{
		out.resize(n);
		if (n && cudaMemcpyAsync(out.data(), src, n * sizeof(T), cudaMemcpyDeviceToHost, s) != cudaSuccess)
			throw "device-to-host copy";
	}
	template <class T> static void array3D(std::vector<T> &out, cudaTextureObject_t tex, int x, int y, int z, cudaStream_t s)
	{
		cudaResourceDesc rd;
		if (cudaGetTextureObjectResourceDesc(&rd, tex) != cudaSuccess || rd.resType != cudaResourceTypeArray)
			throw "projector texture is not a 3D array";
		out.resize(size_t(x) * y * z);
		cudaMemcpy3DParms p = {};
		p.srcArray = rd.res.array.array;
		p.dstPtr = make_cudaPitchedPtr(out.data(), x * sizeof(T), x, y);
		p.extent = make_cudaExtent(x, y, z);
		p.kind = cudaMemcpyDeviceToHost;
		if (cudaMemcpy3DAsync(&p, s) != cudaSuccess) throw "model array copy";
	}

	void writeModel(const AccProjectorKernel &pk, cudaStream_t s, uint64_t &hash)
	{
		const int x = pk.mdlX, y = pk.mdlXY / pk.mdlX, z = pk.mdlZ;
		std::vector<XFLOAT> re, im;
		array3D(re, pk.mdlReal, x, y, z, s);
		array3D(im, pk.mdlImag, x, y, z, s);
		d2c_capture_fmt::Container c;
#if !defined(PROJECTOR_NO_TEXTURES)
		std::vector<float2> cplx;
		if (pk.mdlCplx) array3D(cplx, pk.mdlCplx, x, y, z, s);
#endif
		if (cudaStreamSynchronize(s) != cudaSuccess) throw "model sync";
		c.add("mdl_real", re);
		c.add("mdl_imag", im);
#if !defined(PROJECTOR_NO_TEXTURES)
		if (pk.mdlCplx) c.add("mdl_cplx", cplx);
#endif
		hash = c.combined_hash();
		std::lock_guard<std::mutex> lock(model_mutex);
		if (models.count(hash)) return;
		if (bytes.fetch_add(c.payload_bytes()) + c.payload_bytes() > byte_cap)
		{
			bytes -= c.payload_bytes();
			throw Reason::cap_bytes;
		}
		char name[32];
		std::snprintf(name, sizeof(name), "model-%016llx.bin", (unsigned long long)hash);
		std::string err;
		if (!d2c_capture_fmt::write(dir + "/" + name, c, byte_cap, err)) throw "model write";
		models.insert(hash);
	}

public:
	static Recorder &get() { static Recorder r; return r; }

	void count(Reason r) { ++counts[r]; }

	void summary()
	{
		if (!enabled()) return;
		std::lock_guard<std::mutex> lock(summary_mutex);
		const std::string path = dir + "/rank" + std::to_string(rank) + "-summary.txt";
		const std::string tmp = path + ".tmp";
		FILE *f = std::fopen(tmp.c_str(), "w");
		if (!f) return;
		for (int i = 0; i < d2c_capture_fmt::reason_count; ++i)
			std::fprintf(f, "%s %llu\n", d2c_capture_fmt::reason_name(i), counts[i].load());
		std::fprintf(f, "bytes %llu\n", (unsigned long long)bytes.load());
		std::fclose(f);
		std::rename(tmp.c_str(), path.c_str());
	}
	~Recorder() { summary(); }

	// Pending capture of one call; created before the launch, finished after it.
	struct Pending
	{
		long long call = -1;
		d2c_capture_fmt::Container c;
		d2c_capture_fmt::Meta m = {};
	};

	// Returns true if this call is selected and its inputs were captured.
	bool begin(Pending &p, const AccProjectorKernel &pk, const XFLOAT *tx, const XFLOAT *ty, const XFLOAT *tz,
			const XFLOAT *corr, const XFLOAT *re, const XFLOAT *im, const XFLOAT *eulers, const XFLOAT *diff2s,
			unsigned long O, unsigned long T, unsigned long P, cudaStream_t s)
	{
		const Context &ctx = context();
		if (!ctx.set) { count(Reason::no_context); return false; }
		if (ctx.nr_images != 1) { count(Reason::multi_image); return false; }
		if (ctx.nr_bodies > 1) { count(Reason::multi_body); return false; }
		if (ctx.nr_active_classes != 1) { count(Reason::multi_class); return false; }
		if (only_iter >= 0 && ctx.iter != only_iter) { count(Reason::other_iteration); return false; }
		const long long k = eligible++;
		if (k < skip) { count(Reason::skipped); return false; }
		if (k - skip >= max_calls) { count(Reason::cap_calls); return false; }
		p.call = k - skip;
		try
		{
			d2c_capture_fmt::Meta &m = p.m;
			m.O = O; m.T = T; m.P = P;
			m.impl = d2c_tiled::impl();
			m.mdlX = pk.mdlX; m.mdlY = pk.mdlXY / pk.mdlX; m.mdlZ = pk.mdlZ;
			m.imgX = pk.imgX; m.imgY = pk.imgY; m.imgZ = pk.imgZ;
			m.mdlInitY = pk.mdlInitY; m.mdlInitZ = pk.mdlInitZ; m.maxR = pk.maxR;
			m.padding_factor = pk.padding_factor;
#if !defined(PROJECTOR_NO_TEXTURES)
			m.has_cplx = pk.mdlCplx != 0;
#endif
			m.xfloat_bytes = sizeof(XFLOAT);
			m.rank = rank; m.call = p.call; m.iter = ctx.iter; m.part_id = ctx.part_id;
			m.iclass = ctx.iclass; m.img_id = ctx.img_id; m.ibody = ctx.ibody;
			m.nr_images = ctx.nr_images; m.nr_bodies = ctx.nr_bodies; m.nr_active_classes = ctx.nr_active_classes;
			writeModel(pk, s, m.model_hash);
			std::vector<XFLOAT> vtx, vty, vtz, vcorr, vre, vim, veul, vseed;
			std::vector<unsigned long> vmap;
			d2h(vtx, tx, T, s); d2h(vty, ty, T, s); d2h(vtz, tz, T, s);
			d2h(vcorr, corr, P, s); d2h(vre, re, P, s); d2h(vim, im, P, s);
			d2h(veul, eulers, size_t(O) * 9, s);
			d2h(vseed, diff2s, size_t(O) * T, s);
			if (ctx.d_iorientclasses) d2h(vmap, ctx.d_iorientclasses, O, s);
			if (cudaStreamSynchronize(s) != cudaSuccess) throw "input sync";
			p.c.add("trans_x", vtx); p.c.add("trans_y", vty); p.c.add("trans_z", vtz);
			p.c.add("corr", vcorr); p.c.add("fimg_real", vre); p.c.add("fimg_imag", vim);
			p.c.add("eulers", veul); p.c.add("seed", vseed);
			if (!vmap.empty()) p.c.add("iorientclasses", vmap);
			return true;
		}
		catch (Reason r) { count(r); }
		catch (const char *what)
		{
			std::fprintf(stderr, "I21 capture rank %lld call %lld failed: %s\n", rank, p.call, what);
			count(Reason::error);
		}
		p.call = -1;
		return false;
	}

	void finish(Pending &p, const XFLOAT *diff2s, cudaStream_t s)
	{
		try
		{
			const d2c_tiled::LaunchRecord &r = d2c_tiled::lastLaunch();
			d2c_capture_fmt::Meta &m = p.m;
			m.cfg = r.cfg; m.ksplit = r.grid_y; m.cps = r.cps;
			m.grid_x = r.grid_x; m.grid_y = r.grid_y; m.grid_z = r.grid_z; m.threads = r.threads;
			m.blocks_per_sm = r.blocks_per_sm; m.num_sms = r.num_sms;
			std::vector<XFLOAT> golden;
			if (cudaStreamSynchronize(s) != cudaSuccess) throw "launch sync";
			d2h(golden, diff2s, size_t(m.O) * m.T, s);
			if (cudaStreamSynchronize(s) != cudaSuccess) throw "golden sync";
			p.c.add("golden", golden);
			p.c.sections.insert(p.c.sections.begin(), d2c_capture_fmt::Section{"meta",
					std::vector<unsigned char>((const unsigned char *)&m, (const unsigned char *)&m + sizeof(m))});
			const uint64_t n = p.c.payload_bytes();
			if (bytes.fetch_add(n) + n > byte_cap) { bytes -= n; throw Reason::cap_bytes; }
			std::string err;
			if (!d2c_capture_fmt::write(stem(p.call) + ".bin", p.c, byte_cap, err)) throw "capture write";
			const std::string sidecar = stem(p.call) + ".json";
			if (FILE *f = std::fopen(sidecar.c_str(), "w"))
			{
				const char *sha = env("RELION_D2C_CAPTURE_SOURCE_SHA");
				std::fprintf(f, "{\"format\": \"RLND2C01\", \"version\": %u, \"rank\": %lld, \"call\": %lld, "
						"\"iter\": %lld, \"part_id\": %lld, \"iclass\": %lld, \"img_id\": %lld, \"ibody\": %lld, "
						"\"O\": %lld, \"T\": %lld, \"P\": %lld, \"impl\": %lld, \"cfg\": %lld, \"ksplit\": %lld, "
						"\"cps\": %lld, \"grid\": [%lld, %lld, %lld], \"threads\": %lld, \"blocks_per_sm\": %lld, "
						"\"num_sms\": %lld, \"model\": \"model-%016llx.bin\", \"has_cplx\": %lld, "
						"\"source_sha\": \"%s\"}\n",
						d2c_capture_fmt::version, (long long)m.rank, (long long)m.call, (long long)m.iter,
						(long long)m.part_id, (long long)m.iclass, (long long)m.img_id, (long long)m.ibody,
						(long long)m.O, (long long)m.T, (long long)m.P, (long long)m.impl, (long long)m.cfg,
						(long long)m.ksplit, (long long)m.cps, (long long)m.grid_x, (long long)m.grid_y,
						(long long)m.grid_z, (long long)m.threads, (long long)m.blocks_per_sm, (long long)m.num_sms,
						(unsigned long long)m.model_hash, (long long)m.has_cplx, sha ? sha : "unspecified");
				std::fclose(f);
			}
			count(Reason::captured);
			summary();
			return;
		}
		catch (Reason r) { count(r); }
		catch (const char *what)
		{
			std::fprintf(stderr, "I21 capture rank %lld call %lld failed: %s\n", rank, p.call, what);
			count(Reason::error);
		}
		summary();
	}
};

} // namespace d2c_capture
#endif
