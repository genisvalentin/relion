#ifndef ACC_D2C_CAPTURE_FORMAT_H_
#define ACC_D2C_CAPTURE_FORMAT_H_
// I21: versioned container for integrated coarse diff2 (K1 tiled path) captures.
// Host-only, no RELION or CUDA dependencies: shared by the capture hook, the
// replay tool and the host unit test.
//
// File layout (little-endian host order, this testbed only):
//   char magic[8] = "RLND2C01"; uint32 version; uint32 section_count;
//   section_count x { char name[16]; uint64 bytes; uint64 fnv1a64; bytes of data }
// No trailing bytes. Files are written to <path>.tmp and renamed.
#include <cstdint>
#include <cstdio>
#include <cstring>
#include <string>
#include <vector>

namespace d2c_capture_fmt {

constexpr char magic[8] = {'R', 'L', 'N', 'D', '2', 'C', '0', '1'};
constexpr uint32_t version = 1;
constexpr size_t name_bytes = 16;
constexpr uint32_t max_sections = 64;

inline uint64_t fnv1a(const void *data, size_t n, uint64_t h = 1469598103934665603ULL)
{
	const unsigned char *p = static_cast<const unsigned char *>(data);
	for (size_t i = 0; i < n; ++i)
		h = (h ^ p[i]) * 1099511628211ULL;
	return h;
}

// Fixed per-call metadata. All integer fields are int64 so the struct has no padding.
struct Meta
{
	int64_t O, T, P;                          // orientations, translations, Fourier pixels
	int64_t impl, cfg, ksplit, cps;           // RELION_D2C_IMPL, resolved tile config, split-K, chunks/split
	int64_t grid_x, grid_y, grid_z, threads;  // actual launch geometry
	int64_t blocks_per_sm, num_sms;           // occupancy inputs of the split-K choice
	int64_t mdlX, mdlY, mdlZ, imgX, imgY, imgZ, mdlInitY, mdlInitZ, maxR;
	int64_t has_cplx;                         // K1 interleaved float2 texture present
	int64_t xfloat_bytes;
	int64_t rank, call, iter, part_id, iclass, img_id, ibody;
	int64_t nr_images, nr_bodies, nr_active_classes;
	uint64_t model_hash;                      // fnv1a over the model file's section hashes
	double padding_factor;
};
static_assert(sizeof(Meta) == 36 * 8, "Meta must stay padding-free");

// Exclusion/selection reasons, reported per rank.
enum Reason : int
{
	captured, cap_calls, cap_bytes, skipped, other_iteration,
	cc, data3d, ref2d, no_scratch, impl_off, dbg_mode, not_handled,
	no_context, multi_image, multi_body, multi_class, error, reason_count
};
inline const char *reason_name(int r)
{
	static const char *names[reason_count] = {
		"captured", "cap_calls", "cap_bytes", "skipped", "other_iteration",
		"cc", "data3d", "ref2d", "no_scratch", "impl_off", "dbg_mode", "not_handled",
		"no_context", "multi_image", "multi_body", "multi_class", "error"};
	return (r >= 0 && r < reason_count) ? names[r] : "unknown";
}

struct Section
{
	std::string name;
	std::vector<unsigned char> data;
};

struct Container
{
	std::vector<Section> sections;

	void add(const std::string &name, const void *data, size_t bytes)
	{
		Section s;
		s.name = name;
		s.data.resize(bytes);
		if (bytes) std::memcpy(s.data.data(), data, bytes);
		sections.push_back(std::move(s));
	}
	template <class T> void add(const std::string &name, const std::vector<T> &v)
	{
		add(name, v.data(), v.size() * sizeof(T));
	}
	const Section *find(const std::string &name) const
	{
		for (const auto &s : sections)
			if (s.name == name) return &s;
		return nullptr;
	}
	// Exact element count required; returns false on absence or size mismatch.
	template <class T> bool get(const std::string &name, size_t count, std::vector<T> &out) const
	{
		const Section *s = find(name);
		if (!s || s->data.size() != count * sizeof(T)) return false;
		out.resize(count);
		if (count) std::memcpy(out.data(), s->data.data(), s->data.size());
		return true;
	}
	uint64_t payload_bytes() const
	{
		uint64_t n = 0;
		for (const auto &s : sections) n += s.data.size();
		return n;
	}
	uint64_t combined_hash() const
	{
		uint64_t h = fnv1a(nullptr, 0);
		for (const auto &s : sections)
		{
			const uint64_t sh = fnv1a(s.data.data(), s.data.size());
			h = fnv1a(s.name.data(), s.name.size(), h);
			h = fnv1a(&sh, sizeof(sh), h);
		}
		return h;
	}
};

inline bool write(const std::string &path, const Container &c, uint64_t cap, std::string &err)
{
	if (c.sections.size() > max_sections) { err = "too many sections"; return false; }
	if (c.payload_bytes() > cap) { err = "byte cap exceeded"; return false; }
	for (const auto &s : c.sections)
		if (s.name.empty() || s.name.size() >= name_bytes) { err = "bad section name"; return false; }
	const std::string tmp = path + ".tmp";
	FILE *f = std::fopen(tmp.c_str(), "wb");
	if (!f) { err = "cannot open " + tmp; return false; }
	bool ok = std::fwrite(magic, 1, sizeof(magic), f) == sizeof(magic);
	const uint32_t head[2] = {version, uint32_t(c.sections.size())};
	ok = ok && std::fwrite(head, sizeof(head), 1, f) == 1;
	for (const auto &s : c.sections)
	{
		char name[name_bytes] = {};
		std::memcpy(name, s.name.data(), s.name.size());
		const uint64_t meta[2] = {uint64_t(s.data.size()), fnv1a(s.data.data(), s.data.size())};
		ok = ok && std::fwrite(name, 1, name_bytes, f) == name_bytes;
		ok = ok && std::fwrite(meta, sizeof(meta), 1, f) == 1;
		ok = ok && (s.data.empty() || std::fwrite(s.data.data(), 1, s.data.size(), f) == s.data.size());
	}
	ok = (std::fclose(f) == 0) && ok;
	if (!ok || std::rename(tmp.c_str(), path.c_str()) != 0)
	{
		std::remove(tmp.c_str());
		err = "write failed: " + path;
		return false;
	}
	return true;
}

inline bool read(const std::string &path, Container &c, uint64_t cap, std::string &err)
{
	c.sections.clear();
	FILE *f = std::fopen(path.c_str(), "rb");
	if (!f) { err = "cannot open " + path; return false; }
	struct Closer { FILE *f; ~Closer() { std::fclose(f); } } closer{f};
	char m[8];
	uint32_t head[2];
	if (std::fread(m, 1, 8, f) != 8 || std::memcmp(m, magic, 8) != 0) { err = "bad magic"; return false; }
	if (std::fread(head, sizeof(head), 1, f) != 1 || head[0] != version) { err = "bad version"; return false; }
	if (head[1] > max_sections) { err = "too many sections"; return false; }
	uint64_t total = 0;
	for (uint32_t i = 0; i < head[1]; ++i)
	{
		char name[name_bytes];
		uint64_t meta[2];
		if (std::fread(name, 1, name_bytes, f) != name_bytes || std::fread(meta, sizeof(meta), 1, f) != 1)
		{ err = "truncated section header"; return false; }
		if (name[name_bytes - 1] != 0) { err = "bad section name"; return false; }
		total += meta[0];
		if (meta[0] > cap || total > cap) { err = "byte cap exceeded"; return false; }
		Section s;
		s.name = name;
		s.data.resize(size_t(meta[0]));
		if (meta[0] && std::fread(s.data.data(), 1, s.data.size(), f) != s.data.size())
		{ err = "truncated section " + s.name; return false; }
		if (fnv1a(s.data.data(), s.data.size()) != meta[1]) { err = "hash mismatch in " + s.name; return false; }
		c.sections.push_back(std::move(s));
	}
	if (std::fgetc(f) != EOF) { err = "trailing bytes"; return false; }
	return true;
}

} // namespace d2c_capture_fmt
#endif
