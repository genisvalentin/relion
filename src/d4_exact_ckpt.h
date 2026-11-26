#ifndef RELION_D4_EXACT_CKPT_H
#define RELION_D4_EXACT_CKPT_H
// Testbed restart parity (D4), opt-in diagnostic: full-precision checkpoint sidecars.
//
// RELION's checkpoint is lossy: maps are written as float32 MRC, STAR doubles keep 5-6 decimals (%12.5f / %12.6f /
// %12.6e), so a --continue run starts from a slightly rounded state. RELION_CHECKPOINT_EXACT=<k>|all makes
// MlOptimiser::write() also write binary double sidecars next to the model / data STAR files of iteration k (or all
// iterations): <root>_half<N>_model_exact.bin / <root>_model_exact.bin (the MlModel state the next E/M update reads:
// Iref, sigma2_noise, tau2/sigma2/fsc/data_vs_prior/fourier_coverage spectra, pdf_direction, pdf_class, offsets
// priors, scale/bfactor corrections, scalar statistics) and <root>_data_exact.bin (every double-valued column of the
// particle table). MlOptimiser::read() loads them when they exist next to the checkpoint's STAR files and
// RELION_CONTINUE_PARITY is not 0; every block is size-checked (mismatch = REPORT_ERROR). Without the env variable
// nothing is written and nothing changes.
#include <string>
class MlModel;
class MetaDataTable;

namespace d4exact
{
// true if RELION_CHECKPOINT_EXACT requests sidecars for iteration iter
bool writeRequested(int iter);
void writeModel(const std::string &fn, const MlModel &m);
// returns true if fn existed and was loaded
bool readModel(const std::string &fn, MlModel &m);
void writeData(const std::string &fn, const MetaDataTable &md);
bool readData(const std::string &fn, MetaDataTable &md);
// sidecar name for a STAR file: replace the trailing ".star" by "_exact.bin"
std::string sidecarName(const std::string &fn_star);
}

#endif
