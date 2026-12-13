---
type: "experiment"
id: "EXP-X10-PROFILE"
title: "X10 audit: v7 runtime budget, round-trip census, thread sweep and microbenchmarks"
issues: ["[[H7]]", "[[H8]]", "[[I49]]", "[[A9]]", "[[H9]]", "[[I38]]"]
kind: "profile"
test_layer: "L3"
fixture_id: "FIX-BG-L3"
policy_id: "POL-GATES"
execution_state: "complete"
quality_verdict: "not-scored"
performance_verdict: "not-scored"
provenance: "measured"
source_shas: ["a2456f26bb71609dec443f828fd198a417a6bd48"]
harness_shas: []
artifact_paths: ["runs/X10/prof", "runs/X10/jsweep", "runs/X10/trpv5g", "runs/X10/ubench", "runs/X10/scripts", "runs/EMPIAR-10256/bp8-50k-r1"]
---

# X10 audit: v7 runtime budget, round-trip census, thread sweep and microbenchmarks

**Issues:** [[H7]] · [[H8]] · [[I49]] · [[A9]] · [[H9]] · [[I38]] — synthesis and ranking in [[02-Roadmap#Path to 10× — X10 audit (2026-12-04)]].

## Plan (predeclared before any run)

Diagnostic only: no code change, **no performance or quality verdict**. Questions:

1. Where does v7 wall go on [[FIX-BG-L3]], by phase, with CPU/GPU/transfer/I/O overlap?
2. Does the particle loop scale with host threads, and is it limited by GPU throughput or by host round trips?
3. What bounds each 10× contender?

Transfer checks on [[FIX-TRPV5-50K]] covered its first-iteration (CC) and global phases, which earlier profiles did not.

## Run receipts

- **Source / executable:** `opt/int3` @ `a2456f26bb71609dec443f828fd198a417a6bd48` (= `relion-opt-v7`), build `builds/BP8` (Benchmarking, `CUDA_ARCH=89`, `DeviceTexture=ON`, so `PROJECTOR_NO_TEXTURES` is undefined), `relion_refine_mpi` sha256 `f10813c9116b4fed…`, checked against `executables.sha256`.
- **Host:** RTX 2000 Ada Laptop 8 GB (sm_89, 22 SMs), Intel Core Ultra 7 165H (16 cores / 22 threads), CUDA 13.2, driver 595.99.02. AC power checked; bench lock and `gpu_lock.sh` held for every run.
- **Layout:** n3 (leader + 2 followers), `--j 4` unless stated, `--gpu 0`, seed 1; recipes `fixtures/L3.sh` and `fixtures/TRPV5-50K.sh`, unchanged flags.

| Arm | Directory (testbed) | Instrumentation | WALL_SECONDS | Note |
|---|---|---|---|---|
| BG timers | `runs/X10/prof/timers` | `RELION_STAGE_TIMERS=1` | 140.6 | budget source |
| BG nsys | `runs/X10/prof/nsys` | `nsys -t cuda` per rank | 417.2 | app it000→end 149.0 s vs 133.3 s untraced (+12%); the rest is nsys report generation |
| BG perf | `runs/X10/prof/perf` | `perf record -F 999 -k mono -m 16` per rank (`perfwrap.sh`) | 144.4 | anchors `anchor.N.txt` |
| BG `--j` sweep | `runs/X10/jsweep/j{4,8,2,6}` | none | 139.4 / 135.6 / 157.8 / 132.9 | run order j4, j8, j2, j6; j6 overlapped one single-threaded analysis job |
| TRPV5 it1–3 timers | `runs/X10/trpv5g/timers` | stage timers | 283.6 | `--auto_iter_max 3` |
| TRPV5 it1–3 nsys | `runs/X10/trpv5g/nsys` | `nsys -t cuda` | 709.4 | app it000→end 320.1 vs 278.6 s (+15%); one corrupt 183,205 s kernel record dropped |
| TRPV5 it1–3 perf | `runs/X10/trpv5g/perf3` | perf + timers | 291.6 | |
| TRPV5 it1 timers | `runs/X10/trpv5g/timers1` | stage timers | 182.6 | `--auto_iter_max 1` |
| TRPV5 order 3 (failed) | `runs/X10/trpv5g/nsys3` | `nsys -y 375 -d 190` | 569.4 (EXIT 143) | nsys `-d` SIGTERMs the app at the end of the window; rank streams truncated, not importable |
| TRPV5 order 3 | `runs/X10/trpv5g/nsys4` | `nsys -y 372`, `--auto_iter_max 6` | 629.9 (EXIT 0) | trace covers the it6 particle loop (77.2 s burst) on both followers |
| Microbenchmarks | `runs/X10/ubench` | `satomics.cu`, `texfetch.cu`, `graphbench.cu` / `graphbench2.cu` (nvcc, sm_89) | — | under bench lock + `gpu_lock.sh` |

Disk rule: `tools/clean_run.sh` was run on `runs/X10/{prof,jsweep,trpv5g}` after analysis. Per-iteration maps and the multi-GB SQLite exports are gone; the `.nsys-rep` files, perf data, STARs, logs and `runmon.csv` remain. Regenerate a census input with `nsys export -t sqlite -o X.sqlite X.nsys-rep`.

Scripts: `runs/X10/scripts/{iter_budget.py, perf_phase.py, nsys_copy_split.py, nsys_iter_busy.py, nsys_census.py}`. Cost model: `Experiments/assets/X10/cost_model.py` (vault). v7 TRPV5 full-run budget from `runs/EMPIAR-10256/bp8-50k-r1` ([[EXP-H6-BP8]]).

## Results

### 1. FIX-BG-L3 runtime budget (v7, timers run 140.6 s; untraced j4 run 139.4 s)

Box 256, pad 1, final current size 202, 4,501 particles, D2; 20 iterations + final joined iteration. Iteration walls from `run_it*_optimiser.star` mtimes; inner splits from RELION's timing table.

| Bucket | s | % | Limited by |
|---|---|---|---|
| Startup (read particles, it000) | 7.2 | 5.1 | host I/O + CPU |
| `expectationSetup` + `malloc_trim` (`expectation_1`) | 5.9 | 4.2 | host serial (reference pad + FFT) |
| `calculateExpectedAngularErrors` / `updateAngularSampling` / device set-up | 2.2 / 1.5 / 0.8 | 3.4 | host serial |
| E-step rest outside the loop (BP fetch, teardown) | 3.9 | 2.8 | host serial |
| **Particle loop it1** (`--firstiter_cc`) | 5.0 | 3.5 | mixed (GPU busy 58%) |
| **Particle loop it2** (broad posterior) | 13.7 | 9.8 | GPU (busy 80%) |
| **Particle loop it3–20** | 64.4 | 45.8 | **host round trips** (GPU busy 48%) |
| M-step (`reconstruction` 16.1 s) | 16.7 | 11.9 | host serial, single-threaded |
| `writeOutput` | 4.9 | 3.5 | I/O |
| other inter-iteration | 2.4 | 1.7 | |
| Final joined iteration: loop / serial | 6.5 / 5.4 | 8.5 | GPU busy 67% / host |

Particle loop ≈ 89.6 s (64%); everything outside it ≈ 51 s (36%). GPU busy = union of kernel and copy intervals over both followers per iteration burst (`prof/nsys/busy_both.txt`). Whole run: kernel union 45.1 s, copy+memset union 25.2 s, combined 60.4 s.

### 2. Particle-loop scaling with host threads (untraced)

`--j` 2 / 4 / 6 / 8 → 157.8 / 139.4 / 132.9 / 135.6 s. With the ≈ 48–51 s outside the loop unchanged, the loop goes ≈ 107 → 89 → 83 → 86 s. It saturates at ≈ 85 s, about 1.9× the whole-run kernel union, while the GPU is idle half the time in iterations 3–20.

### 3. Round-trip census (BG rank 1, nsys; per particle-iteration, 47,859 particle-iterations)

| CUDA API | per particle | thread-s | note |
|---|---|---|---|
| all calls | 577 | 226.6 | 63% of the 4 worker threads' loop time |
| `cudaMemcpyAsync` | 48.1 | 159.7 | pageable, so it blocks the thread |
| `cudaLaunchKernel` | 58.5 | 26.2 | 9.4 µs mean |
| `cudaEventQuery` | 303.6 | 14.1 | allocator deferred-free polling ([[H8]]) |
| `cudaEventRecord` (+ `_ptsz`) | 78.4 | 16.3 | |
| `cudaStreamSynchronize` | 9.2 | 1.0 | |

| memcpy | per particle | API (blocking) thread-s | GPU copy s | queue delay s |
|---|---|---|---|---|
| D2H < 4 KB (scalars) | 7.5 | **68.9** | 0.74 | 67.0 |
| D2H 64–256 KB (Fourier images) | 2.5 | **34.5** | 2.20 | 28.8 |
| D2H 4–64 KB | 0.8 | **24.4** | 0.14 | 23.8 |
| D2H 256 KB–1 MB | 0.2 | 6.3 | 0.54 | 5.1 |
| H2D, all sizes | 31.9 | 22.9 | 9.7 | (async after staging) |

D2H readbacks are synchronisation points: 134 thread-s of waiting for 3.6 s of copying. Kernels per particle: 55.2 under 10 µs (6.5 s in total), 5.5 at 10–50 µs, 1.7 at 50–500 µs and 0.1 at ≥ 0.5 ms. Top kernels per particle include `DeviceReduceSingleTile` ×7.95, FFT pieces ×6, init/multi ×6, scan, sort, sigfinal, mask and window, around BP8 (177 µs), wavg (38 µs) and the diff2 kernels. Each particle moves ≈ 850 KB H2D and ≈ 350 KB D2H at 6–7.5 GB/s (pageable). The traced run lengthened application time by 12%, so API durations are indicative. Queue delays come from GPU-side ordering and are not created by tracing.

### 4. Stage timers (BG, per follower, thread-s summed over 4 threads)

`accDoExpectationOneParticle` 340.8. Within it: `getFourierTransformsAndCtfs` 113.7 (mask/normalise/FFT 82.2, `powerClass` 17.1, prior 6.4), `convertToWeights` coarse 50.7 + fine 47.7, `storeWeightedSums` 70.4 (wavg+BP launch+sync 29.2, host prep 15.6, collect2+metadata 15.3, post loops 4.8), coarse diff2 28.8, fine diff2 23.8. Wall columns include waiting on other threads' GPU work ([[07-Handoff-10x]]).

### 5. Host profile (BG rank 1, perf, untraced)

- **Outside the particle loop** (main thread, no worker sample within 20 ms): 44.7 s on-CPU. Kernel 12.5 (page faults/zeroing), `libfftw3` 6.8, libc 4.4, libm 2.7, `applyPointGroupSymmetry` 2.1, `writeMRC` 1.9, `softMaskOutsideMap` 1.9, `windowToOridimRealSpace` 1.4, `griddingCorrect` 1.4, libcuda 1.3, MPI 2.0, `reconstruct` 0.9, `solventFlatten` 0.6.
- **Particle loop** (all threads): 284.0 thread-s on-CPU. `libcuda` 142.8 (50.3%), libc 24.9, kernel 14.5, `MultidimArray` resize 19.3 (double 10.7 + complex 8.6), `CudaCustomAllocator::_freeReadyAllocs` 6.85, `Projector::project` 5.95, pthread mutex/rwlock 7.1.

### 6. FIX-TRPV5-50K (box 192, C1, 50k particles)

- **v7 per-order wall** (`bp8-50k-r1`, 1702.2 s): startup 4.7; order 2 = 358.0 (it1 **177.0**, it2–5 49.3 / 44.1 / 44.7 / 42.9); order 3 = 481.0 (6 iterations, 73–82 s each); order 4 = 98.1; order 5 = 177.2; order 6 = 358.1; final joined = 225.1.
- **it1 (CC):** `cuda_kernel_diff2_CC_coarse` 91.5 s of rank 1's 93.9 s kernel union in the 177.5 s window, with both followers running it, so the GPU is saturated. Worker threads are 75% in CUDA API, 474 thread-s of D2H waits behind it ([[A9]]).
- **it2–3:** rank-1 GPU busy 24% / 20%. API is 30% of worker time (D2H 90.4 thread-s, launches 29.9). perf: libcuda 43.6%, libc 14.2%, kernel 8.1%, `MultidimArray` resize 7.8%, `_freeReadyAllocs` 4.3%, MPI 4.0% of on-CPU samples. These iterations are host-bound by host compute on orientation-space arrays as well as by round trips ([[H7]] S3, [[H8]]).
- **it1 only (`timers1`):** `convertToWeights(coarse)` 208.3 wall / 188.0 CPU thread-s, mostly spinning behind the CC kernel.
- **Order 3:** see section 8.

### 7. Microbenchmarks (RTX 2000 Ada, `runs/X10/ubench`)

| `satomics.cu` (2^26 updates into 2048 bins per block) | time | throughput |
|---|---|---|
| shared float `atomicAdd` (SASS `ATOMS.CAST.SPIN` loop) | 1.767 ms | 52.2 Gupd/s |
| shared int32 fixed point (native `ATOMS.ADD`) | 0.856 ms | 107.8 Gupd/s |
| shared int64 fixed point | 2.879 ms | 32.1 Gupd/s |
| global float `atomicAdd` (`RED`) | 7.388 ms | 12.5 Gupd/s |

| `texfetch.cu` (trilinear, random sub-voxel positions) | R=48 | R=96 | R=128 |
|---|---|---|---|
| 2 × FP32 `tex3D` (production) | 15.6 | 12.3 | 6.8 Gproj/s |
| 1 × float2 `tex3D` (same values) | 29.4 | 25.4 | 10.8 |
| 1 × half2 `tex3D` (FP16 storage) | 39.2 | 38.4 | 19.1 |

**Submission patterns, CUDA graphs and the two-context penalty** (`graphbench.cu`, `graphbench2.cu`, outputs `graphbench.out`, `graphbench2.out`). The workload is census-shaped and has no real GPU work. One "particle" is 11 segments, each with 2 tiny pageable H2D, 5 tiny kernels (≈ 2 µs) and 1 blocking 4-byte D2H readback.

| Pattern | 1 proc × 1 thread (µs/particle) | 1 proc × 4 threads (particles/s) | 1 proc × 8 threads | **2 procs × 4 threads (aggregate)** |
|---|---|---|---|---|
| stream launches + 11 readbacks (today) | 273.6 | 10,841 (10,004 rerun) | 11,687 | **3,232** (2.3–2.5 ms/particle/thread) |
| CUDA graph per segment + 11 readbacks | 224.5 | 14,639 | 16,200 | 3,944 |
| stream launches, 1 readback | 136.9 | 11,032 | 12,925 | 9,813 |
| one graph per particle, 1 readback | 92.8 | 18,577 | 24,806 | **16,676** |

With one process, graphs and readback removal each give little alone at 4 threads (+35% and +2%) and much together (+71%). With **two processes on one GPU (the n3 layout, two contexts, no MPS)**, today's pattern loses 3.1× aggregate throughput and each particle takes 6× longer: every blocking readback pays for context switches between the followers. Removing readbacks recovers 3.0×, and readbacks plus graphs (or batching) 5.2×; graphs alone recover 1.2×. Calibration against the real BG loop (both followers ≈ 1.12k particles/s, i.e. 0.89 ms per particle): kernel time ≈ 0.47 ms + this round-trip overhead ≈ 0.31 ms + ≈ 0.11 ms other. This explains the 48% GPU busy in iterations 3–20 and the flat `--j` scaling. It also shows the "GPU-side cap" risk in [[H7]] is itself driven by the number of round trips.

### 8. Local-search orientation multiplicity (model) and TRPV5 order 3

Expected particles per window orientation, m = N·W/O (uniform orientations, 3σ prior window ≈ 207 orientations from the saved `rlnSigmaPriorRotAngle`): BG (2,250 per half, D2) 6.3 / 0.79 / 0.10 / 0.01 at orders 4 / 5 / 6 / 7; TRPV5 (25k per half, C1) 17.5 / 2.2 / 0.27 at orders 4 / 5 / 6. A model, not a measurement.

**TRPV5 order 3** (`nsys4`, it6 particle loop, 77.2 s): two-follower GPU busy union **44.8 s (58%)**, kernel union 35.5 s (46%). Kernel sums: `diff2_fine_pre` 27%, BP8 9%, radix sort 9%, cuBLAS `Kernel2` 8% and SGEMM 4% ([[A2]]), wavg 3%. Order 3 (481 s, the largest TRPV5 block) is therefore partly host-bound, like BG's middle iterations, with fine diff2 the main GPU cost. Two-follower busy for order 2 is estimated from rank 1 (24% / 20%) × 1.70, BG's median union/single-rank ratio (range 1.52–1.82). NVML `utilization.gpu` from `runmon.csv` reads 76–99% in every phase on both fixtures and is unusable for busy fractions (it counts any kernel activity per sampling tick).

## Comparison and conclusion

No performance or quality verdict (diagnostic). Findings, with the owning issues:

1. **The BG particle loop is round-trip-bound, not GPU-bound.** About 11 D2H readbacks per particle act as syncs, there are 577 API calls per particle, the GPU is 48% busy in iterations 3–20, and the loop does not scale past `--j 6`. Two followers sharing one GPU multiply the cost of each round trip (context switches: 3.1× lower throughput in `graphbench2`) → [[H7]] (foundation), [[H8]] (allocator polling under the follower-wide lock, heap churn). CUDA graphs alone recover little (1.2×) while readbacks remain → [[I22]] after H7-S3.
2. **≈ 36% of BG wall is outside the particle loop**, mostly single-threaded double-precision volume work at 256³ in which FFT is only 15% → [[I49]] (reopened; [[T1]]'s bound excluded the M-step).
3. **TRPV5 it1 is GPU-saturated by the unbatched CC kernel** (10.4% of the run) → [[A9]].
4. **Kernel-side levers on GPU-bound phases:** native int32 shared atomics revive BP tile aggregation ([[H9]]). The existing float2 texture halves fetches for the projection consumers ([[I38]]). Both matter most on TRPV5 orders 5–6 and the final iteration, and on BG after H7.
5. **Dropped leads:** cross-particle projection sharing in local phases (m < 1 from order 5–6, [[K3]]); bound-based culling ranks below the others at v7 ([[E0]] bound).
6. **Tooling correction:** `WALL_SECONDS` of an nsys run includes report generation. With `-t cuda` the application itself ran 12–15% longer on v7 (not 2×). `nsys -d` terminates the application at the end of the window (EXIT 143 under MPI); use `-y` without `-d`, or `--kill none`.

**Limitations:** single runs per arm; one session (same-session comparisons only). Traced API durations are inflated by ≈ 12%. CUPTI kernel sums overlap across streams, so shares are indicative while unions are bounds. The multiplicity is a uniform-orientation model. FIX-RIB-30K was not re-profiled on v7.

## Addendum (2026-12-04, v9): why beta-gal iteration 2 is the longest iteration

Probe `runs/X10/it2/probe.sh` (builds/A9 = v9; stage timers and nsys on runs stopped after iterations 1/2/3 with `--auto_iter_max`, differences of consecutive runs). Iteration 2 is the first likelihood iteration, and RELION gives it a deliberately weak reference: after the CC iteration it re-applies the 50 Å `--ini_high` low-pass (`initialLowPassFilterReferences()` in `maximizationOtherParameters`, `ml_optimiser.cpp` :5351), and the CC iteration does not update the noise spectra (:5296). The posterior is broad only here: Pmax median 0.026, significant coarse samples median 237 / mean 437 per particle, against 1 (hard argmax) in it1, 8 in it3 and 3 in it4. Each significant coarse sample expands into 32 fine samples (oversampling 1) that are scored, weighted and back-projected. The CC iteration also reports Pmax = 1, which trips the "+¼ box" image-size rule (`updateImageSizeAndResolutionPointers`: `ave_Pmax > 0.1 && has_high_fsc_at_limit`), so iteration 2 runs at 76 px instead of 32 px. Per-particle stage time (both followers, thread-s) 14.3 / 93.0 / 16.9 in it1 / it2 / it3. Iteration 2 is GPU-bound: 15.5 s of kernel time over both followers, BP8 back-projection 51%, fine diff2 27%, wavg 11%; the coarse pass (where [[A2]]/[[A9]] act) is under 1%.
