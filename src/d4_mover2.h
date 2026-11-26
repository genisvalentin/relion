#ifndef RELION_D4_MOVER2_H
#define RELION_D4_MOVER2_H
// D4 mover M2 (opt-in research arm, RELION_D4_MOVER2=1; unset/0 = native, no extra metadata columns, no extra work).
//
// User design: when auto-refine steps down into local searches at HEALPix order L (= autosampling_hporder_local_searches),
// particles that are still moving keep a GLOBAL search at the previous order L-1 for at most two updates while the rest
// progress to native local searches at order L. Each such "mixed" update is ONE expectation made of two passes over the
// particles and ONE maximisation:
//   pass A (movers)     : native global NOPRIOR search with the sampling state of the last order-(L-1) global update
//                         (HEALPix order L-1, its psi step, its translational step and range), the current update's
//                         random perturbation, and the orientational prior mymodel.pdf_direction frozen at the
//                         step-down (= the order-(L-1) prior after the M-step of update k-1, i.e. what a native order-(L-1)
//                         global update k would use). Pass 3 / its resolution gate are evaluated with the order-(L-1)
//                         fine step.
//   pass B (non-movers) : native order-L local search.
// Both passes accumulate into the same wsum_model / backprojectors / metadata. wsum_model.pdf_direction is sized for
// order L: the movers' order-(L-1) pdf_direction contributions are NOT added (counted as pdfdir_dropped in the log).
//
// k = the first update with healpix order L (the update whose updateAngularSampling performs the native step-down into
// local searches). Updates k and k+1 are mixed; from k+2 on everything is native.
// Mover in update u (u = k or k+1): rlnD4MoverPrevAngleChange (the symmetry-aware change of update u-1, the per-particle
// term of RELION's "changes in angles") > FACTOR x sampling.getAngularSampling(adaptive_oversampling) of update u's
// native grid (order L after the step-down); FACTOR = RELION_D4_MOVER2_FACTOR (default 6). Unknown history (< 0) =
// never a mover.
//
// History columns: shared with RELION_D4_MOVER (rlnD4MoverPrevAngleChange, rlnD4MoverStreak, see src/d4_mover.h).
// Under M2, rlnD4MoverStreak = 1 if the particle was a pass-A mover in the update that wrote the file, 0 otherwise.
//
// Restart: k is written to the optimiser STAR file (rlnD4Mover2StartIter, only when the switch is set). The frozen state
// is NOT kept only in memory: at iterations k and k+1 each half's model writer also writes an explicit D4M2 file
// <root>_it<NNN>_half<h>_d4m2.txt (frozen HEALPix order, psi step, offset step/range and the frozen pdf_direction of
// that half, all at %.17g). --continue from run_it<k> (or run_it<k+1>) reads the file of its own half; the pass-A
// sampling is rebuilt deterministically from these parameters (setOrientations/setTranslations on a copy of the
// restored native sampling; the per-update random perturbation is the native one). --continue from run_it<k-1> redoes
// the native step-down and captures the frozen prior from the restored model (STAR precision unless
// RELION_CHECKPOINT_EXACT sidecars exist). The frozen prior is used unchanged in BOTH mixed updates (movers' pass-A
// pdf_direction sums are dropped). Each mixed update logs " D4M2 frozen iter= half= pdf_sum= pdf_fnv= grid_fnv= ..."
// per half (checksums of the frozen prior and the pass-A grid).
//
// Scope: auto-refine, 3D reference, single class, single body, not helical/tomo, no skip-align/rotate, not gradient/SOM,
// not the final joined iteration; GPU (CUDA) E-step only (REPORT_ERROR otherwise). Mutually exclusive with
// RELION_D4_MOVER.
//
// Test-only switches (L2 regimes, non-auto runs):
//   RELION_D4_MOVER2_ALLOW_NONAUTO=1 + RELION_D4_MOVER2_TEST_ORDER=o : in the first expectation of a non-auto local-search
//   run (orientational prior mode != NOPRIOR), force a mixed update whose pass A uses HEALPix order o with the run's
//   own translations and a uniform frozen pdf_direction (= what a fresh NOPRIOR run at order o uses).
#include <string>

namespace d4m2
{
bool requested();
double factor();
bool allowNonAuto();
int testOrder();   // -1 = unset

enum { C_PARTICLES = 0, C_MOVERS, C_UNKNOWN, C_US_A, C_US_B, C_DROPPED, C_DROPPED_W, C_N };
void add(int idx, double v);
void take(double *out);
// Leader-side log line (only for mixed updates).
void report(int iter, int mixed, const double *glob, double thr, int frozen_order);
void reportGateA(int iter, int on, double req, double fine);
}

#endif
