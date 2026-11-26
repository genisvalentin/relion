#ifndef RELION_D4_TRACE_H
#define RELION_D4_TRACE_H
// D4 posterior-mode trace (untimed diagnostic, opt-in via RELION_D4_TRACE=<dir>; unset or empty = off).
//
// For every particle of a GLOBAL search (orientational_prior_mode == NOPRIOR), the accelerated E-step records the
// normalised coarse (pass-1) posterior before any significance truncation, reduced to per-direction and
// per-(direction,psi) mass, plus per-pass host wall times and the final best orientation after pass 2. Records are
// kept in per-thread buffers owned by a process-wide registry and written by the controller thread after each
// expectation (workers joined) to <dir>/d4_it<iter:03d>_rank<rank:02d>.csv. It only reads RELION state (one extra
// device-to-host copy of the coarse weight array into a private host buffer plus a stream sync); results are
// unchanged. Column documentation: d4_trace.cpp (kColumns).
#include <vector>
#include <string>

class MlOptimiser;
class HealpixSampling;

namespace d4trace
{
struct Record
{
	int iter = 0, thread = 0, half = 0, cc = 0, nr_classes = 0, nr_dir = 0, nr_psi = 0, nr_trans = 0, path = 0;
	long part_id = -1;
	double nsig_coarse = -1;
	// direction level (mass summed over class, psi, translation)
	long top_dir = -1; double top_dir_mass = 0, top_dir_rot = 0, top_dir_tilt = 0;
	long comp_dir = -1; double comp_dir_mass = 0, comp_dir_angle = -1, comp_dir_rot = 0, comp_dir_tilt = 0;
	double far_dir_mass = 0, eff_dirs = 0; long n_dirs_gt1e3 = 0;
	// orientation level (direction, psi; mass summed over class, translation)
	double top_or_mass = 0, top_or_rot = 0, top_or_tilt = 0, top_or_psi = 0;
	double comp_or_mass = 0, comp_or_angle = -1, comp_or_rot = 0, comp_or_tilt = 0, comp_or_psi = 0;
	double far_or_mass = 0, eff_ors = 0;
	// host wall times (microseconds); -1 = not measured
	double t_ft_us = -1, t_pass1_us = -1, t_trace_us = -1, t_pass2_us = -1, t_store_us = -1;
	// final result as RELION stores it in exp_metadata after storeWeightedSums
	double final_rot = 0, final_tilt = 0, final_psi = 0, final_pmax = 0, final_nsig = 0;
};

// True if RELION_D4_TRACE is set and non-empty (cached on first call).
bool enabled();
const std::string &dir();

// Reduce a coarse weight array (already summed over classes and translations) of size nr_dir*nr_psi, indexed
// [idir*nr_psi + ipsi], into the Record fields. dir_map/psi_map map local indices to sampling indices
// (empty = identity). Symmetry-aware angular distances use sampling.R_repository/L_repository.
// full = false: direction-level fields only (top_dir*, comp_dir*, far_dir_mass, eff_dirs, n_dirs_gt1e3); the
// orientation-level fields are skipped (used by the D4-R1 rule when the CSV trace is off).
void analyse(const std::vector<double> &or_mass, int nr_dir, int nr_psi, HealpixSampling &sampling,
		const std::vector<int> &dir_map, const std::vector<int> &psi_map, Record &rec, bool full = true);

// Direction table for the device-side D4-R1 reduction (same geometry as analyse): for local direction d (sampling
// index dir_map[d], identity if empty), v[3d..3d+2] = row 2 of Euler(rot, tilt, 0) and, for every symmetry operator j,
// u[(j*nr_dir + d)*3 ..] = row 2 of L_j Euler(rot, tilt, 0) R_j. Returns nsym.
int buildDirTable(HealpixSampling &sampling, const std::vector<int> &dir_map, int nr_dir, std::vector<double> &v,
		std::vector<double> &u);

// Append a finished record to the calling thread's buffer.
void push(const Record &rec);

// Write and clear all buffers (controller thread, no expectation running). Writes nothing if no records.
void flush(MlOptimiser *mlo, int rank);
}

// D4-R1 schedule rule (opt-in RELION_D4_R1=1; unset/other = native schedule, no extra work).
// Auto-refine global searches, from update u >= 3 (never the --firstiter_cc iteration): if the population mean of
// comp_dir_mass (d4trace::Record, coarse pass-1 posterior, before significance truncation) over all particles of both
// half-sets of update u is < tau (RELION_D4_R1_TAU, default 0.002), the native grid advance is forced in
// updateAngularSampling at the start of update u+1 (exactly as RELION_D0_FORCE_ADVANCE_ITER does). Otherwise the
// native rules decide. The decision is made once (MPI: leader, after reducing sum/count over all followers) and
// broadcast, so it is identical for both halves.
namespace d4r1
{
bool enabled();
double tau();
// Per-particle accumulation (worker threads; mutex-protected).
void add(double comp_dir_mass);
// Device path: the per-particle value is summed on the device (no per-particle copy/sync); only the count is host-side.
void addCount();
// Registered by the device path: returns (and zeroes) the device-side sums of all devices; called by take() on the
// controller thread after the expectation (workers joined).
void setDeviceDrain(double (*drain)());
// Read and reset this process's accumulators (controller thread, workers joined).
void take(double &sum, double &count);
// Decide for update `iter` (global sum/count over all particles, `order` = healpix order of that update,
// `eligible` = auto-refine, global search and not the CC iteration, `local_order` = auto_local_healpix_order).
// Returns 1 = advance only if the statistic is below tau AND order+1 < local_order (the forced step stays a global
// search); if the statistic is below tau but the next order would be local, returns 0 with decision
// native_local_guard (native rules decide). Prints the D4R1 log line (advance | native | native_local_guard) if `verb`.
int decide(int iter, int order, double sum, double count, bool eligible, int local_order, bool verb);
// Record a decision: the forced advance happens in updateAngularSampling of iteration `iter`.
void setAdvanceIter(int iter);
bool forceAdvanceAt(int iter);
// Validation mode RELION_D4_R1_CHECK=1: the device statistic is also computed on the host path and the largest
// absolute difference is reported in the D4R1 log line (untimed; off by default).
bool checkMode();
void addCheck(double abs_diff);
void reportCheck(int iter, int rank);  // prints D4R1_CHECK to stderr (check mode only)
// RELION_D4_R1_HOST=1 forces the original host path (full coarse-weight copy) instead of the device reduction.
bool forceHost();
}

#endif
