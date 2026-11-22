---
tags: [relion, testing, benchmark, environment]
status: proposed
---
# 05 — Test Environment Plan (fast, layered, agent-operable)

Goal: let an implementation agent iterate on **one operation** (one kernel or one stage) in seconds to minutes, prove correctness against a measured noise floor, and report **real speedup numbers**. The full beta-galactosidase benchmark is reserved for milestones only.

## 0. Facts about the current environment (verified 2026-11-21)

| item | value |
|---|---|
| GPU | 1× NVIDIA RTX 2000 Ada Generation, sm_89, 8 GB, 35 W (laptop-class; thermally limited). Driver 595.99, CUDA 13.2 |
| Toolkit | `/opt/cuda/current` → `cuda-13.2`. `nvcc`, `nsys`, `ncu`, `compute-sanitizer`, cuBLASLt, cuFFT, NVRTC and NVTX3 headers present. A CUDA 12.6 runfile is in `/opt/relion-opt-tools/downloads` |
| Host | 22 cores, 30 GB RAM, OpenMPI 5.0.7, gcc-14, CMake 3.26.4 (RELION needs <3.27 — OK), Python 3 + NumPy 2.5 (no CuPy, no mrcfile; write MRC/STAR readers in NumPy) |
| Persistent tools dir | `/opt/relion-opt-tools` (host-shared, persistent): `relion-src` (git, commit `afdd816`, same as the audit), `relion-build-noalloc` (CachedAlloc=OFF, installed to `relion-5.1.1-noalloc`), `relion-build-fixed` (CachedAlloc=ON, was being built at the time of writing) |
| Dataset | `/workspace/projects/RELION-opt/benchmark-dataset/PrecalculatedResults` (RELION 3.1 tutorial). Canonical particles: `Extract/job018/particles.star` (4501 particles, box 256, 1.2445 Å/px). Reference refinement: `Refine3D/job019` (D2, final 3.93 Å; 21 iterations; converged poses in `run_data.star`, which includes `rlnRandomSubset`). Starting reference: `Class3D/job016/run_it025_class001_box256.mrc` |
| Also present | `Extract_benchmark/` (re-extracted at 0.9956 Å/px, box 256) and `ground_truth/ground_truth_particles.star` |

> [!warning] The current full benchmark command is not a valid baseline
> The run in `Refine3D_benchmark*` (log `/tmp/relion_refine_gpu_live.log`) omits `--ctf`, `--sym D2`, `--norm --scale`, `--oversampling 1 --healpix_order 2 --auto_local_healpix_order 4 --offset_range 5 --offset_step 2`, and `--low_resol_join_halves 40`.
> - `Refine3D_benchmark_completed_run1` oscillates between 51 and 21 Å, with angle changes of ~63°, and never leaves HEALPix order 3. It ends at 28–51 Å.
> - A refinement without CTF correction cannot converge, so it is not a meaningful performance baseline: its image sizes and sample counts are unrealistic.
> - L3 below uses the job019 flag set instead.

## 1. Test layers

| layer | what | turnaround | used for |
|---|---|---|---|
| **L0** numerical spike | NumPy, CPU, no RELION change. Uses real particles, CTFs, σ² and maps exported from fixtures | seconds–minutes | precision (FP16/BF16 error), compression rank r(ε), polar-resampling ranking, B&B pruning-rate estimates |
| **L1** kernel micro-benchmark | standalone `l1bench` replays **captured** per-particle inputs (real data) through old and new kernels | seconds | any kernel-level change. Reports ms/particle (median of ≥20), achieved FLOP/s and bandwidth, max abs/rel output deviation |
| **L2** single-iteration regime replay | `relion_refine` (1 GPU, no MPI) runs exactly **one** iteration from a fixed fixture on a 1000-particle subset | 1–5 min | stage timers (Benchmarking build), end-to-end E-step time, output poses/weights/maps vs baseline noise floor |
| **L3** milestone | full gold-standard auto-refine on 4501 particles with job019 flags | ~1–3 h (to be measured in ENV-5) | only at roadmap milestones (end of each phase) |

## 2. Work packages to build the environment

Each work package below is self-contained for an agent. All artefacts go under `/opt/relion-opt-tools/testbed/` (persistent). Results are recorded in `RELION-CUDA-Audit/_results/` (one markdown report per run plus a line in `results.jsonl`).

### ENV-0 — Baseline builds, GPU lock, hardware calibration (0.5 agent-day)
1. **Baseline Benchmarking build.** Create a git worktree of `relion-src` at `afdd816` named `baseline`. Configure `-DCMAKE_BUILD_TYPE=Benchmarking -DCUDA_ARCH=89` and the CachedAlloc setting that passes the smoke test: use `OFF` unless `relion-build-fixed` proves the allocator fix (see the `relion-cuda-workflows` skill). Install to `/opt/relion-opt-tools/install/baseline-bench`. Benchmarking defines `-DCUDA_BENCHMARK -DTIMING` (`cmake/BuildTypes.cmake:231`), so `relion_refine` prints per-stage timer tables.
2. **Baseline Profiling build** (`-DCUDA_PROFILING`, NVTX ranges, `-lineinfo`; `cmake/BuildTypes.cmake:171`) → `install/baseline-prof`, for `nsys`/`ncu`.
3. **GPU lock.** Every timed run must hold `flock /opt/relion-opt-tools/testbed/gpu.lock`. Before starting, refuse to run if `nvidia-smi --query-gpu=utilization.gpu,memory.used` shows another process. The GPU is shared with other agents.
4. **Calibration.** Write `calib/peaks.cu`, a tiny cuBLASLt program that measures achieved SGEMM FP32, TF32, HGEMM FP16 with FP32 accumulation, BF16 and FP8 TFLOP/s, plus device bandwidth (large `cudaMemcpy` D2D), each sustained for 30 s (the 35 W part throttles). Save to `calib/peaks.json`. **Every speedup report must also state % of these measured peaks**, so results can be extrapolated to H100/B200. Tensor:FP32 ratios differ greatly between this card and datacenter parts.
5. Log clocks and temperature during every timed run: `nvidia-smi --query-gpu=clocks.sm,temperature.gpu,power.draw --format=csv -lms 500`.

### ENV-1 — Fixtures: subsets and regime runs (1 agent-day)
- **Subsets** (from `Refine3D/job019/run_data.star` so converged poses are attached): `sub1000.star` (1000 particles, stratified across micrographs, 500 per `rlnRandomSubset`), `sub200.star` (smoke), and `full.star`.
- **Regime command files** `regimes/{G2,G3,L4,L5}.sh`. Each is one `relion_refine` invocation with `--K 1 --iter 1 --gpu 0 --j 2 --pool 10 --random_seed 1 --ctf --norm --scale --particle_diameter 200 --zero_mask --flatten_solvent --oversampling 1 --offset_range 5 --offset_step 2`, plus:

| regime | sampling | reference | intent |
|---|---|---|---|
| G2 | `--healpix_order 2 --sym C1` | job019 `run_class001.mrc`, `--ini_high 25` | early global search, tiny coarse box |
| G3 | `--healpix_order 3 --sym C1` | same, `--ini_high 12` | the heaviest global coarse pass (≈ cost-model order 3) |
| L4 | `--healpix_order 4 --sigma_ang 2.5 --sym C1` (local, priors from star) | same, `--ini_high 7` | mid local search |
| L5 | `--healpix_order 5 --sigma_ang 1.2 --sym C1` | same, `--ini_high 4.5` | late local search, large current box; fine pass and wavg/BP dominate |
| L5-D2 | as L5 with `--sym D2` | | quality check matching job019 |

  C1 is used for performance fixtures so orientation counts match generic (asymmetric) workloads.
- **Record per regime** (from stdout): CurrentResolution, image/coarse sizes, orientations and translations per pass. Store the baseline outputs `fixtures/<regime>/baseline/run_it001_*`.
- **Validation.** Confirm the "sum of weights is zero" error does not occur. Do not use `--firstiter_cc`: it switches to the CC kernels, a different code path. If needed, rescale the reference instead.
- **Caveat to record.** The G-regimes use a converged map low-passed, so posteriors are sharper than in true early iterations. Sample counts are therefore a lower bound. Also record G2/G3 with `Class3D/job016` as reference for comparison.

### ENV-2 — Measurement and comparison tools (1 agent-day; NumPy only)
- **Readers.** `tools/starfile_np.py` and `tools/mrc_np.py` (minimal readers; no new dependencies).
- **`tools/compare_runs.py A B [--truth job019/run_data.star] [--sym C1|D2]`**, which outputs JSON with:
  - per-particle angular distance (symmetry-aware) and shift difference, A vs B and each vs truth (median, 95th percentile, fraction > 1 angular step);
  - Δ`rlnMaxValueProbDistribution`, ratio of `rlnNrOfSignificantSamples`, and Δ`rlnLogLikeliContribution` (median and max);
  - map FSC between A and B outputs (resolution where FSC < 0.99 and < 0.5), and max voxel relative difference.
- **`tools/run_regime.sh <install_prefix> <regime> <tag> [--repeats N]`.** Takes the GPU lock, does a warm-up (first run discarded), runs N repeats (default 3), and logs clocks. It parses the Benchmarking timer table into `timers.json`, stage by stage (expectation total, getAllSquaredDifferencesCoarse/Fine, convertToWeights, storeWeightedSums, maximization, …), and writes `result.json` (median wall time, per-stage medians, IQR, GPU clocks, git SHA of the build).
- **`tools/report.py`** appends to `_results/results.jsonl` and renders a markdown report from `result.json` plus the `compare_runs` JSON.

### ENV-3 — Noise floor and acceptance thresholds (0.5 agent-day)
RELION GPU runs are **not bitwise deterministic** (floating-point atomics). Run each regime 3× on the baseline build and compute baseline-vs-baseline deviations with `compare_runs`. Write `thresholds.json` with, per regime: allowed median/95th-percentile angular deviation, Δpmax, Δloglik, and map-FSC floor. The default rule is **new-vs-baseline deviation ≤ 1.5 × (baseline-vs-baseline deviation) + tiny absolute floor**. Approximation work packages (FP16, compression, pruning) use explicit looser per-WP criteria stated in their spec. They must also report their deviation from the truth poses, which must not be worse than the baseline's.

### ENV-4 — L1 capture-and-replay harness (2–3 agent-days; the key enabler for kernel work)
1. **Capture branch** `testbed/capture`, an instrumented build. Gated by env vars `RELION_CAPTURE_DIR`, `RELION_CAPTURE_N=64` and `RELION_CAPTURE_STAGES=coarse,fine,weights,wavg,bp`. Inside `accDoExpectationOneParticle` (`src/acc/acc_ml_optimiser_impl.h`), dump in binary plus a JSON header, for the first N particles of thread 0:
   - inputs: `Fimg_` re/im, `corr_img`, `trans_xyz`, eulers and their job lists (`rot_idx`, `trans_idx`, `job_idx`, `job_num`), the significant-weight arrays, CTFs, scale, `image_size`, `translation_num`, `orientation_num`, and the template configuration;
   - **outputs** of each kernel (`diff2s`, weights, `wdiff2s`, and a backprojector delta on a zeroed copy);
   - once per run: the projector model arrays (mdlReal/Imag, dims, padding factor, maxR) and the backprojector geometry.
   
   Capture once per regime fixture: G2, G3, L4, L5.
2. **`l1bench`.** A standalone CMake project in `testbed/l1bench` that `#include`s the RELION kernel headers (`src/acc/cuda/cuda_kernels/*.cuh`) directly. It rebuilds texture objects from the dumped model and runs the **reference kernel** and any **candidate kernel** registered in `candidates/`.
   - Run modes: `l1bench --stage coarse --capture G3 --candidate gemm_fp16 --batch 32 --reps 50`.
   - Reports: median ms/particle (with batching, total/B), achieved TFLOP/s and % of `peaks.json`, and max abs/rel deviation of outputs vs the captured reference.
   - For coarse/fine diff2, it also reports whether the **significant-sample set** after `adaptive_fraction` thresholding (re-implemented on the host from the captured diff2s) is identical, and the discarded-mass difference.
3. **Self-check.** The reference kernel replay must reproduce the captured outputs within FP32 atomic-reordering noise (< 1e-5 relative).

### ENV-5 — L3 milestone benchmark (0.5 agent-day setup; runs only at milestones)
`mpirun -n 3 relion_refine_mpi --o L3/<tag>/run --auto_refine --split_random_halves --i Extract/job018/particles.star --ref Class3D/job016/run_it025_class001_box256.mrc --firstiter_cc --ini_high 50 --pool 30 --pad 2 --ctf --particle_diameter 200 --flatten_solvent --zero_mask --oversampling 1 --healpix_order 2 --auto_local_healpix_order 4 --offset_range 5 --offset_step 2 --sym D2 --low_resol_join_halves 40 --norm --scale --j 4 --gpu 0 --preread_images --random_seed 1`
- These are job019's flags minus `--ctf_corrected_ref` and `--dont_combine_weights_via_disc`, which the setup agent should check against RELION 5 option names.
- **Acceptance of the baseline itself:** final resolution ≈ 3.9–4.1 Å, matching job019's 3.93 Å.
- **Report:** wall time per iteration, total time, final resolution, angular accuracy vs job019 poses, and FSC between final maps.
- **Data caveat.** With 4.5k particles and box 256, the workload is small: launch, sync and M-step overheads are relatively large, and batching gains will be understated relative to 100k–1M-particle datasets. L2 stage timings plus the cost model are used to extrapolate. If disk and time allow, a larger EMPIAR dataset (e.g. EMPIAR-10204/10338) can be added later as L3b.

### ENV-6 — Agent protocol (applies to every implementation WP)
1. Create a worktree `wp/<ID>` from `relion-src@afdd816`. Build dir `/opt/relion-opt-tools/builds/<ID>`, Benchmarking build type. Build only `relion_refine relion_refine_mpi` targets (`make -j16 relion_refine`) for speed. `ccache` is not installed: optional, and only with user approval.
2. Develop against **L1** (kernel WPs) or **L0** (numerical WPs) first.
3. Validate on **L2** for the regimes named in the WP spec, against `thresholds.json`.
4. Report using the template: WP id, git SHA, regimes, baseline vs new per-stage median times (and IQR), speedup of the target stage, end-to-end L2 E-step speedup, % of measured peak, correctness metrics vs thresholds, GPU clocks/temperature, known limitations. Record **actual numbers only**. If a run could not be done, say so.
5. Never modify `relion-build-*`, `relion-5.1.1-noalloc`, or the dataset in place.

## Related
[[06-Revised-Roadmap-and-Work-Packages]] · [[03-Speedup-Synthesis-10x]] · [[00-MOC-RELION-CUDA-Optimization]]
