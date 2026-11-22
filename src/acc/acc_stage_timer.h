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

namespace acc_stage_timer {
enum Stage { FT_CTF = 0, D2_COARSE, W_COARSE, D2_FINE, W_FINE, STORE_WSUMS, ONE_PARTICLE, NSTAGES };
static const char *names[NSTAGES] = {"getFourierTransformsAndCtfs", "getAllSquaredDifferencesCoarse",
	"convertToWeights(coarse)", "getAllSquaredDifferencesFine", "convertToWeights(fine)", "storeWeightedSums",
	"accDoExpectationOneParticle(total)"};
struct Registry {
	std::atomic<unsigned long long> wall[NSTAGES], cpu[NSTAGES], calls[NSTAGES];
	bool enabled;
	Registry() {
		const char *e = std::getenv("RELION_STAGE_TIMERS");
		enabled = (e != nullptr && e[0] == '1');
		for (int i = 0; i < NSTAGES; i++) { wall[i] = 0; cpu[i] = 0; calls[i] = 0; }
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
	int s; bool on; std::chrono::steady_clock::time_point t0; unsigned long long c0;
	explicit Scope(int stage) : s(stage), on(reg().enabled) {
		if (on) { t0 = std::chrono::steady_clock::now(); c0 = thread_cpu_ns(); }
	}
	~Scope() {
		if (!on) return;
		Registry &r = reg();
		r.wall[s] += (unsigned long long) std::chrono::duration_cast<std::chrono::nanoseconds>(std::chrono::steady_clock::now() - t0).count();
		r.cpu[s] += thread_cpu_ns() - c0;
		r.calls[s] += 1;
	}
};
} // namespace acc_stage_timer

// ---- named CTIC/CTOC timers (diagnostics build only: -DACC_NAMED_TIMERS) ----
#ifdef ACC_NAMED_TIMERS
#include <map>
#include <mutex>
#include <string>
namespace acc_stage_timer {
struct NamedAcc { double wall = 0, cpu = 0; unsigned long long calls = 0; };
struct NamedReg {
	std::mutex m; std::map<std::string, NamedAcc> acc;
	~NamedReg() {
		if (!reg().enabled) return;
		for (auto &kv : acc) std::fprintf(stderr, "NAMED %-40s wall_s %10.3f cpu_s %10.3f calls %llu\n", kv.first.c_str(), kv.second.wall, kv.second.cpu, kv.second.calls);
	}
};
inline NamedReg &nreg() { static NamedReg r; return r; }
struct Open { std::chrono::steady_clock::time_point t0; unsigned long long c0; };
inline std::map<std::string, Open> &tl_open() { thread_local std::map<std::string, Open> o; return o; }
inline void named_tic(const char *n) { if (!reg().enabled) return; Open &o = tl_open()[n]; o.t0 = std::chrono::steady_clock::now(); o.c0 = thread_cpu_ns(); }
inline void named_toc(const char *n) {
	if (!reg().enabled) return;
	auto it = tl_open().find(n); if (it == tl_open().end()) return;
	double w = std::chrono::duration<double>(std::chrono::steady_clock::now() - it->second.t0).count();
	double c = (thread_cpu_ns() - it->second.c0) * 1e-9;
	std::lock_guard<std::mutex> g(nreg().m); NamedAcc &a = nreg().acc[n]; a.wall += w; a.cpu += c; a.calls++;
}
}
#endif
#define ACC_STAGE(stage, ...) do { acc_stage_timer::Scope _acc_stage_scope(acc_stage_timer::stage); __VA_ARGS__; } while (0)
#endif
