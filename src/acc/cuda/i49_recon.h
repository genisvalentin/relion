#ifndef I49_RECON_H_
#define I49_RECON_H_
// I49: GPU (double precision) version of BackProjector::reconstruct for the default direct path
// (skip_gridding): regularise -> radial weight floor -> divide -> window -> CenterFFTbySign -> Z2D
// -> real-space window + normalise -> soft mask outside the box sphere -> gridding correction.
// Host-side API only (no CUDA types) so backprojector.cpp can call it.
//
// RELION_I49_RECON: unset/0 = CPU path (default), 1 = GPU path, 2 = GPU path + CPU reference
// per call (reports timings and the max abs difference on stderr; the GPU result is used).
#include "src/multidim_array.h"
#include "src/complex.h"

namespace i49 {

struct ReconParams {
	int ori_size, r_max, ref_dim, data_dim, interpolator, r_min_nn, minres_map;
	double padding_factor, tau2_fudge;
	bool do_map;
};

// 0 = off, 1 = GPU, 2 = GPU + CPU check (cached from the environment).
int mode();
// Device of this MPI rank (set by the optimiser once its GPU list is known); < 0 = no GPU.
void setDevice(int dev);
int device();

// Returns false if this call cannot be served (unsupported configuration, no device, too little
// device memory, invalid tau2); the caller must then run the CPU path, which reports any error.
bool reconstructGpu(const MultidimArray<Complex> &data, const MultidimArray<RFLOAT> &weight,
                    const MultidimArray<RFLOAT> &tau2, const ReconParams &p,
                    MultidimArray<RFLOAT> &vol_out, double *gpu_ms);

// Check-mode report: compares the GPU and CPU volumes and prints one I49_CHECK line.
void reportCheck(const MultidimArray<RFLOAT> &gpu, const MultidimArray<RFLOAT> &cpu,
                 const ReconParams &p, double gpu_ms, double cpu_ms);

} // namespace i49

#endif
