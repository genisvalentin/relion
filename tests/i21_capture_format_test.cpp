// I21 host test: capture container round trip, integrity, caps and reason names.
#include "src/acc/acc_d2c_capture_format.h"
#include <cstdio>
#include <string>
#include <unistd.h>

#define CHECK(x) do { if (!(x)) { std::fprintf(stderr, "line %d: %s\n", __LINE__, #x); return 1; } } while (0)
using namespace d2c_capture_fmt;

static void spoil(const std::string &path, long offset)
{
	FILE *f = std::fopen(path.c_str(), "r+b");
	std::fseek(f, offset, SEEK_SET);
	int c = std::fgetc(f);
	std::fseek(f, offset, SEEK_SET);
	std::fputc(c ^ 0x5a, f);
	std::fclose(f);
}

int main()
{
	char tmpl[] = "/tmp/i21-fmt-XXXXXX";
	const std::string dir = mkdtemp(tmpl);
	const std::string path = dir + "/c.bin";
	Meta m = {};
	m.O = 3; m.T = 2; m.P = 5; m.cfg = 57; m.model_hash = 0x1234; m.padding_factor = 1.0;
	Container c;
	c.add("meta", &m, sizeof(m));
	const std::vector<float> seed = {1, 2, 3, 4, 5, 6};
	c.add("seed", seed);
	c.add("empty", nullptr, 0);
	std::string err;
	CHECK(write(path, c, 1 << 20, err));
	CHECK(access((path + ".tmp").c_str(), F_OK) != 0);

	Container r;
	CHECK(read(path, r, 1 << 20, err));
	CHECK(r.sections.size() == 3 && r.combined_hash() == c.combined_hash());
	std::vector<float> got;
	CHECK(r.get("seed", 6, got) && got == seed);
	CHECK(!r.get("seed", 5, got));            // exact count enforced
	CHECK(!r.get("missing", 0, got));
	std::vector<Meta> mm;
	CHECK(r.get("meta", 1, mm) && mm[0].cfg == 57 && mm[0].model_hash == 0x1234);

	CHECK(!write(dir + "/big.bin", c, 8, err) && err == "byte cap exceeded");
	CHECK(access((dir + "/big.bin").c_str(), F_OK) != 0);
	CHECK(!read(path, r, 8, err) && err == "byte cap exceeded");
	Container bad;
	bad.add("a-name-that-is-too-long", seed);
	CHECK(!write(dir + "/bad.bin", bad, 1 << 20, err));

	// Corrupt payload byte -> hash mismatch; magic -> rejected; trailing byte -> rejected.
	const long first_payload = 8 + 8 + 16 + 16;
	spoil(path, first_payload);
	CHECK(!read(path, r, 1 << 20, err) && err == "hash mismatch in meta");
	CHECK(write(path, c, 1 << 20, err));
	spoil(path, 0);
	CHECK(!read(path, r, 1 << 20, err) && err == "bad magic");
	CHECK(write(path, c, 1 << 20, err));
	FILE *f = std::fopen(path.c_str(), "ab"); std::fputc(0, f); std::fclose(f);
	CHECK(!read(path, r, 1 << 20, err) && err == "trailing bytes");
	CHECK(write(path, c, 1 << 20, err));
	CHECK(truncate(path.c_str(), 40) == 0);
	CHECK(!read(path, r, 1 << 20, err));

	CHECK(std::string(reason_name(captured)) == "captured" && std::string(reason_name(error)) == "error");
	CHECK(std::string(reason_name(reason_count)) == "unknown");
	std::printf("i21 capture format: all checks passed\n");
	return 0;
}
