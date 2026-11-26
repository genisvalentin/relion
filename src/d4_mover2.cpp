#include "src/d4_mover2.h"
#include <cstdlib>
#include <cstring>
#include <mutex>
#include <iostream>
#include <iomanip>
#include <sstream>

namespace d4m2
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
	static const bool on = envOn("RELION_D4_MOVER2");
	return on;
}

double factor()
{
	static const double f = [] {
		const char *e = getenv("RELION_D4_MOVER2_FACTOR");
		return (e != nullptr && e[0] != '\0') ? atof(e) : 6.;
	}();
	return f;
}

bool allowNonAuto()
{
	static const bool on = envOn("RELION_D4_MOVER2_ALLOW_NONAUTO");
	return on;
}

int testOrder()
{
	static const int o = [] {
		const char *e = getenv("RELION_D4_MOVER2_TEST_ORDER");
		return (e != nullptr && e[0] != '\0') ? atoi(e) : -1;
	}();
	return o;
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

void report(int iter, int mixed, const double *g, double thr, int frozen_order)
{
	std::ostringstream os;
	const double pct = g[C_PARTICLES] > 0 ? 100. * g[C_MOVERS] / g[C_PARTICLES] : 0.;
	os << " D4M2 iter=" << iter << " mixed=" << mixed << " movers=" << (long long)g[C_MOVERS] << " (" << std::fixed
	   << std::setprecision(2) << pct << "%) passA_s=" << g[C_US_A] * 1e-6 << " passB_s=" << g[C_US_B] * 1e-6
	   << " pdfdir_dropped=" << (long long)g[C_DROPPED] << " pdfdir_dropped_w=" << std::setprecision(4) << g[C_DROPPED_W]
	   << " particles=" << (long long)g[C_PARTICLES] << " unknown_history=" << (long long)g[C_UNKNOWN]
	   << " thr_deg=" << std::setprecision(4) << thr << " factor=" << std::setprecision(3) << factor()
	   << " passA_order=" << frozen_order;
	std::cout << os.str() << std::endl;
}

void reportGateA(int iter, int on, double req, double fine)
{
	std::ostringstream os;
	os << " D4M2P3 it=" << iter << " passA_gate=" << (on ? "on" : "off") << std::setprecision(6) << " req=" << req
	   << " fine=" << fine;
	std::cout << os.str() << std::endl;
}
}
