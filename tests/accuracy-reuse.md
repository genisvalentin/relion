# T1 nominal projection reuse

`RELION_T1_ACCURACY_REUSE` defaults on within the qualified MPI accuracy-estimation rank (rank 1) path. Set `RELION_T1_ACCURACY_REUSE=0` to restore the original recomputation path. The single-process
optimiser, tomography, multi-image particles, non-2D data and non-3D references
continue to recompute. Each eligible particle/class/body lazily keeps a raw
nominal projection and, if needed, one CTF-weighted nominal projection. Neither
buffer survives the particle's work. `Projector::project` reads the input matrix
and projector data and writes only the provided projection; the Fourier shift
reads its input and writes a separate output (including the zero-shift copy).
The shifted projection uses the raw nominal grid **before** CTF multiplication.
The SNR and orientability histogram use the weighted grids when CTF is enabled.

## Validation

The repository host checks cover the guarded implementation with source review; no diagnostic runtime audit is retained. For end-to-end qualification, build `refine_mpi` in a dedicated Benchmarking build (`CUDA_ARCH=89`, `CMAKE_CUDA_COMPILER=/opt/cuda/current/bin/nvcc`, `CUDAToolkit_ROOT=/opt/cuda/current`, `GUI=OFF`), require sm_89 cubins, and pin the executable by SHA-256. Hold `/tmp/relion-opt-build-or-bench.lock` for builds and timed jobs; use `gpu_lock.sh` for GPU runs.

Run the same qualified MPI fixture once with `RELION_T1_ACCURACY_REUSE=0` and once with the variable unset (default-on), using fresh output directories and otherwise identical flags. Require successful completion and final outputs, then compare both corrected masked FSC crossings with identical postprocessing. This branch task does not authorize GPU runs; combined qualification remains outstanding.
