#include "src/d4_pass3.h"
#include <cstdlib>
#include <cstring>
#include <mutex>
#include <iostream>
#include <iomanip>
#include <sstream>

namespace d4p3
{
static std::mutex g_mutex;
static double g_cnt[C_N] = {0};

bool requested()
{
	static const bool on = [] {
		const char *e = getenv("RELION_D4_PASS3");
		return e != nullptr && e[0] != '\0' && strcmp(e, "0") != 0;
	}();
	return on;
}

int fromIter()
{
	static const int k = [] {
		const char *e = getenv("RELION_D4_PASS3_FROM");
		return (e != nullptr && e[0] != '\0') ? atoi(e) : 1;
	}();
	return k;
}

bool localSearches()
{
	static const bool on = [] {
		const char *e = getenv("RELION_D4_PASS3_LOCAL");
		return !(e != nullptr && strcmp(e, "0") == 0);
	}();
	return on;
}

bool allowNonAuto()
{
	static const bool on = [] {
		const char *e = getenv("RELION_D4_PASS3_ALLOW_NONAUTO");
		return e != nullptr && e[0] != '\0' && strcmp(e, "0") != 0;
	}();
	return on;
}

bool gateResol()
{
	static const bool on = [] {
		const char *e = getenv("RELION_D4_PASS3_GATE");
		if (e == nullptr || e[0] == '\0') return false;
		if (strcmp(e, "resol") != 0)
		{
			std::cerr << " RELION_D4_PASS3_GATE=" << e << ": unknown value (only 'resol' is implemented)" << std::endl;
			exit(1);
		}
		return true;
	}();
	return on;
}

void reportGate(int iter, int on, double req, double fine)
{
	std::ostringstream os;
	os << " D4P3 it=" << iter << " gate=" << (on ? "on" : "off") << std::setprecision(6) << " req=" << req << " fine=" << fine;
	std::cout << os.str() << std::endl;
}

void add(long parents, long children, long leaves, long sig2, double us)
{
	std::lock_guard<std::mutex> lk(g_mutex);
	g_cnt[C_PARTICLES] += 1;
	g_cnt[C_PARENTS] += parents;
	g_cnt[C_CHILDREN] += children;
	g_cnt[C_LEAVES] += leaves;
	g_cnt[C_SIG2] += sig2;
	g_cnt[C_US] += us;
}

void take(double *out)
{
	std::lock_guard<std::mutex> lk(g_mutex);
	for (int i = 0; i < C_N; i++)
	{
		out[i] = g_cnt[i];
		g_cnt[i] = 0;
	}
}

void report(int iter, const double *g)
{
	// format in a private stream: std::cout's precision/flags must stay untouched (RELION's own output uses them)
	std::ostringstream os;
	os << " D4P3 it=" << iter << " active=" << (g[C_PARTICLES] > 0 ? 1 : 0)
	   << " parents=" << (long long)g[C_PARENTS] << " children=" << (long long)g[C_CHILDREN]
	   << " pass3_ms=" << std::fixed << std::setprecision(1) << g[C_US] / 1000.
	   << " particles=" << (long long)g[C_PARTICLES] << " leaves=" << (long long)g[C_LEAVES]
	   << " sig2=" << (long long)g[C_SIG2];
	std::cout << os.str() << std::endl;
}

bool dumpEnabled()
{
	return !dumpDir().empty();
}

const std::string &dumpDir()
{
	static const std::string d = [] {
		const char *e = getenv("RELION_D4_PASS3_DUMP");
		return std::string(e ? e : "");
	}();
	return d;
}

int dumpPerThread()
{
	static const int n = [] {
		const char *e = getenv("RELION_D4_PASS3_DUMP_N");
		return (e != nullptr && e[0] != '\0') ? atoi(e) : 4;
	}();
	return n;
}
}
