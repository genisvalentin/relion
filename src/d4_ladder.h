#ifndef RELION_D4_LADDER_H
#define RELION_D4_LADDER_H
// D4 pass ladder (opt-in research arm, RELION_D4_LADDER=1; unset/0 = native, byte-identical code path).
//
// Schedule B (user direction): instead of advancing the HEALPix order in global updates, keep the initial coarse
// HEALPix order h0 (2 in fixtures) with adaptive oversampling A (1) and advance through global stages S in {2, 3, 4}
// (= number of passes per global update; S=2 is native 2-pass):
//   * virtual HEALPix order: v = healpix_order + (S - 2)   (S2: 2, S3: 3, S4: 4; local: healpix_order)
//   * finest angular step  : sampling.getAngularSampling(A + S - 2)   (S2: 7.5, S3: 3.75, S4: 1.875 deg at h0=2, A=1)
// Whenever native updateAngularSampling decides a step-down:
//   * S2 -> S3, S3 -> S4 : keep healpix_order = h0, orientations, and mymodel.pdf_direction (do NOT call
//                          setOrientations or initialisePdfDirection); apply all other native step-down side effects
//                          (reset no-gain counters and smallest_changes_*, recompute translational step/range,
//                          evaluate has_fine_enough against finest step).
//   * S4 -> local        : perform the native step-down into order L = autosampling_hporder_local_searches
//                          (setOrientations(L), initialisePdfDirection, orientational_prior_mode = PRIOR_ROTTILT_PSI
//                          with sigma = 2 * new fine step), reset S = 2 (2 passes), and run natively from then on.
// Rules using the fine angular step evaluate with v / finest step while S > 2:
//   * 40% orientation-change ratio in updateOverallChangesInHiddenVariables;
//   * --auto_resol_angles: 360 / CEIL(PI * D * res) < finest_step and (v + 1 != autosampling_hporder_local_searches);
//   * has_fine_enough_angular_sampling: finest_step < 0.75 * acc_rot (logs an anomaly if triggered during the ladder).
//
// Passes:
//   * pass 3 (S in {3, 4} global updates): level-(A+1) nested HEALPix x psi children (8 per parent in 3D) of every
//     significant pass-2 orientation, scored at the parent's significant pass-2 translations;
//   * pass 4 (S = 4 global updates)      : level-(A+2) nested HEALPix x psi children (8 per leaf in 3D) of every
//     significant pass-3 leaf, each scored at that leaf's translation (oversampled at A), inheriting the coarse cell's
//     orientational prior density; leaves normalised once per particle and fed to storeWeightedSums / metadata / change
//     statistics as the finest pass.
//   * Local updates always use 2 passes; the final joined iteration (do_join_random_halves) never uses extra passes.
//   * Mutually exclusive with RELION_D4_PASS3 (REPORT_ERROR) and RELION_D4_MOVER / RELION_D4_MOVER2.
//   * Stage S is persisted in optimiser.star (rlnD4LadderStage) for --continue restarts.
#include <string>

namespace d4l
{
enum Event { EV_NONE = 0, EV_S2_S3 = 1, EV_S3_S4 = 2, EV_S4_LOCAL = 3, EV_DEEPER = 4, EV_GLOBAL_FINE = 5 };
const char *eventName(int ev);

bool requested();
// Global-only variant (RELION_D4_LADDER_GLOBAL=1, implies RELION_D4_LADDER): never enter local searches. Every native
// step-down adds one pass on the fixed coarse grid (S -> S+1, finest step halves) up to maxStage(); the native
// fine-enough test (finest step < 0.75 acc_rot) and the convergence rules are applied to the finest pass, and the final
// joined iteration keeps the current stage. RELION_D4_LADDER_MAX_STAGE (default 8; finest level A+S-2).
bool globalOnly();
int maxStage();
// Child enumeration of extra passes: only the 8 children of significant parents (instead of every oversampled
// orientation of the coarse cell) for child levels > A+2; RELION_D4_LADDER_FAST_ENUM=1 forces it for all levels (parity test).
bool fastEnumForced();
// Test hooks for L2 verification (c):
//   RELION_D4_LADDER_TEST_STAGE=2|3|4 : force stage S in a non-auto global run (implies allowNonAuto).
//   RELION_D4_LADDER_ALLOW_NONAUTO=1  : allow RELION_D4_LADDER in non-auto global runs.
//   RELION_D4_LADDER_REF_OVERSAMPLING=R : 2-pass reference mode (with RELION_D4_LADDER unset) scoring native pass 2
//                                         unpruned at orientation oversampling level R while translations stay at A.
int testStage();
bool allowNonAuto();
int refOversampling();

// Debug dump (RELION_D4_LADDER_DUMP=<dir>, RELION_D4_LADDER_DUMP_N=<n per thread, default 4; <0 = all>)
bool dumpEnabled();
const std::string &dumpDir();
int dumpPerThread();

// Per-expectation counters (process-wide, thread-safe, summed across MPI followers to leader).
enum
{
	C_PARTICLES = 0,
	C_SIG2,
	C_P3_PARENTS,
	C_P3_CHILDREN,
	C_P3_LEAVES,
	C_P3_US,
	C_SIG3,
	C_P4_PARENTS,
	C_P4_CHILDREN,
	C_P4_LEAVES,
	C_P4_US,
	C_PD_LEAVES,
	C_PD_US,
	C_N
};
void addParticle();
void addPass3(long sig2, long parents, long children, long leaves, double us);
void addPass4(long sig3, long parents, long children, long leaves, double us);
void take(double *out);
void addPassDeep(long sig, long parents, long children, long leaves, double us);  // passes >= 5, aggregated
void report(int iter, int stage, int v, double finest_deg, int event, const double *glob);
}

#endif
