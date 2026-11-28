#include "src/d4_ladder.h"
#include <cstdlib>
#include <cstring>
#include <mutex>
#include <iostream>
#include <iomanip>
#include <sstream>

namespace d4l
{
static std::mutex g_mutex;
static double g_cnt[C_N] = {0};

static bool envOn(const char *name)
{
	const char *e = getenv(name);
	return e != nullptr && e[0] != '\0' && strcmp(e, "0") != 0;
}

const char *eventName(int ev)
{
	switch (ev)
	{
	case EV_S2_S3: return "S2->S3";
	case EV_S3_S4: return "S3->S4";
	case EV_S4_LOCAL: return "S4->local";
	case EV_DEEPER: return "S->S+1";
	case EV_GLOBAL_FINE: return "global-fine";
	default: return "none";
	}
}

bool requested()
{
	static const bool on = envOn("RELION_D4_LADDER") || envOn("RELION_D4_LADDER_GLOBAL");
	return on;
}

bool globalOnly()
{
	static const bool on = envOn("RELION_D4_LADDER_GLOBAL");
	return on;
}

int maxStage()
{
	static const int m = [] {
		const char *e = getenv("RELION_D4_LADDER_MAX_STAGE");
		const int v = (e != nullptr && e[0] != '\0') ? atoi(e) : (globalOnly() ? 8 : 4);
		if (v < 2 || v > 9 || (!globalOnly() && v != 4))
		{
			std::cerr << " RELION_D4_LADDER_MAX_STAGE=" << v << ": expected 2..9 with RELION_D4_LADDER_GLOBAL=1 (4 otherwise)" << std::endl;
			exit(1);
		}
		return v;
	}();
	return m;
}

bool fastEnumForced()
{
	static const bool on = envOn("RELION_D4_LADDER_FAST_ENUM");
	return on;
}

int testStage()
{
	static const int s = [] {
		const char *e = getenv("RELION_D4_LADDER_TEST_STAGE");
		if (e == nullptr || e[0] == '\0') return 0;
		const int v = atoi(e);
		if (v < 2 || v > 4)
		{
			std::cerr << " RELION_D4_LADDER_TEST_STAGE=" << e << ": expected 2, 3, or 4" << std::endl;
			exit(1);
		}
		return v;
	}();
	return s;
}

bool allowNonAuto()
{
	static const bool on = envOn("RELION_D4_LADDER_ALLOW_NONAUTO") || (testStage() > 0);
	return on;
}

int refOversampling()
{
	static const int r = [] {
		const char *e = getenv("RELION_D4_LADDER_REF_OVERSAMPLING");
		if (e == nullptr || e[0] == '\0') return 0;
		const int v = atoi(e);
		if (v < 0 || v > 6)
		{
			std::cerr << " RELION_D4_LADDER_REF_OVERSAMPLING=" << e << ": out of range" << std::endl;
			exit(1);
		}
		return v;
	}();
	return r;
}

bool dumpEnabled()
{
	return !dumpDir().empty();
}

const std::string &dumpDir()
{
	static const std::string d = [] {
		const char *e = getenv("RELION_D4_LADDER_DUMP");
		return std::string(e ? e : "");
	}();
	return d;
}

int dumpPerThread()
{
	static const int n = [] {
		const char *e = getenv("RELION_D4_LADDER_DUMP_N");
		return (e != nullptr && e[0] != '\0') ? atoi(e) : 4;
	}();
	return n;
}

void addParticle()
{
	std::lock_guard<std::mutex> lk(g_mutex);
	g_cnt[C_PARTICLES] += 1.;
}

void addPass3(long sig2, long parents, long children, long leaves, double us)
{
	std::lock_guard<std::mutex> lk(g_mutex);
	g_cnt[C_SIG2] += (double)sig2;
	g_cnt[C_P3_PARENTS] += (double)parents;
	g_cnt[C_P3_CHILDREN] += (double)children;
	g_cnt[C_P3_LEAVES] += (double)leaves;
	g_cnt[C_P3_US] += us;
}

void addPass4(long sig3, long parents, long children, long leaves, double us)
{
	std::lock_guard<std::mutex> lk(g_mutex);
	g_cnt[C_SIG3] += (double)sig3;
	g_cnt[C_P4_PARENTS] += (double)parents;
	g_cnt[C_P4_CHILDREN] += (double)children;
	g_cnt[C_P4_LEAVES] += (double)leaves;
	g_cnt[C_P4_US] += us;
}

void addPassDeep(long sig, long parents, long children, long leaves, double us)
{
	std::lock_guard<std::mutex> lk(g_mutex);
	(void)sig; (void)parents; (void)children;
	g_cnt[C_PD_LEAVES] += (double)leaves;
	g_cnt[C_PD_US] += us;
}

void take(double *out)
{
	std::lock_guard<std::mutex> lk(g_mutex);
	for (int i = 0; i < C_N; i++)
	{
		out[i] = g_cnt[i];
		g_cnt[i] = 0.;
	}
}

void report(int iter, int stage, int v, double finest_deg, int event, const double *g)
{
	std::ostringstream os;
	os << " D4L iter=" << iter
	   << " stage=" << stage
	   << " v=" << v
	   << " finest=" << std::defaultfloat << std::setprecision(8) << finest_deg
	   << " event=" << eventName(event)
	   << " p3_parents=" << (long long)g[C_P3_PARENTS]
	   << " p3_children=" << (long long)g[C_P3_CHILDREN]
	   << " p3_leaves=" << (long long)g[C_P3_LEAVES]
	   << " p3_ms=" << std::fixed << std::setprecision(1) << g[C_P3_US] / 1000.
	   << " p4_parents=" << (long long)g[C_P4_PARENTS]
	   << " p4_children=" << (long long)g[C_P4_CHILDREN]
	   << " p4_leaves=" << (long long)g[C_P4_LEAVES]
	   << " p4_ms=" << std::fixed << std::setprecision(1) << g[C_P4_US] / 1000.
	   << " pdeep_leaves=" << (long long)g[C_PD_LEAVES]
	   << " pdeep_ms=" << std::fixed << std::setprecision(1) << g[C_PD_US] / 1000.
	   << " particles=" << (long long)g[C_PARTICLES]
	   << " sig2=" << (long long)g[C_SIG2]
	   << " sig3=" << (long long)g[C_SIG3];
	std::cout << os.str() << std::endl;
}
}
