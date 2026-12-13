---
type: "experiment"
id: "EXP-Q5B-PROF"
title: "Host-cost profile of the E-step (fp sampling + CUDA backtraces, L5)"
issues: ["[[Q5b]]"]
kind: "diagnostic"
test_layer: "L2"
fixture_id: "FIX-BG-L2"
policy_id: "POL-GATES"
execution_state: "planned"
quality_verdict: "not-applicable"
performance_verdict: "diagnostic"
provenance: "measured"
source_shas: ["09951dbb1c3204978b5dd81f168cd85690d74384"]
harness_shas: []
artifact_paths: ["runs/I53/prof-l5", "runs/I53/prof-1", "runs/Q5b/prof2-L5", "runs/Q5b/prof2-G3"]
---

# Host-cost profile of the E-step (fp sampling + CUDA backtraces, L5)

**Issues:** [[Q5b]]

## Plan (predeclared before any run)

Diagnostic profile, no gate: locate per-particle host cost by source line to choose the first [[Q5b]] slice. Serial L5 regime because MPI capture windows proved unsafe (see the failed attempt below).

## Run receipts

`runs/I53/prof-l5`: `source.sha` `09951dbb`, `executable.sha256`, `launch.txt`, `regime.log` (traced wall 15.4 s, `EXIT_CODE 0`), `prof.nsys-rep`/`prof.sqlite`, `hostcost.md`, `lines.md`. `runs/I53/prof-1`: failed MPI attempt (leader hung; stopped by PID).

## Comparison and conclusion

First profile with CPU sampling and CUDA call stacks after the sandbox gained perf/nsys ([[05-Test-Environment#Profiling: nsys and perf (2026-11-25)]]). **Diagnostic only: tracing inflates every CUDA call (nsys injection is 26% of samples); never timing evidence.**

**Setup.** `builds/I52-fp`: source `09951dbb` (`src/` identical to the tested v2 code, CTF cache on), `-g -fno-omit-frame-pointer`, Benchmarking flags. [[FIX-BG-L2]] regime L5 (serial `relion_refine`, sub1000, j4, `--iter 1`), `tests/profile_l2.sh` on `wp/I53-host-api` (`d3a3a03f`): `nsys -t cuda,osrt --sample=process-tree --backtrace=fp --cpuctxsw=process-tree --cudabacktrace=all:0`. Analysis: `tests/nsys_lines.py` (charges each sample and each CUDA call to the innermost line in `acc_ml_optimiser_impl.h`/`acc_helper_functions_impl.h`, via `addr2line -i`).

**Findings.**
- Share of all CPU samples by E-step stage: `convertAllSquaredDifferencesToWeights` **16.3%**, `getFourierTransformsAndCtfs` 14.8%, `storeWeightedSums` 9.4%, coarse/fine diff2 6.9/5.2%. The rest is mostly one-off setup of the `--iter 1` run, which does not represent L3.
- `convertAllSquaredDifferencesToWeights` is almost entirely CUDA calls and the profiler's per-call cost; its own computation is 0.5%. The calls are its once-per-pass blocking scalar readbacks: filter count, `sum_weight`, threshold index, significant weight, argmax, max (lines ~2316–2624).
- Largest single CUDA costs per particle: `storeWeightedSums` readback at :3518 (82 µs traced), Fourier/CTF uploads at :526/:702/:439.
- The custom allocator (`alloc` + `_freeReadyAllocs`) appears in 12.5% of samples (inclusive).

**Decision.** Implement the existing, never-built design **Q5-5 (fused significance finalisation)** from `testbed/reports/Q5-sync-inventory.md` §Q5-5 as [[Q5b]] slice 1. It is bitwise by design: −8 syncs, −6 D2H, −2 H2D per particle.

**Failed attempt (method).** A full MPI [[FIX-BG-L3]] run with a `--delay/--duration` capture window (`runs/I53/prof-1`) lost both followers when the window closed, leaving the leader spinning. No OOM kill and no error was logged. Profile serial L2 regimes in full instead.

The generated line tables follow.

**Re-profile of the merged head (`opt/int3` @ `0542a97a`, `builds/INT3-fp`)** in `runs/Q5b/prof2-{L5,G3}`:
- **G3 (global search):** `convertAllSquaredDifferencesToWeights` is 47% of samples, 34 points of it inside the CUDA driver: the one remaining sync waiting for the coarse-scoring kernels. That is GPU-bound time, which the scorer work ([[A3-SINGLE]]) addresses, not copy reduction.
- **L5 (local search):** still host-bound. Remaining sites per particle (traced):
  - end-of-particle `wdiff2s` readback (68 µs) plus a separate synchronous `min_diff2` copy (16 µs);
  - image normalise/transform round trip (31 + 24 µs; I43 found no established gain);
  - fine-pass per-class `getMaxOnDevice` (15 µs);
  - `spectrumAndXi2` readback (16 µs).
- **Slice 2** takes the two bitwise, low-risk blocking points: the `min_diff2` copy and the fine max ([[EXP-Q5B-S2]]).

<!-- relopt:begin lines -->
## CPU samples by E-step stage and leaf category (% of all samples)

| stage | total | RELION code | CUDA driver/runtime | profiler | libc/libm/omp | FFTW | kernel | other |
|---|---|---|---|---|---|---|---|---|
| `(outside E-step)` | 38.7 | 12.4 | 1.0 | 4.6 | 6.5 | 11.5 | 2.5 | 0.2 |
| `convertAllSquaredDifferencesToWeights` | 16.3 | 0.5 | 3.0 | 9.9 | 2.6 | 0.0 | 0.2 | 0.0 |
| `getFourierTransformsAndCtfs` | 14.8 | 6.5 | 2.0 | 4.2 | 1.9 | 0.0 | 0.1 | 0.0 |
| `storeWeightedSums` | 9.4 | 3.9 | 1.6 | 2.8 | 1.0 | 0.0 | 0.1 | 0.0 |
| `getAllSquaredDifferencesCoarse` | 6.9 | 2.0 | 0.7 | 3.3 | 0.9 | 0.0 | 0.1 | 0.0 |
| `getAllSquaredDifferencesFine` | 5.2 | 1.7 | 0.6 | 2.2 | 0.5 | 0.0 | 0.1 | 0.0 |
| `accDoExpectationOneParticle` | 4.0 | 1.8 | 0.1 | 0.9 | 1.2 | 0.0 | 0.0 | 0.0 |
| `buildCorrImage` | 2.0 | 2.0 | 0.0 | 0.0 | 0.0 | 0.0 | 0.0 | 0.0 |
| `windowFourierTransform2` | 0.7 | 0.0 | 0.1 | 0.5 | 0.1 | 0.0 | 0.0 | 0.0 |
| `runDiff2KernelCoarse` | 0.5 | 0.0 | 0.1 | 0.3 | 0.1 | 0.0 | 0.0 | 0.0 |
| `runWavgKernel` | 0.3 | 0.0 | 0.1 | 0.2 | 0.1 | 0.0 | 0.0 | 0.0 |
| `runCollect2jobs` | 0.3 | 0.0 | 0.1 | 0.2 | 0.0 | 0.0 | 0.0 | 0.0 |
| `runDiff2KernelFine` | 0.3 | 0.0 | 0.1 | 0.1 | 0.0 | 0.0 | 0.0 | 0.0 |
| `runBackProjectKernel` | 0.2 | 0.0 | 0.0 | 0.2 | 0.0 | 0.0 | 0.0 | 0.0 |

# Line attribution — /opt/relion-opt-tools/testbed/runs/I53/prof-l5/prof.sqlite

CPU samples 11484; charged to acc_ml_optimiser_impl.h,acc_helper_functions_impl.h: 7036 (61.3%). Load base 0x5c11d1777000.

## CPU samples by E-step source line

| line | enclosing function (inlined) | samples | share |
|---|---|---|---|
| `acc_ml_optimiser_impl.h:439` | `void getFourierTransformsAndCtfs<MlOptimiserCuda>` | 250 | 2.2% |
| `acc_ml_optimiser_impl.h:1161` | `void getAllSquaredDifferencesCoarse<MlOptimiserCuda>` | 224 | 2.0% |
| `acc_ml_optimiser_impl.h:702` | `void getFourierTransformsAndCtfs<MlOptimiserCuda>` | 224 | 2.0% |
| `acc_ml_optimiser_impl.h:526` | `void getFourierTransformsAndCtfs<MlOptimiserCuda>` | 215 | 1.9% |
| `acc_ml_optimiser_impl.h:271` | `void getFourierTransformsAndCtfs<MlOptimiserCuda>` | 186 | 1.6% |
| `acc_ml_optimiser_impl.h:4021` | `void accDoExpectationOneParticle<MlOptimiserCuda>` | 165 | 1.4% |
| `acc_ml_optimiser_impl.h:174` | `void getFourierTransformsAndCtfs<MlOptimiserCuda>` | 142 | 1.2% |
| `acc_ml_optimiser_impl.h:2387` | `void convertAllSquaredDifferencesToWeights<MlOptimiserCuda>` | 136 | 1.2% |
| `acc_helper_functions_impl.h:187` | `buildCorrImage` | 123 | 1.1% |
| `acc_ml_optimiser_impl.h:2598` | `void convertAllSquaredDifferencesToWeights<MlOptimiserCuda>` | 120 | 1.0% |
| `acc_ml_optimiser_impl.h:2316` | `void convertAllSquaredDifferencesToWeights<MlOptimiserCuda>` | 119 | 1.0% |
| `acc_ml_optimiser_impl.h:2624` | `void convertAllSquaredDifferencesToWeights<MlOptimiserCuda>` | 109 | 0.9% |
| `acc_ml_optimiser_impl.h:2602` | `void convertAllSquaredDifferencesToWeights<MlOptimiserCuda>` | 107 | 0.9% |
| `acc_ml_optimiser_impl.h:2496` | `void convertAllSquaredDifferencesToWeights<MlOptimiserCuda>` | 101 | 0.9% |
| `acc_ml_optimiser_impl.h:2353` | `void convertAllSquaredDifferencesToWeights<MlOptimiserCuda>` | 94 | 0.8% |
| `acc_ml_optimiser_impl.h:2346` | `void convertAllSquaredDifferencesToWeights<MlOptimiserCuda>` | 90 | 0.8% |
| `acc_ml_optimiser_impl.h:2574` | `void convertAllSquaredDifferencesToWeights<MlOptimiserCuda>` | 89 | 0.8% |
| `acc_ml_optimiser_impl.h:3518` | `void storeWeightedSums<MlOptimiserCuda>` | 84 | 0.7% |
| `acc_ml_optimiser_impl.h:1481` | `void getAllSquaredDifferencesCoarse<MlOptimiserCuda>` | 83 | 0.7% |
| `acc_ml_optimiser_impl.h:3816` | `void accDoExpectationOneParticle<MlOptimiserCuda>` | 82 | 0.7% |
| `acc_ml_optimiser_impl.h:3033` | `void storeWeightedSums<MlOptimiserCuda>` | 72 | 0.6% |
| `acc_ml_optimiser_impl.h:1331` | `void getAllSquaredDifferencesCoarse<MlOptimiserCuda>` | 72 | 0.6% |
| `acc_ml_optimiser_impl.h:660` | `void getFourierTransformsAndCtfs<MlOptimiserCuda>` | 68 | 0.6% |
| `acc_ml_optimiser_impl.h:659` | `void getFourierTransformsAndCtfs<MlOptimiserCuda>` | 66 | 0.6% |
| `acc_ml_optimiser_impl.h:1944` | `void getAllSquaredDifferencesFine<MlOptimiserCuda>` | 63 | 0.5% |
| `acc_ml_optimiser_impl.h:2271` | `void convertAllSquaredDifferencesToWeights<MlOptimiserCuda>` | 62 | 0.5% |
| `acc_helper_functions_impl.h:1215` | `runDiff2KernelCoarse` | 56 | 0.5% |
| `acc_ml_optimiser_impl.h:2345` | `void convertAllSquaredDifferencesToWeights<MlOptimiserCuda>` | 56 | 0.5% |

## CUDA runtime time by API and E-step line (public entry points only; total 1486 ms)

| API | line | calls | total ms | mean µs |
|---|---|---|---|---|
| `cudaEventRecord` | `(outside E-step files)` | 73,030 | 88.6 | 1.2 |
| `cudaMemcpyAsync` | `acc_ml_optimiser_impl.h:3518` | 1,000 | 82.1 | 82.1 |
| `cudaMemcpyAsync` | `acc_ml_optimiser_impl.h:526` | 2,000 | 73.0 | 36.5 |
| `cudaMemcpyAsync` | `acc_ml_optimiser_impl.h:702` | 2,000 | 56.7 | 28.3 |
| `cudaMemcpyAsync` | `(outside E-step files)` | 10 | 52.8 | 5283.2 |
| `cudaEventQuery` | `(outside E-step files)` | 74,304 | 49.3 | 0.7 |
| `cudaMemcpyAsync` | `acc_ml_optimiser_impl.h:439` | 1,000 | 29.8 | 29.8 |
| `cudaMemcpyAsync` | `acc_ml_optimiser_impl.h:1161` | 6,000 | 24.9 | 4.1 |
| `cuModuleLoadData` | `(outside E-step files)` | 38 | 23.8 | 627.0 |
| `cudaMemcpy` | `acc_ml_optimiser_impl.h:3521` | 1,000 | 18.0 | 18.0 |
| `cuLaunchKernel` | `(outside E-step files)` | 4,006 | 18.0 | 4.5 |
| `cudaMemcpyAsync` | `acc_ml_optimiser_impl.h:2598` | 2,000 | 17.5 | 8.7 |
| `cudaMemcpyAsync` | `acc_ml_optimiser_impl.h:2353` | 1,996 | 16.8 | 8.4 |
| `cudaMemcpyAsync` | `acc_ml_optimiser_impl.h:770` | 1,000 | 16.5 | 16.5 |
| `cuModuleUnload` | `(outside E-step files)` | 38 | 16.5 | 433.0 |
| `cudaMemcpyAsync` | `acc_ml_optimiser_impl.h:2411` | 1,000 | 15.8 | 15.8 |
| `cudaMemcpyAsync` | `acc_ml_optimiser_impl.h:2887` | 1,000 | 15.0 | 15.0 |
| `cudaMemcpyAsync` | `acc_ml_optimiser_impl.h:2316` | 1,000 | 14.8 | 14.8 |
| `cudaMemcpyAsync` | `acc_ml_optimiser_impl.h:2496` | 1,000 | 14.8 | 14.8 |
| `cudaEventRecord` | `acc_ml_optimiser_impl.h:665` | 2,000 | 14.6 | 7.3 |
| `cudaMemcpyAsync` | `acc_ml_optimiser_impl.h:3124` | 1,000 | 14.5 | 14.5 |
| `cudaMemcpyAsync` | `acc_ml_optimiser_impl.h:2350` | 1,000 | 14.2 | 14.2 |
| `cudaLaunchKernel` | `acc_ml_optimiser_impl.h:439` | 2,000 | 13.9 | 7.0 |
| `cudaMemcpyAsync` | `acc_ml_optimiser_impl.h:2579` | 1,000 | 13.8 | 13.8 |
| `cudaMemcpyAsync` | `acc_ml_optimiser_impl.h:2550` | 1,000 | 13.7 | 13.7 |
| `cudaMemcpyAsync` | `acc_ml_optimiser_impl.h:2602` | 1,000 | 12.9 | 12.9 |
| `cudaMemcpyAsync` | `acc_ml_optimiser_impl.h:2888` | 1,000 | 12.8 | 12.8 |
| `cudaMemcpyAsync` | `acc_ml_optimiser_impl.h:2387` | 1,000 | 12.8 | 12.8 |
<!-- relopt:end lines -->


## Re-profile on the current head (2026-11-25)

**Setup:** `builds/A2-fp`, which is A2 slice 1 source with `RELION_A2_BATCH` unset, so the production path runs. Host `-O3` (corrected [[I54]] build script, harness `e38c31a8`), frame pointers, nsys CPU sampling. Artifacts: `runs/HOSTPROF/{L5,RL5,G3}/lines.md`.

**Host-sample share by stage (%):**

| stage | L5 (BG local) | RL5 (RIB local) | G3 (BG global) |
|---|---|---|---|
| outside the E-step (FFTW, I/O, M-step) | 44.9 | 54.0 | 21.4 |
| convertAllSquaredDifferencesToWeights | 15.3 | 10.2 | **40.6** |
| getFourierTransformsAndCtfs | 12.5 | 12.1 | 12.9 |
| storeWeightedSums | 8.5 | 7.2 | 10.3 |
| coarse + fine diff2 (host side) | 11.7 | 10.1 | 4.5 |

**Findings:**
- **Local phases are flat.** In RL5 no source line exceeds 1.8% of samples, and the stage totals are mostly profiler, driver and launch overhead spread across many lines. No host target is worth one code change. The largest block is outside the E-step: FFTW and M-step, the reconstruction side ([[I49]]).
- **The global phase concentrates in host waits on GPU work.**
  - `acc_ml_optimiser_impl.h:2317` (`filterGreaterZeroOnDevice` over the O×T coarse weights) holds 19.0% of samples, and 27.1% of samples are in the CUDA driver inside `convertAllSquaredDifferencesToWeights`. These are blocking synchronizations, so the samples measure waits on the preceding coarse kernel and the CUB filter/sort, not host computation.
  - `getArgMaxOnDevice` (`:2717`) adds 5.9% and the significance readback (`:2368`) 3.6%.
  - With A2 the coarse kernel shrinks, and what is left is the coarse weight pipeline: filter, sort, cumulative sum and readback over 774k entries per particle.
- **Next candidate (new, unmeasured):** a fused coarse-significance pass on the device (threshold search without a full sort). Profile its GPU share on A2 B=8 before designing anything.
