#ifndef ACC_I86_SIG_ORIENT_H_
#define ACC_I86_SIG_ORIENT_H_
// I86-S1: drop fine orientations without a significant (orientation, translation) pair before the weighted-average
// and back-projection launches of storeWeightedSums.
//
// Both kernels already skip such orientations (wavg_tiled returns after its per-block compaction, BP8 never
// compacts a pair for them, the original kernels add nothing), so the per-(orientation, pixel) sums are unchanged.
// What goes away is the work spent on discovering that: one block per (pixel tile, orientation) in wavg_tiled
// that reads and ballots the orientation's weights, the weight scan of every BP8 block, and the Euler matrices and
// weight rows of those orientations in the host-to-device copies.
//
// Exactness: the kept rows and matrices are the stock ones in the stock order. wavg_tiled forms every
// (orientation, pixel) sum as before; only BP8's orientation-range split (computed from the shorter list) can group
// its register merges differently, which is the float-atomic class of difference BP8 already has run to run.
//
// RELION_I86_COMPACT=0 restores the stock launch over every fine orientation. RELION_I86_STATS=1 prints, per
// body/class, the calls, fine orientations and significant orientations at exit.
#include <atomic>
#include <cstdio>
#include <cstdlib>

namespace i86 {
inline int mode()
{
	static const int m = [] { const char *e = std::getenv("RELION_I86_COMPACT"); return (e != nullptr && *e) ? std::atoi(e) : 1; }();
	return m;
}
struct Stats {
	static const int N = 16;
	std::atomic<unsigned long long> calls[N], orients[N], sig_orients[N], sig_pairs[N], trans[N];
	bool enabled;
	Stats() {
		const char *e = std::getenv("RELION_I86_STATS");
		enabled = (e != nullptr && e[0] == '1');
		for (int i = 0; i < N; i++) { calls[i] = 0; orients[i] = 0; sig_orients[i] = 0; sig_pairs[i] = 0; trans[i] = 0; }
	}
	~Stats() {
		if (!enabled) return;
		for (int i = 0; i < N; i++)
			if (calls[i] > 0)
				std::fprintf(stderr, "I86_STATS index %d calls %llu fine_orientations %llu significant_orientations %llu (%.1f%%)"
					" significant_pairs %llu (%.2f per significant orientation) translations_per_call %.1f\n", i,
					(unsigned long long) calls[i], (unsigned long long) orients[i], (unsigned long long) sig_orients[i],
					orients[i] ? 100. * (double) sig_orients[i] / (double) orients[i] : 0.,
					(unsigned long long) sig_pairs[i], sig_orients[i] ? (double) sig_pairs[i] / (double) sig_orients[i] : 0.,
					calls[i] ? (double) trans[i] / (double) calls[i] : 0.);
	}
	void add(int idx, unsigned long long n, unsigned long long nsig, unsigned long long npairs, unsigned long long ntrans) {
		if (!enabled) return;
		if (idx < 0 || idx >= N) idx = N - 1;
		calls[idx] += 1; orients[idx] += n; sig_orients[idx] += nsig; sig_pairs[idx] += npairs; trans[idx] += ntrans;
	}
};
inline Stats &stats() { static Stats s; return s; }
} // namespace i86
#endif
