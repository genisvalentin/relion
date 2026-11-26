#include "src/d4_mover.h"
#include <cstdlib>
#include <cstring>
#include <mutex>
#include <iostream>
#include <iomanip>
#include <sstream>

namespace d4m
{
static std::mutex g_mutex;
static double g_cnt[C_N] = {0};

static bool envOn(const char *name)
{
	const char *e = getenv(name);
	return e != nullptr && e[0] != '\0' && strcmp(e, "0") != 0;
}

bool requested()
{
	static const bool on = envOn("RELION_D4_MOVER");
	return on;
}

double factor()
{
	static const double f = [] {
		const char *e = getenv("RELION_D4_MOVER_FACTOR");
		return (e != nullptr && e[0] != '\0') ? atof(e) : 6.;
	}();
	return f;
}

int cap()
{
	static const int c = [] {
		const char *e = getenv("RELION_D4_MOVER_CAP");
		return (e != nullptr && e[0] != '\0') ? atoi(e) : 2;
	}();
	return c;
}

double maxCoarse()
{
	static const double m = [] {
		const char *e = getenv("RELION_D4_MOVER_MAX_COARSE");
		return (e != nullptr && e[0] != '\0') ? atof(e) : 5e7;
	}();
	return m;
}

bool allowNonAuto()
{
	static const bool on = envOn("RELION_D4_MOVER_ALLOW_NONAUTO");
	return on;
}

void add(int idx, double v)
{
	std::lock_guard<std::mutex> lk(g_mutex);
	g_cnt[idx] += v;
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
	std::ostringstream os;
	const double pct = g[C_ELIGIBLE] > 0 ? 100. * g[C_MOVERS] / g[C_ELIGIBLE] : 0.;
	const double share = g[C_US_ALL] > 0 ? 100. * g[C_US_MOVER] / g[C_US_ALL] : 0.;
	os << " D4M iter=" << iter << " movers=" << (long long)g[C_MOVERS] << " (" << std::fixed << std::setprecision(2) << pct
	   << "%) capped=" << (long long)g[C_CAPPED] << " eligible=" << (long long)g[C_ELIGIBLE]
	   << " oversize=" << (long long)g[C_OVERSIZE] << " unknown_history=" << (long long)g[C_UNKNOWN] << " factor=" << std::setprecision(3) << factor()
	   << " cap=" << cap() << " mover_time_share=" << std::setprecision(1) << share << "%"
	   << " mover_thread_s=" << std::setprecision(2) << g[C_US_MOVER] * 1e-6
	   << " all_thread_s=" << g[C_US_ALL] * 1e-6;
	std::cout << os.str() << std::endl;
}
}
