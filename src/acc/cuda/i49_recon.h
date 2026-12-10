#ifndef I49_RECON_H_
#define I49_RECON_H_
// I49: GPU (double precision) version of BackProjector::reconstruct for the default direct path
// (skip_gridding): regularise -> radial weight floor -> divide -> window -> CenterFFTbySign -> Z2D
// -> real-space window + normalise -> soft mask outside the box sphere -> gridding correction.
// Host-side API only (no CUDA types) so backprojector.cpp can call it.
//
// RELION_I49_RECON: unset/1 = GPU path (default), 0 = CPU path, 2 = GPU path + CPU reference
// per call (reports timings and the max abs difference on stderr; the GPU result is used).
#include "src/multidim_array.h"
#include "src/complex.h"
#include <vector>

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

// I49-S3: point-group symmetrisation of the back-projected data/weight arrays on the device, bitwise identical to
// BackProjector::applyPointGroupSymmetry (same operation order, no FMA contraction). Rs holds 9 doubles per
// operator (row-major R). Returns false if it cannot serve the call (caller runs the CPU loop).
// RELION_I49_SYMM=0 keeps the CPU loop.
bool symmEnabled();
int symmMode();   // 0 off, 1 on (default), 2 = GPU on copies + host loop, bitwise comparison printed (I49_SYMM_CHECK)
bool symmetriseGpu(MultidimArray<Complex> &data, MultidimArray<RFLOAT> &weight, const std::vector<double> &Rs, int rmax2);

// I93-V1b: download of the projector's padded Fourier map after cuda_kernel_calcPowerSpectrum (computeFourierTransformMap,
// 3D, device path). The kernel writes only r2 = x^2 + y^2 + z^2 <= max_r2 (logical y, z from -(by/2), x from 0) into a
// zero-initialised device array, so each row moves only its prefix inside that sphere and the host row tails are set to
// zero. d_data: device double2 array of bz*by*bx elements; host: the destination (any prior content). RELION_I93_VOLPACK
// (shared with V1): 0 = return false (caller does the full copy), 1 = packed, 2 = packed into a copy + full copy,
// compared bitwise (counted in the I93_VOLPACK summary). Returns false when the call is not served.
bool fauxDownload(Complex *host, const void *d_data, int bz, int by, int bx, long max_r2);

// Check-mode report: compares the GPU and CPU volumes and prints one I49_CHECK line.
void reportCheck(const MultidimArray<RFLOAT> &gpu, const MultidimArray<RFLOAT> &cpu,
                 const ReconParams &p, double gpu_ms, double cpu_ms);

} // namespace i49

#endif
