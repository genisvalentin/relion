---
tags: [relion, testbed]
---
# 05 — Test environment (as built)

Root: `/opt/relion-opt-tools/testbed` (host-shared, persistent). Dataset (read-only): `/workspace/projects/RELION-opt/benchmark-dataset/PrecalculatedResults` (beta-galactosidase, 4501 particles, box 256, 1.244 Å/px, D2; reference refinement `Refine3D/job019`).

## Hardware and container
| item | value |
|---|---|
| GPU | RTX 2000 Ada Laptop, sm_89, 24 SMs, 8 GB, driver 595.99.02; performance counters enabled |
| Measured peaks (`calib/peaks.json`) | FP32 6.93 TFLOP/s · TF32 20.8 · FP16 40.1 · BF16 40.7 · D2D 219 GB/s (FP16/FP32 = 5.8×; H100 ≈ 15×) |
| CPU / RAM (container cgroup) | 20 CPUs (Core Ultra 7 165H, hybrid P/E cores) / 24 GiB |
| Toolchain | CUDA 13.2 (`/opt/cuda/current`), gcc 14, CMake 3.26, OpenMPI 5.0.7, system FFTW 3.3.10 |
| Always export | `LD_LIBRARY_PATH=/opt/cuda/current/lib64:$LD_LIBRARY_PATH TMPDIR=/opt/relion-opt-tools/testbed/tmp` (`/tmp` is a 512 MB tmpfs) |

## Source, branches, builds
- Repo: `src/relion` (local git, no remote).
  - Tag `upstream-afdd8167` → branch `opt/base` (build fixes I02–I05 + env-gated stage timers `RELION_STAGE_TIMERS=1`).
  - `wp/<WP-code>-*` per work package, with worktrees in `src/wt/<code>`.
  - Integration branch **`opt/int2`** (tag `relion-opt-v1`).
- Builds (`builds/<name>`, Benchmarking type, `CUDA_ARCH=89`, `CachedAlloc=ON`); make targets `refine refine_mpi`:

| build | content |
|---|---|
| `baseline-bench` | `opt/base` = upstream performance code (the reference for all speedups) |
| `INT2-bench` | `opt/int2` = Q0 + Q5 + H1 + H2 + K1 + K2 (current best) |
| `DIAG-bench` | `opt/int2` + named CTIC/CTOC wall/CPU timers (`-DACC_NAMED_TIMERS`) |
| `baseline-prof` | Profiling type (NVTX) |
| `<WP>-bench` | one build per work package |

## Test layers
| layer | what | status |
|---|---|---|
| L0 | NumPy harness M0 (`phaseM/h0`): RELION-convention CTF, whitening, projector, HEALPix grids, diff2, posteriors | built; pose self-check passes; I07 open |
| L1 | kernel replay of captured per-particle inputs (ENV-4) | **not built**; kernel work so far used L2 + nsys/ncu and per-WP micro-benchmarks (`l1bench/k1_proj.cu`) |
| L2 | one iteration of `relion_refine` on a 1000-particle subset: regimes **G2, G3** (global, HEALPix order 2/3) and **L4, L5** (local, order 4/5) | `fixtures/regimes/*.sh`, ≈5–12 s each |
| L3 | full auto-refine, job019 flags with `--pad 1`, `mpirun -n 3`, `--j 4` | `fixtures/L3.sh`, ≈10 min baseline |

L3 baseline command: `fixtures/L3.sh`. The options `NRANKS`, `NTHREADS`, `PREREAD`, `POOL`, `LOCAL_ORDER`, `EXTRA_FLAGS` and `RANK_WRAPPER` exist for experiments only; **reported speedups use the baseline layout (n3, j4, no MPS) and the baseline flags.**

## Tools (`tools/`)
| tool | purpose |
|---|---|
| `gpu_lock.sh` | serialises GPU use and logs host load; refuses if another compute process runs (ignores the MPS server) |
| `run_regime.sh` | warm-up + N repeats of an L2 regime → `result.json` (medians, IQR, timers, GPU clocks) |
| `compare_runs.py` | pose / shift / pmax / loglik deltas (symmetry-aware) and map FSC between two runs |
| `l3_summary.py` · `postproc.sh` · `fsc_metrics.py` | L3 wall time and per-iteration E-step · `relion_postprocess` with the job020 mask · interpolated FSC crossings and mean FSC |
| `nsys_summary.py` · `sample_threads.py` | kernel busy fraction, kernel/API totals · /proc thread-state sampler |
| `starfile_np.py`, `mrc_np.py`, `parse_timers.py`, `report.py` | I/O and reporting libraries (self-test: `tools/self_test.py`, 19/19) |
| `mps.sh` | start/stop the CUDA MPS daemon (setup experiments only) |

## Acceptance rules
- **L2, exact changes:** vs the baseline repeats in `fixtures/thresholds_pad1.json`. Baseline repeats give identical poses, map FSC 1.0, Δpmax ≤ 4.5e-4, Δloglik ≤ 0.1.
- **L3, "resolution matches":** `relion_postprocess` with the job020 mask. Masked FSC 0.143 and 0.5 crossings must each be within 0.02 Å of the baseline (3.009 / 3.495 Å), and the mean corrected FSC over shells 60–120 within 0.005 of the baseline (0.4973). Two baseline runs differ by 0.002 Å and 3e-5.
- **Timing:** median of ≥3 repeats after a warm-up (L2), with load < 6 logged. L2 noise is ≤1.5 % IQR; L3 baseline repeats differ by 0.4 %.

## Protocol for every work package
1. Branch `wp/<code>-<name>` from the current integration branch, with an env switch back to the original code path where possible.
2. Iterate on L2 (or L0/L1); check correctness against the thresholds; A/B interleaved against the integration build.
3. Report real numbers in `testbed/reports/<code>-*.md`; the lead verifies, merges, and runs L3 at milestones.
4. Never modify the dataset or the other agent's installs (`relion-fixed`, `relion-build-fixed`, `relion-src`).

## Links
[[00-Index]] · [[02-Roadmap]] · [[03-Results]] · [[04-Backlog]]
