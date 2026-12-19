# relion-glasgow v1.3

Release for SCMI and local users on the Glasgow P100 cluster. Source: `tobiassonlab/relion`, tag `relion-glasgow-v1.3`.

v1.3 (build script only): RELION compiles through `mpicxx`, and the cluster Open MPI 4.0.0 module wraps GCC 7.4, so v1.2 still failed with `fatal error: charconv` although GCC 8.3 was loaded. The script now sets `OMPI_CC`/`OMPI_CXX` to the loaded GCC and checks that `mpicxx` uses GCC >= 8.

v1.2: CMake no longer lets the GPU/GUI targets compile before an own-built FFTW is installed (`fftw3.h: No such file`, PR #156); the build script finds the FFTW modules through `LD_LIBRARY_PATH`/`LIBRARY_PATH`/`CPATH` (CMake does not search those) and passes their prefixes to CMake, so the cluster FFTW is used instead of a downloaded one.

v1.1 (build script only): module loads no longer run under `set -eu` (site module scripts failed with e.g. `cw_FLAGS: unbound variable`); the script now checks that `module`, `gcc`, `g++`, `nvcc` and `mpicc` are available. Source code identical to v1 apart from the version string.

## Contents
- RELION-5 Neon `v5.0.0` (LabBMH/relion-5-neon `main` `c3ce3b3d`), based on RELION 5.1.1 (`3dem/relion` `ver5.1`).
- Local fix: builds with CUDA 11.x (`fix/cuda11-omp-pragma`, PR #155). No behaviour change.
- Version string `5.1.1-relion-glasgow-v1.3` (`relion_refine --version`).

## Build (cluster login node)
```bash
tar xzf relion-glasgow-v1.3.tar.gz
cd relion-glasgow-v1.3
bash scripts/relion-glasgow-p100-build.sh      # installs to $HOME/opt/relion-glasgow-v1.3
```
The script loads the cluster modules (GCC 8.3, CUDA 11.1.1, Open MPI 4.0.0, FFTW 3.3.4, FLTK 1.3.5), checks that the compiler is GCC ≥ 8, configures a fresh build directory for `sm_60` and Haswell hosts (`-march=haswell -ffp-contract=off`), builds, installs and checks the result. Overrides: `CMAKE`, `PREFIX`, `BUILD_DIR`, `JOBS`, `SKIP_MODULES=1`, `EXTRA_CMAKE`.

## Run
Load the same modules in job scripts (and in the environment that starts the RELION GUI): the binaries need GCC 8.3's C++ runtime and CUDA 11.1.

If an MPI refinement stops progressing right after `Calculating gold-standard FSC ...`, set
`export OMPI_MCA_btl_vader_single_copy_mechanism=none` in the job script. In the replica toolchain (Open MPI 4.0.1 in a container) both this release and relion-opt v20 hang there with Open MPI's default shared-memory single-copy mode; with `none` the run completes. It is not expected on the cluster (relion-opt v20 ran there with Open MPI 4.0.0), but it is a harmless workaround.

## Verification and limits
- Built from this archive with `scripts/relion-glasgow-p100-build.sh` in a replica toolchain (GCC 8.5, CUDA 11.1.105, Open MPI 4.0.1, FFTW 3.3.8 with threads, FLTK 1.3): all 138 programs build and install; `sm_60` SASS plus `compute_60` PTX; `relion_refine --version` = `5.1.1-relion-glasgow-v1.3`.
- GPU smoke: beta-galactosidase 3D auto-refine (4,501 particles, D2, 3 MPI ranks × 8 threads) via PTX on an RTX 2000 Ada converged; final unmasked resolution 3.74664 Å, identical to native Neon and relion-opt runs of the same fixture. No timing claim (PTX JIT, shared CPU).
- **Not yet qualified on the P100 cluster.** Speed and quality there are measured as a separate step.
- Python tools (Blush, ModelAngelo, DynaMight, class ranker) need `PYTHON_EXE_PATH`/`TORCH_HOME_PATH` at configure time, as in stock RELION.
