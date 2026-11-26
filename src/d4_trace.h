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
void analyse(const std::vector<double> &or_mass, int nr_dir, int nr_psi, HealpixSampling &sampling,
		const std::vector<int> &dir_map, const std::vector<int> &psi_map, Record &rec);

// Append a finished record to the calling thread's buffer.
void push(const Record &rec);

// Write and clear all buffers (controller thread, no expectation running). Writes nothing if no records.
void flush(MlOptimiser *mlo, int rank);
}

#endif
