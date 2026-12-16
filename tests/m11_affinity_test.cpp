// POL-M11: standalone test of the worker placement planner on synthetic sysfs
// trees. Build: g++ -std=c++17 -O1 -I<repo> m11_affinity_test.cpp <repo>/src/jaz/single_particle/motion/m11_affinity.cpp -lpthread
#include "src/jaz/single_particle/motion/m11_affinity.h"

#include <cstdio>
#include <cstdlib>
#include <fstream>
#include <string>
#include <sys/stat.h>
#include <vector>

static int failures = 0;

static void mkdirs(const std::string& p)
{
	std::string cur;
	for (size_t i = 0; i < p.size(); i++)
	{
		cur += p[i];
		if (p[i] == '/' || i + 1 == p.size()) mkdir(cur.c_str(), 0755);
	}
}

static void put(const std::string& path, const std::string& v)
{
	std::ofstream(path.c_str()) << v << "\n";
}

// sockets x cores x smt, Linux numbering: cpu = smt*sockets*cores + socket*cores + core
static std::string makeNode(const std::string& root, int sockets, int cores, int smt, bool hybrid = false)
{
	const int n = sockets * cores * smt;
	mkdirs(root);
	put(root + "/online", "0-" + std::to_string(n - 1));
	for (int t = 0; t < smt; t++)
	for (int s = 0; s < sockets; s++)
	for (int c = 0; c < cores; c++)
	{
		const int cpu = t * sockets * cores + s * cores + c;
		const std::string d = root + "/cpu" + std::to_string(cpu);
		mkdirs(d + "/topology");
		mkdirs(d + "/cpufreq");
		put(d + "/topology/physical_package_id", std::to_string(s));
		put(d + "/topology/core_id", std::to_string(c));
		put(d + "/cpufreq/cpuinfo_max_freq", (hybrid && c >= cores / 2) ? "2000000" : "3300000");
	}
	return root;
}

static std::vector<int> range(int a, int b) { std::vector<int> v; for (int i = a; i <= b; i++) v.push_back(i); return v; }

static void expect(bool ok, const char* what, const std::string& note)
{
	std::printf("%s  %s  (%s)\n", ok ? "PASS" : "FAIL", what, note.c_str());
	if (!ok) failures++;
}

int main()
{
	const std::string base = "/tmp/m11_affinity_test";
	std::system(("rm -rf " + base).c_str());
	const std::string r430 = makeNode(base + "/r430", 2, 10, 2);  // 2 x E5-2660 v3, HT on
	const std::string one = makeNode(base + "/one", 1, 6, 2);
	const std::string hyb = makeNode(base + "/hyb", 2, 8, 2, true);
	std::string note;

	// R430, --j 40 --mg_workers 4: workers 0,2 -> socket 0 (0-9,20-29), 1,3 -> socket 1
	{
		auto p = m11::detail::planFromTopology(r430, range(0, 39), 4, 10, 1, 0, false, note);
		std::vector<int> s0 = range(0, 9), s1 = range(10, 19);
		for (int c = 20; c <= 29; c++) s0.push_back(c);
		for (int c = 30; c <= 39; c++) s1.push_back(c);
		expect(p.size() == 4 && p[0].cpus == s0 && p[1].cpus == s1 && p[2].cpus == s0 && p[3].cpus == s1
		       && p[0].socket == 0 && p[1].socket == 1, "R430 j40 K4 -> socket halves", note);
	}
	// R430, --j 20 --mg_workers 4 (no HT use): still socket-bound, 10 threads per socket
	{
		auto p = m11::detail::planFromTopology(r430, range(0, 39), 4, 5, 1, 0, false, note);
		expect(p.size() == 4 && p[0].cpus.size() == 20, "R430 j20 K4 -> socket halves", note);
	}
	// K=3 on 2 sockets: not a multiple -> no binding
	{
		auto p = m11::detail::planFromTopology(r430, range(0, 39), 3, 13, 1, 0, false, note);
		expect(p.empty(), "R430 K3 -> none", note);
	}
	// oversubscribed (K=4, T=12 -> 24 threads per 20-CPU socket) -> none
	{
		auto p = m11::detail::planFromTopology(r430, range(0, 39), 4, 12, 1, 0, false, note);
		expect(p.empty(), "R430 oversubscribed -> none", note);
	}
	// single socket -> none (auto); per-core mode binds disjoint cores
	{
		auto p = m11::detail::planFromTopology(one, range(0, 11), 2, 6, 1, 0, false, note);
		expect(p.empty(), "single socket auto -> none", note);
		auto q = m11::detail::planFromTopology(one, range(0, 11), 2, 6, 1, 0, true, note);
		expect(q.size() == 2 && q[0].cores == 3 && q[0].cpus.size() == 6, "single socket cores mode -> 3 cores each", note);
	}
	// hybrid (different max clocks) -> none
	{
		auto p = m11::detail::planFromTopology(hyb, range(0, 31), 4, 8, 1, 0, false, note);
		expect(p.empty(), "hybrid -> none", note);
	}
	// two MPI ranks sharing the whole R430 (Slurm task/none): rank r -> socket r
	{
		auto p0 = m11::detail::planFromTopology(r430, range(0, 39), 2, 10, 2, 0, false, note);
		auto p1 = m11::detail::planFromTopology(r430, range(0, 39), 2, 10, 2, 1, false, note);
		expect(p0.size() == 2 && p1.size() == 2 && p0[0].socket == 0 && p1[0].socket == 1
		       && p0[0].cpus.size() == 20, "2 local ranks on shared node -> one socket each", note);
	}
	// rank already restricted by Slurm (allowed = socket 1 only): used as is
	{
		std::vector<int> s1 = range(10, 19);
		for (int c = 30; c <= 39; c++) s1.push_back(c);
		auto p = m11::detail::planFromTopology(r430, s1, 2, 10, 2, 0, false, note);
		expect(p.empty(), "restricted single-socket rank, auto -> none", note);
	}
	std::system(("rm -rf " + base).c_str());
	std::printf("%d failure(s)\n", failures);
	return failures ? 1 : 0;
}
