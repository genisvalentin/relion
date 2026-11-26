#ifndef RELION_D4_PASS3_H
#define RELION_D4_PASS3_H
// D4 pass 3 (opt-in research arm, RELION_D4_PASS3=1; unset/0 = native two-pass E-step, byte-identical code path).
//
// In eligible GLOBAL auto-refine likelihood updates (orientational_prior_mode == NOPRIOR, adaptive oversampling > 0,
// not the first-iteration CC update, not the final joined all-data update, single body/image, 3D/2D non-helical,
// non-tomo), after RELION's native pass 2 (fine pass at adaptive_oversampling A) the accelerated E-step adds an
// ANGULAR-ONLY third pass:
//   * parents  = every pass-2 orientation (class, coarse dir/psi, oversampled rot index at level A) that carries at
//                least one pass-2 sample with weight >= the native pass-2 significance threshold (all of them, not
//                just the best);
//   * children = the orientations at level A+1 inside each parent cell (HEALPix nested children x psi halves:
//                8 per parent in 3D, 2 in 2D), each scored at exactly the parent's significant pass-2 translations
//                (oversampled at A; no further translation oversampling);
//   * every significant pass-2 sample (o2, t) is REPLACED by its children (o3_k, t); non-significant pass-2 samples
//     contribute zero (as in native). Each child carries the parent's prior divided by the number of children
//     (implemented as the parent's coarse prior density for every child: the common 1/n factor cancels in the
//     single per-particle normalisation because every retained leaf is a level-A+1 child);
//   * the pass-3 leaves are normalised once per particle (native fine weight conversion incl. its own adaptive
//     significance) and fed to the native storeWeightedSums / metadata as RELION's finest pass.
// RELION_D4_PASS3_FROM=k restricts it to iterations >= k (the activation depends only on env + iteration number,
// so --continue restarts reproduce it). RELION_D4_PASS3_DUMP=<dir> (+ RELION_D4_PASS3_DUMP_N=<n per thread>, default
// 4) writes a per-particle debug dump for the host-side correctness check (tests/d4p3_check.py).
#include <string>
#include <cstdio>

namespace d4p3
{
// RELION_D4_PASS3 set to a non-empty value other than "0" (cached).
bool requested();
// RELION_D4_PASS3_FROM (default 1, cached).
int fromIter();
// RELION_D4_PASS3_ALLOW_NONAUTO=1: test-only, also engage in non-auto-refine global runs (L2 regimes such as G3).
bool allowNonAuto();

// Per-expectation counters (process-wide, thread safe). Index: 0 particles, 1 parents, 2 children (orientations),
// 3 leaves (child x translation samples), 4 significant pass-2 samples, 5 pass-3 host microseconds (summed over
// threads), 6 particles where pass 3 was eligible but skipped (not used: always 0 unless an error path is added).
enum { C_PARTICLES = 0, C_PARENTS, C_CHILDREN, C_LEAVES, C_SIG2, C_US, C_N };
void add(long parents, long children, long leaves, long sig2, double us);
// Read and reset all counters into out[C_N].
void take(double *out);
// Leader-side log line.
void report(int iter, const double *glob);

// Debug dump
bool dumpEnabled();
const std::string &dumpDir();
int dumpPerThread();
}

#endif
