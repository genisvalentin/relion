---
tags: [relion, testbed]
---
# 05 — Test environment (as built)

## Benchmark environment
Root: `/opt/relion-opt-tools/testbed` (host-shared, persistent). Dataset (read-only): `/workspace/projects/RELION-opt/benchmark-dataset/PrecalculatedResults` (beta-galactosidase, 4501 particles, box 256, 1.244 Å/px, D2; reference refinement `Refine3D/job019`).

**Accepted transfer fixtures (I34):** [EMPIAR-10028](https://www.ebi.ac.uk/empiar/EMPIAR-10028/) at 30,000 particles (verified CUDA MPI baseline: 3.7799 Å at corrected masked FSC 0.143), and [EMPIAR-10097](https://www.ebi.ac.uk/empiar/EMPIAR-10097/) at 50,000 particles (verified CUDA MPI baseline: 4.7588 Å at corrected masked FSC 0.143; `runs/EMPIAR-10097/baseline-50k-r1/`). Both use the same reference, mask and `n3/j4` layout as their previous runs. Judge quality against the corresponding matched baseline, not the deposited full-dataset resolution. The 50k expansion preserves the 30k parent and its deposited half-sets; only 20k additional images were downloaded.

Retired second-dataset attempt (I26): [EMPIAR-10256](https://www.ebi.ac.uk/empiar/EMPIAR-10256/) TRPV5–CaM, C1, with [EMD-0607](https://www.ebi.ac.uk/emdb/EMD-0607). Public deposited particle metadata (66,071 rows) and a 256×256 mode-2 stack header were retrieved; provenance hashes are in `testbed/datasets/EMPIAR-10256/preflight.sha256`. The bounded acquisition script pins seed `10256`, selecting 4,821 deposited particles across 51 stacks (halves 2,417 and 2,404); all 51 stacks passed file-size/header/index checks (5.22 GiB, per-stack hashes in `subset-manifest.json`). `relion_convert_star` preserved both deposited half-sets, inferred 1.058999 Å/px, preserved the 2.6/2.7 mm Cs split, and converted origins from pixels to Å. Runner: `testbed/runs/EMPIAR-10256/run.sh`; first C1 native CUDA MPI baseline is `baseline-r1` (n3/j4, no MPS). The deposited EMD-0607 map was downloaded; `initial_lp50.mrc` and a common soft `mask.mrc` are checksummed in `reference.sha256`. The initial 50 Å start completed but did not reach the angular regime under test (see [[SRC-03-Results|03-Results]]). A 15 Å-start diagnostic (`reference-lp15.sha256`) uses the same deposited map and unchanged mask/subset. Not the selected transfer fixture; no schedule comparison was run. The replacement should have a documented full-refinement workflow near 3 Å.

| item | value |
|---|---|
| GPU | RTX 2000 Ada Laptop, sm_89, 24 SMs, 8 GB, driver 595.99.02; performance counters enabled |
| Measured peaks (`calib/peaks.json`) | FP32 6.93 TFLOP/s · TF32 20.8 · FP16 40.1 · BF16 40.7 · D2D 219 GB/s (FP16/FP32 = 5.8×) |
| CPU / RAM (container cgroup) | 20 CPUs (Core Ultra 7 165H, hybrid P/E cores) / 24 GiB |
| Toolchain | CUDA 13.2 (`/opt/cuda/current`), gcc 14, CMake 3.26, OpenMPI 5.0.7, system FFTW 3.3.10 |
| Always export | `LD_LIBRARY_PATH=/opt/cuda/current/lib64:$LD_LIBRARY_PATH TMPDIR=/opt/relion-opt-tools/testbed/tmp` (`/tmp` is a 512 MB tmpfs) |

## Source, branches, builds
- Repo: `src/relion` (local git, no remote).
  - Tag `upstream-afdd8167` → branch `opt/base` (build fixes + env-gated stage timers).
  - `wp/<WP-code>-*` per work package, with worktrees in `src/wt/<code>`.
  - Integration branch **`opt/int2`** (tag `relion-opt-v1`).
- Builds (`builds/<name>`, Benchmarking type, `CUDA_ARCH=89`, `CachedAlloc=ON`):

| build | content |
|---|---|
| `baseline-bench` | `opt/base` = upstream performance code (reference for speedups) |
| `INT2-bench` | `opt/int2` = Q0 + Q5 + H1 + H2 + K1 + K2 (current best) |
| `DIAG-bench` | `opt/int2` + diagnostic named CTIC/CTOC wall/CPU timers |
| `baseline-prof` | Profiling type (NVTX) |
| `<WP>-bench` | work-package build |

## Test layers and experiment registry
| layer | purpose | current state |
|---|---|---|
| L0 | Offline numerical experiments: NumPy E-step, precision, calibration, bounds | H0 built; pose self-check passes; posterior calibration incomplete (I07) |
| L1 | Replay a captured real per-particle input through kernels | PARTLY DONE: first non-CC CUDA coarse diff2 call, 2D data + 3D projector; G3 and L5 pass. `l1bench/replay_diff2.cu`, `capture_l2.sh`; other stages not captured. |
| L2 | One iteration, 1000-particle subset: G2/G3 global; L4/L5 local | `fixtures/regimes/*.sh`, approx. 5–12 s |
| L3 | Full job019 auto-refine, `--pad 1`, `mpirun -n 3`, `--j 4` | `fixtures/L3.sh`, approx. 10 min baseline |

**Measurement experiments (M0–M8)** are experimental gates, not test-layer names. The historical “Phase-M” name refers to the offline measurement work area, not a current roadmap phase. H0 is the M0 NumPy harness; its repository path is `phaseM/h0` relative to the testbed root. Work packages link to these named gates:

| code | experiment | status / dependency |
|---|---|---|
| M0 | NumPy E-step harness and RELION posterior calibration | PARTLY DONE; H0 pose/median checks pass, but I07 per-particle calibration remains OPEN |
| M1 | B&B bound comparison (deterministic vs high-probability) | GATED on resolving I07; F20 / E0, E1 |
| M2 | precision margins for reduced-precision GEMM | GATED on calibrated posterior / I07; F24 / A1–A7 |
| M3 | PCA subspace rank | GATED; F26 / B3 |
| M4 | polar ψ-FFT agreement and sample recall | GATED; F26 / B1 |
| M5 | BP sharing factor for orientation binning | GATED on L1 captures; F29 / A6 |
| M6 | certified cross-iteration support reuse | PARKED pending sound certificate; F11 |
| M7 | schedule replay | GATED; F05 / D2 |
| M8 | metadata-only CTF cutoff work saved vs M-step weight loss | GATED; F06 / E2 |

## Fixtures, measurements and tools
L3 command: `fixtures/L3.sh`. `NRANKS`, `NTHREADS`, `PREREAD`, `POOL`, `LOCAL_ORDER`, `EXTRA_FLAGS` and `RANK_WRAPPER` are experiment controls only; **reported code speedups use baseline layout (n3, j4, no MPS) and baseline flags.** `tools/gpu_lock.sh` serialises GPU use and logs host load. Other tool names and purposes are documented beside the tools in `tools/`.

## Acceptance rules
- **L2:** compare against baseline repeats in `fixtures/thresholds_pad1.json`; poses identical, map FSC 1.0, Δpmax ≤ 4.5e-4, Δloglik ≤ 0.1.
- **L3 resolution gate:** use `relion_postprocess` with the same job020 mask, pixel size and flags on the paired baseline and candidate. Require both **interpolated** corrected masked FSC 0.143 and 0.5 crossings to differ by at most **0.10 Å absolute** (beta-gal baseline approximately 3.009 / 3.495 Å). Missing/nonfinite crossings do not pass. Report both deltas, mean corrected FSC over shells 60–120, and the historical strict verdict (both crossings within 0.02 Å and mean FSC within 0.005). A relaxed-gate pass that fails the strict check is a quality trade-off, not bitwise or unchanged-map equivalence. L2 correctness gates for arithmetic-preserving work are unchanged.
  - From the testbed, run `python3 tools/fsc_metrics.py --gate BASELINE_DIR CANDIDATE_DIR [CANDIDATE_DIR ...]` on runs postprocessed with the same mask/settings. It prints both verdicts and returns nonzero for a failed resolution gate or a mismatched FSC grid; it does not verify mask provenance.
- **Timing:** median of ≥3 repeats after warm-up; report host load. L2 noise ≤1.5 % IQR; L3 baseline repeats differ by 0.4 %.

## Protocol per work package
1. Branch `wp/<code>-<name>` from integration, with a switch back to the original path where possible.
2. Iterate on L0/L1/L2; check correctness against thresholds; A/B interleaved against integration.
3. Record measured results in the testbed's `reports/`; lead verifies, merges, runs L3 at milestones. L1 capture code: `wp/L1-capture` commit `1cff3ffb`; build `builds/L1-bench`.
4. Do not modify dataset or other installs (`relion-fixed`, `relion-build-fixed`, `relion-src`).

## Links
[[SRC-00-Index|00-Index]] · [[SRC-02-Roadmap|02-Roadmap]] · [[SRC-03-Results|03-Results]] · [[SRC-04-Backlog|04-Backlog]]
