#ifndef I49_TIMER_H_
#define I49_TIMER_H_
// I49 (testbed instrumentation): env-gated wall-clock scopes for the serial phases of an iteration
// (E-step set-up/teardown, combine, symmetrise, M-step, reconstruct sub-steps, solvent flattening, writes).
// Enable with RELION_MSTEP_TIMERS=1; totals per process are printed to stderr at exit.
// Cost when disabled: one cached bool test per scope.
#include <chrono>
#include <cstdio>
#include <cstdlib>
#include <map>
#include <mutex>
#include <string>
#include <vector>
#include "src/i63_census.h"

namespace i49t {
struct Registry {
	bool enabled;
	std::mutex mu;
	std::map<std::string, std::pair<double, long> > tot;
	std::vector<std::string> order;
	Registry() {
		const char *e = std::getenv("RELION_MSTEP_TIMERS");
		enabled = (e != nullptr && e[0] == '1');
	}
	~Registry() {
		if (!enabled || tot.empty()) return;
		const char *r = std::getenv("OMPI_COMM_WORLD_RANK");
		for (const std::string &k : order)
			std::fprintf(stderr, "MSTEP rank=%s %-40s wall_s %9.3f calls %ld\n", r ? r : "-", k.c_str(), tot[k].first, tot[k].second);
	}
	void add(const char *name, double s) {
		std::lock_guard<std::mutex> g(mu);
		auto it = tot.find(name);
		if (it == tot.end()) { order.push_back(name); tot[name] = std::make_pair(s, 1L); }
		else { it->second.first += s; it->second.second += 1; }
	}
};
inline Registry &reg() { static Registry r; return r; }
struct Scope {
	const char *name; bool on; std::chrono::steady_clock::time_point t0;
	explicit Scope(const char *n) : name(n), on(reg().enabled || i63::enabled()) { if (on) t0 = std::chrono::steady_clock::now(); }
	~Scope()
	{
		if (!on) return;
		const double s = std::chrono::duration<double>(std::chrono::steady_clock::now() - t0).count();
		if (reg().enabled) reg().add(name, s);
		i63::phase_add(name, s);   // I63: per iteration and body tag (no-op unless RELION_I63_CENSUS=1)
	}
};
} // namespace i49t

#define I49_CAT2(a, b) a##b
#define I49_CAT(a, b) I49_CAT2(a, b)
#define I49_SCOPE(name) i49t::Scope I49_CAT(_i49_scope_, __LINE__)(name)

#endif
