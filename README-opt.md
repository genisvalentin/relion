# RELION optimization v14

v14 adds CPU Bayesian polishing optimizations on top of the released v13 CUDA refinement code. No CUDA scoring defaults, sampling, particle box sizes, reference padding or precision defaults changed.

## Bayesian polishing (v14)

- TIFF and uncompressed movie recombination now distribute single-frame particle extraction over `--j` workers. Eligible single-frame 8-bit LZW TIFF decoding also uses multiple workers with bounded strip scratch. Set `RELION_POLISH_SERIAL_TIFF=1` to use the serial codec path if it is faster on shared storage.
- A recombination-only `--only_do_unfinished` resume skips building reference projectors if all selected motion tracks and FCCs are finished and no parameter training is needed. Fresh fitting still builds them. It applies the mask in place, releases real-space inputs after last use, and uses threaded FFTW when the matching `fftw3_threads` (or `fftw3f_threads`) library is available. `--reference_threads` defaults to `--j` per rank; use `--reference_threads 1` for serial reference FFTs, or configure `-DPOLISH_FFTW_THREADS=OFF` to omit the optional library.
- `shiny.star` is written before the final PDF. `--skip_log_pdf` skips only PDF assembly; per-micrograph plots and particle outputs remain. Leave it unset if you want a report from Ghostscript.
- No movie tiling or independent tile fitting was implemented. Each MPI rank still works on whole micrographs, and reference projectors are not shared across ranks. The RAM cut does not bound the later fitting/recombination peaks for large movies or particle boxes.

Local qualification used one real 40-frame movie with proxy particle metadata. Tested particle stacks, STARs and frame weights matched exactly, as did fitted tracks/FCCs in the cold reference tests. In separate experiments, single-rank/j8 frame recombination improved 20.65→12.80 s on the Fourier-cropped movie vs stock, and parallel TIFF decoding alone improved 20.39→15.60 s on the original TIFF vs the preceding patched build. Fresh 256³ masked reference transforms took 6.14→3.13 s with 1→8 FFT threads; releasing cold reference inputs saved 255.85 MiB peak at this geometry. These are not cluster timings, 1600³ measurements, or a production FSC qualification.

### Build and install polishing alone (no GPU needed)

Use a C++17 compiler with OpenMP support and the cluster's MPI, FFTW, TIFF and PNG development libraries. Use the same CPU precision as v13 when continuing an existing job. Use a fresh build and versioned install prefix; do not replace the binary for a running job.

```sh
cmake -S . -B build-polish -DCMAKE_BUILD_TYPE=Release \
  -DCUDA=OFF -DGUI=OFF -DFETCH_WEIGHTS=OFF \
  -DCMAKE_INSTALL_PREFIX="$HOME/opt/relion-opt-v14-polish"
cmake --build build-polish --parallel 8
cmake --install build-polish
"$HOME/opt/relion-opt-v14-polish/bin/relion_motion_refine" --version
```

For a quicker compile of only the polishing executables, use `cmake --build build-polish --parallel 8 --target motion_refine motion_refine_mpi`, then run them directly from `build-polish/bin/`. Do not run `cmake --install` after that targeted build; RELION's install manifest expects all enabled executables. If the compiler does not recognize the default `x86-64-v3` spelling, use your working v13 host-architecture setting or configure `-DRELION_NATIVE_ARCH=OFF` for portability.

If you also need CUDA refinement, build the full suite with the separate CUDA recipe below. Confirm that CMake logs `Threaded FFTW for polishing:` if you want parallel cold reference FFTs. The archive build reports `5.1.1-relion-opt-v14` without a Git SHA; retain the archive checksum with your build.

### MPI layout and continuation on 64 GB / 2 × 20-core nodes

Start with the same proven **one rank per node** and thread count; request at least `--j` physical cores per rank and check actual binding. If allocating 40 physical cores for one rank, `--j 40` is the upper bound, not a measured optimum; compare 20 and 40 only on a scratch job while watching peak RSS and throughput. Reference FFT threads can be capped separately. If a one-node pilot uses only one process total, use `relion_motion_refine`: `relion_motion_refine_mpi` requires at least two ranks in the entire job.

Do **not** move from 34.2 GB/rank to two ranks on a 64 GB node on the strength of this release alone. First measure peak memory at the intended `--j 20` on representative high-particle-count movies, including cold startup if your job still needs fitting. Aim for 29–30 GB/rank in the same units, with the actual scheduler allocation and combined node peak safely below the enforced limit. After that, test **two ranks per node, one per socket, `--j 20` each**. For one node with Open MPI 4 this is `mpirun -n 2 --map-by ppr:1:socket:PE=20 --bind-to core --report-bindings <binary> <your original options, with --j 20>`; Open MPI 5 calls the same binding object `package`. With Slurm, request two tasks per node and 20 CPUs per task, use the site's MPI plugin and verify each bound CPU set is on one socket. Per-task `MaxRSS` alone does not report combined node memory. Rank layouts are not performance guarantees or substitutes for measuring the stage you are running.

When your previous job and all its ranks have exited, you can choose to continue with the same command, input paths, output folder and scientific flags plus `--only_do_unfinished` (GUI Continue already supplies this). Do not run two processes into the same output folder. On a completed-tracks/FCC resume, look for `Skipping reference transforms (no motion fitting needed).` Keep your old installation available for rollback.

## Inherited CUDA refinement changes (v11–v13)

This is a source release of the optimized RELION 5.1.1 fork, not an upstream RELION release. v12 adds exact host reuse of inverse-noise grids in ordinary single-body 2D CUDA likelihood refinements. Each MPI follower builds its own read-only grids once per iteration; the likelihood and weighted-sum DC rules, sampling, and reconstruction are unchanged. Unsupported modes use the previous path. Set `RELION_I85_NOISE_GRID=0` to opt out. The normal `I85_NOISE_GRID` log lines report how many grids the rank prepared and whether it used the cache; they are not timings.

Pascal scoring is unchanged from v11: the non-GEMM scorer is the default, with experimental FP32 GEMM as a CMake opt-in. Keep the existing GEMM choice when switching builds. Native P100 speed on a production refinement has not been measured.

v13 adds a host-side bitmap builder for fine-scoring jobs in supported short-translation, single-body 2D CUDA searches. It preserves every emitted index and the order and boundaries of scoring jobs. `RELION_I82_FINE_JOBS=0` is the opt-out; unset is the default, and `I82_FINE_JOBS_USED` reports engagement at the end of a rank's iteration. `FourierBoxSize:` reports the actual coarse and fine scoring-window sides for each optics group. It does not change the crop or policy. Local quality checks passed; the measured local wall difference was small and does not establish P100 speed.

## Build and install with CUDA refinement

Use [RELION's standard prerequisites](https://relion.readthedocs.io/en/release-5.1/Installation.html): a compatible NVIDIA driver, CUDA toolkit and host compiler, CMake 3.21 or later, MPI, FFTW, TIFF and PNG development libraries, and FLTK/X11 for the optional GUI. Use a fresh build directory when changing CUDA toolkits. For an offline build, install the dependencies beforehand and pass `-DFETCH_WEIGHTS=OFF` to skip the usual model-weight downloads; that option does not change refinement. Use `-DGUI=OFF` for a headless install if FLTK/X11 are unavailable.

For a Pascal P100 (`sm_60`), with the CUDA 12 toolkit in `/usr/local/cuda-12.9`:

```sh
cmake -S . -B build-p100 \
  -DCUDAToolkit_ROOT=/usr/local/cuda-12.9 -DCUDA_ARCH=60 \
  -DRELION_NATIVE_ARCH_VALUE=haswell \
  -DCMAKE_INSTALL_PREFIX="$HOME/opt/relion-opt-v14" -DFETCH_WEIGHTS=OFF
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
