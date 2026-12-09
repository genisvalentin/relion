# RELION CUDA optimization v13

This is a source release of the optimized RELION 5.1.1 fork, not an upstream RELION release. v12 adds exact host reuse of inverse-noise grids in ordinary single-body 2D CUDA likelihood refinements. Each MPI follower builds its own read-only grids once per iteration; the likelihood and weighted-sum DC rules, sampling, and reconstruction are unchanged. Unsupported modes use the previous path. Set `RELION_I85_NOISE_GRID=0` to opt out. The normal `I85_NOISE_GRID` log lines report how many grids the rank prepared and whether it used the cache; they are not timings.

Pascal scoring is unchanged from v11: the non-GEMM scorer is the default, with experimental FP32 GEMM as a CMake opt-in. Keep the existing GEMM choice when switching builds. Native P100 speed on a production refinement has not been measured.

v13 adds a host-side bitmap builder for fine-scoring jobs in supported short-translation, single-body 2D CUDA searches. It preserves every emitted index and the order and boundaries of scoring jobs. `RELION_I82_FINE_JOBS=0` is the opt-out; unset is the default, and `I82_FINE_JOBS_USED` reports engagement at the end of a rank's iteration. `FourierBoxSize:` reports the actual coarse and fine scoring-window sides for each optics group. It does not change the crop or policy. Local quality checks passed; the measured local wall difference was small and does not establish P100 speed.

## Build and install

Use [RELION's standard prerequisites](https://relion.readthedocs.io/en/release-5.1/Installation.html): a compatible NVIDIA driver, CUDA toolkit and host compiler, CMake 3.21 or later, MPI, FFTW, TIFF and PNG development libraries, and FLTK/X11 for the optional GUI. Use a fresh build directory when changing CUDA toolkits. For an offline build, install the dependencies beforehand and pass `-DFETCH_WEIGHTS=OFF` to skip the usual model-weight downloads; that option does not change refinement. Use `-DGUI=OFF` for a headless install if FLTK/X11 are unavailable.

For a Pascal P100 (`sm_60`), with the CUDA 12 toolkit in `/usr/local/cuda-12.9`:

```sh
cmake -S . -B build-p100 \
  -DCUDAToolkit_ROOT=/usr/local/cuda-12.9 -DCUDA_ARCH=60 \
  -DRELION_NATIVE_ARCH_VALUE=haswell \
  -DCMAKE_INSTALL_PREFIX="$HOME/opt/relion-opt-v13" -DFETCH_WEIGHTS=OFF
cmake --build build-p100 --parallel 8
cmake --install build-p100
```

For an RTX 40-series GPU (Ada, `sm_89`), choose `-DCUDA_ARCH=89` and a toolkit supporting it. To distribute one build for both devices, use CUDA 12, a fresh build directory and `'-DCUDA_ARCH=60;89'`. Pass the actual architecture(s) of the deployment GPU(s), not those of the build machine. The default CMake build type is `Release`. On x86-64, the optimized host build defaults to `x86-64-v3` (e.g. Haswell or Zen and newer); the example explicitly selects Haswell for compilers that do not recognize the newer `x86-64-v3` spelling. Use a host compiler supported by both your CUDA toolkit and RELION. Add `-DRELION_NATIVE_ARCH=OFF` if deploying on an older host CPU.

| CUDA target | Automatic scoring and backprojection profile |
| --- | --- |
| `60`, `61`, `62` (Pascal) | Per-particle non-GEMM coarse scoring by default and scalar tiled backprojection when eligible. By default, a Pascal-only build omits the A2 batched scorer and its cuBLAS/cuBLASLt links. Requires a toolkit that supports the target; use CUDA 12, not CUDA 13. |
| `70`, `75` (Volta/Turing) | FP32 batched coarse scoring on eligible workloads. No TF32; Volta-class backprojection paths are eligible. |
| `80`, `86`, `89`, `90`, or newer supported targets | Batched scoring with TF32 for eligible likelihood cross-terms and FP32 rescoring. Cross-correlation stays FP32. Volta-class backprojection paths are eligible. |

A mixed build uses the actual worker GPU to select the profile; a Pascal worker never uses TF32 or the Volta-class backprojection paths. A numeric list also caps the newer paths if PTX is JIT-compiled on a newer device. `-real` and `-virtual` have their CMake meanings. `native` (CMake 3.24+) selects the GPUs visible **at configure time**, so use a numeric list when distributing to other machines. With no architecture specified, RELION retains its generic image fallback; specify the deployment architecture for native code. `-DA2_BATCH=OFF` disables the batched scorer for all GPUs, overriding the Pascal opt-in.

### Why Pascal uses the non-GEMM scorer

Pascal can run ordinary FP32 SGEMM efficiently on CUDA cores, especially for large dense matrices. It has no Tensor Cores or TF32. A standalone SGEMM throughput figure does not predict RELION's coarse E-step: the batched scorer also stages projections and particles, writes dense intermediates, and for likelihood may rescore candidates after forming the distance from separate terms. There is no native Pascal A/B showing those costs are repaid, so Pascal defaults to the per-particle scorer.

To compare on a Pascal GPU, configure a separate build with the same options plus `-DPASCAL_FP32_GEMM=ON`. This enables FP32 GEMM for eligible coarse batches (with likelihood rescoring unchanged). It does not enable TF32, cuBLASLt tuning, BB7 warp aggregation, or BP8 on Pascal and does not change the defaults on newer GPUs. No runtime environment variable is needed to activate the opt-in build.
