#ifndef ACC_STAGE_TIMER_H_
#define ACC_STAGE_TIMER_H_
// Lightweight, env-gated per-stage timers for the accelerated E-step (testbed instrumentation).
// Enable with RELION_STAGE_TIMERS=1. Prints totals (wall, thread-CPU, calls) to stderr at exit.
// Overhead when disabled: one cached bool test per stage call.
#include <atomic>
#include <cstdio>
#include <cstdlib>
#include <ctime>
#include <chrono>
#include "src/i63_census.h"
#if defined(__has_include)
#if __has_include(<nvtx3/nvToolsExt.h>)
#include <nvtx3/nvToolsExt.h>
#define ACC_STAGE_HAVE_NVTX 1
#endif
#endif
// RELION_NVTX_STAGES=1 additionally emits one NVTX push/pop range per stage scope (for nsys census attribution).

namespace acc_stage_timer {
enum Stage { FT_CTF = 0, D2_COARSE, W_COARSE, D2_FINE, W_FINE, STORE_WSUMS, ONE_PARTICLE,
	FINE_SETUP, SW_PRECALC, SW_INIT, SW_COLLECT2, SW_PREP, SW_MAP, SW_GPU, SW_POST, SW_DLL, SW_CRIT,
	FT_PRIOR, FT_READ, FT_PREP, FT_POWER, FT_CTFC, FT_REST,
	SUB_PROJ, SUB_SHIFT, SUB_CTF, SUB_UNMASK, SUB_MASKFFT, SUB_FINAL, NSTAGES };
static const char *names[NSTAGES] = {"getFourierTransformsAndCtfs", "getAllSquaredDifferencesCoarse",
	"convertToWeights(coarse)", "getAllSquaredDifferencesFine", "convertToWeights(fine)", "storeWeightedSums",
	"accDoExpectationOneParticle(total)", "  fine projection setup + alloc", "  sws: precalculateShiftedImages", "  sws: init (wsum arrays)",
	"  sws: collect2 + setMetadata", "  sws: host prep (trans/Fimg/ctf/minvsig)", "  sws: eulers + sorted_weights", "  sws: wavg+BP launch + sync",
	"  sws: post loops (sigma2/scale)", "  sws: dLL logsigma2", "  sws: critical section (incl. wait)",
	"  ft: nonZeroPrior (orientation prior)", "  ft: readData", "  ft: mask/normalise/FFT", "  ft: powerClass", "  ft: CTF", "  ft: rest (beamtilt/window/...)",
	"  ft: sub other-body projection", "  ft: sub shift + sum", "  ft: sub CTF/aberration/MTF", "  ft: sub unmasked subtract",
	"  ft: sub mask iFFT/mask/FFT pair", "  ft: sub masked subtract + residual shifts"};
struct Registry {
	std::atomic<unsigned long long> wall[NSTAGES], cpu[NSTAGES], calls[NSTAGES];
	bool enabled, nvtx;
	Registry() {
		const char *e = std::getenv("RELION_STAGE_TIMERS");
		enabled = (e != nullptr && e[0] == '1');
		const char *n = std::getenv("RELION_NVTX_STAGES");
		nvtx = (n != nullptr && n[0] == '1');
		for (int i = 0; i < NSTAGES; i++) { wall[i] = 0; cpu[i] = 0; calls[i] = 0; }
		i63::set_stage_names(names, NSTAGES);   // I63: per-body copies of these stages (RELION_I63_CENSUS=1)
	}
	~Registry() {
		if (!enabled) return;
		std::fprintf(stderr, "\nSTAGE_TIMERS (summed over threads)\n");
		for (int i = 0; i < NSTAGES; i++)
			std::fprintf(stderr, "STAGE %-40s wall_s %10.3f cpu_s %10.3f calls %llu\n", names[i],
				wall[i] * 1e-9, cpu[i] * 1e-9, (unsigned long long) calls[i]);
	}
};
inline Registry &reg() { static Registry r; return r; }
inline unsigned long long thread_cpu_ns() {
	timespec ts; clock_gettime(CLOCK_THREAD_CPUTIME_ID, &ts);
	return (unsigned long long) ts.tv_sec * 1000000000ull + ts.tv_nsec;
}
struct Scope {
	int s; bool on; bool nv; std::chrono::steady_clock::time_point t0; unsigned long long c0;
	explicit Scope(int stage) : s(stage), on(reg().enabled || i63::enabled()), nv(reg().nvtx) {
#ifdef ACC_STAGE_HAVE_NVTX
		if (nv) nvtxRangePushA(names[stage]);
#endif
		if (on) { t0 = std::chrono::steady_clock::now(); c0 = thread_cpu_ns(); }
	}
	~Scope() {
#ifdef ACC_STAGE_HAVE_NVTX
		if (nv) nvtxRangePop();
#endif
		if (!on) return;
		Registry &r = reg();
		const unsigned long long w = (unsigned long long) std::chrono::duration_cast<std::chrono::nanoseconds>(std::chrono::steady_clock::now() - t0).count();
		const unsigned long long c = thread_cpu_ns() - c0;
		if (r.enabled)
		{
			r.wall[s] += w;
			r.cpu[s] += c;
			r.calls[s] += 1;
		}
		i63::stage_add(s, w, c);   // no-op unless RELION_I63_CENSUS=1
	}
};
// I63: one NVTX range per body of a particle ("body N") when RELION_NVTX_STAGES=1, for per-body trace attribution
struct BodyRange {
	bool nv;
	explicit BodyRange(int body) : nv(reg().nvtx) {
#ifdef ACC_STAGE_HAVE_NVTX
		if (nv) { char b[16]; std::snprintf(b, sizeof(b), "body %d", body); nvtxRangePushA(b); }
#endif
	}
	~BodyRange() {
#ifdef ACC_STAGE_HAVE_NVTX
		if (nv) nvtxRangePop();
#endif
	}
};
} // namespace acc_stage_timer
#define ACC_STAGE(stage, ...) do { acc_stage_timer::Scope _acc_stage_scope(acc_stage_timer::stage); __VA_ARGS__; } while (0)
#endif
