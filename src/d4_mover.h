#ifndef RELION_D4_MOVER_H
#define RELION_D4_MOVER_H
// D4 mover (opt-in research arm, RELION_D4_MOVER=1; unset/0 = native, no extra metadata columns, no extra work).
//
// Scope: auto-refine local-search updates (mymodel.orientational_prior_mode != NOPRIOR, do_auto_refine), single body,
// single class, not helical, not tomo, no skip-align/rotate, not the first-iteration CC update, not gradient/SOM.
// Accelerated (CUDA/ALTCPU/SYCL acc) E-step only; the plain CPU path REPORT_ERRORs when the switch is set.
//
// Per-particle history (decision: stored in the particle metadata, i.e. data.star, so --continue restores it):
//   rlnD4MoverPrevAngleChange  symmetry-aware angular change (HealpixSampling::calculateAngularDistance, the same
//                              per-particle quantity RELION sums into "changes in angles") between the pose before and
//                              after the particle's most recent E-step; computed on the process that runs
//                              monitorHiddenVariableChanges (MPI leader / serial process) in EVERY update while the
//                              switch is set (also global ones), so it is available at the start of the next E-step.
//                              Absent label (fresh start, or fork from a native checkpoint) = unknown = never a mover.
//   rlnD4MoverStreak           number of consecutive updates, ending with the most recent one, in which the particle
//                              was searched as a mover; reset to 0 by every update in which it was not a mover
//                              (including capped and ineligible updates).
// The two values travel to the E-step in two extra exp_metadata columns appended after the body columns
// (only when the switch is set: exp_metadata width and all MPI message sizes are unchanged otherwise).
//
// Mover rule (at the start of the particle's E-step of an eligible update):
//   crit  = prev_change >= 0 && prev_change > FACTOR * sampling.getAngularSampling(adaptive_oversampling)
//           (FACTOR = RELION_D4_MOVER_FACTOR, default 6 = 3 sigma_local, since sigma_local = 2 x fine step)
//   mover = crit && streak < CAP (RELION_D4_MOVER_CAP, default 2); capped = crit && streak >= CAP.
// A mover is searched GLOBALLY on the current grid: its orientation lists become ALL directions / ALL psi of the
// current sampling, with directions_prior[idir] = mymodel.pdf_direction[0](idir) and psi_prior[ipsi] = 1. That is,
// pdf(idir, ipsi) is exactly the value a NOPRIOR global search uses (pdf_direction[iclass][idir], psi-independent), so
// the weights (and the log-likelihood contribution, which depends on the absolute prior scale) are those of a NOPRIOR
// search on the same grid against the same reference. The alternative (selectOrientationsWithNonZeroPriorProbability
// with an all-covering sigma) gives a uniform prior instead of pdf_direction, which differs from NOPRIOR as soon as
// pdf_direction is non-uniform (RELION keeps updating it in local updates) and also normalises the prior to 1.
// Identity pointer lists keep the local-search bookkeeping (pdf_direction sums via pointer_dir_nonzeroprior) exact.
// Offsets keep native handling. All particles contribute to the reconstruction as native.
//
// Size guard (deviation from the plain rule): a mover whose global coarse pass would have more than
// RELION_D4_MOVER_MAX_COARSE = (directions x psi x coarse translations) samples (default 5e7) is searched locally
// (native) instead, reported as oversize= in the log, and its streak is reset. Why: on beta-gal (D2, 4501 particles)
// a mover at HEALPix order 7 (49152 x 768 orientations x 9 translations = 3.4e8 samples) aborted the run with
// "CudaCustomAllocator out of memory" (runs/D4/mover/bg/mv1, iteration 18), while order 6 (4.2e7) ran (about 6 s per
// mover). RELION_D4_MOVER_MAX_COARSE=0 restores the unguarded rule.
//
// RELION_D4_MOVER_ALLOW_NONAUTO=1 (test only): also engage in non-auto-refine local searches (L2 regimes, --sigma_ang).
#include <string>
#include "src/d4_mover2.h"

namespace d4m
{
bool requested();
double factor();
int cap();
bool allowNonAuto();
// RELION_D4_MOVER_MAX_COARSE (default 5e7; <= 0 = no limit), see the size guard above.
double maxCoarse();
// The history columns are also used by RELION_D4_MOVER2 (src/d4_mover2.h).
inline bool historyOn() { return requested() || d4m2::requested(); }
// Extra exp_metadata columns appended after the body columns (0 when off).
inline int extraCols() { return historyOn() ? 2 : 0; }

enum { C_ELIGIBLE = 0, C_MOVERS, C_CAPPED, C_UNKNOWN, C_US_MOVER, C_US_ALL, C_OVERSIZE, C_N };
void add(int idx, double v);
void take(double *out);
void report(int iter, const double *glob);
}

#endif
