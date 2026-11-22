# Implementation Backlog (bugs found, fixes requested, fixes completed + verification)

Dev repo (local git, no remote pushes): `/opt/relion-opt-tools/testbed/src/relion` (clone of `relion-src@afdd8167`). Branches: `baseline` (= afdd8167, untouched), `opt/integration` (to be created), `wp/<ID>` per work package. Worktrees under `/opt/relion-opt-tools/testbed/src/wt/`.

## Environment / tooling issues found
| id | date | issue | status | verification |
|---|---|---|---|---|
| ENV-B1 | 2026-11-21 | Pre-existing `Refine3D_benchmark` command lacks `--ctf --sym D2 --norm --scale` and sampling flags; run oscillated 21–51 Å and never converged → not a valid baseline | open (reported to user) | `Refine3D_benchmark_completed_run1/run_it0*_half1_model.star` resolutions |
| ENV-B2 | 2026-11-21 | Upstream `Benchmarking` build type adds `-DTIMING` to C++ flags only, not to nvcc flags (`cmake/BuildTypes.cmake:211-233`). `MlOptimiser` has `#ifdef TIMING` members (`ml_optimiser.h:751`), so `.cu` and `.cpp` translation units would disagree on class layout (ODR violation / possible memory corruption) and GPU-side timers would be missing | worked around: configure with `-DRELION_NVCC_FLAGS_BENCHMARKING="--default-stream per-thread -Xcompiler -fopenmp -DTIMING -DCUDA_BENCHMARK"` | `CMakeCache.txt` of `testbed/builds/baseline-bench` |
| ENV-B3 | 2026-11-21 | Make target names are `refine`, `refine_mpi`, … (not `relion_refine`) | noted in protocol | `make help` |

## Work packages
| WP | status | result |
|---|---|---|
| ENV-0 calibration | done | see `calib/peaks.json` (below) |

### ENV-0 calibration (measured 2026-11-21, `testbed/calib/peaks` 30 s per test, cuBLAS n=4096)
GPU: RTX 2000 Ada **Laptop** (sm_89, 24 SMs, 8.19 GB). SM clock during test: min 1455 / median 1830 / max 2160 MHz; max 60 °C; power median 38 W, max 46 W.

| metric | measured |
|---|---|
| SGEMM FP32 | 6.93 TFLOP/s |
| GEMM TF32 (FP32 acc) | 20.78 TFLOP/s |
| GEMM FP16 in / FP32 acc | 40.14 TFLOP/s |
| GEMM BF16 in / FP32 acc | 40.71 TFLOP/s |
| D2D bandwidth | 219 GB/s |

The FP16 tensor-core to FP32 ratio here is **5.8×**; on an H100 SXM it is ≈15× (dense spec). Report every kernel result as a % of these numbers.

| ENV-B4 | 2026-11-21 | Upstream `Benchmarking` build fails to compile: `amyloid_finder.cpp:1094-1101` uses `timer`/`TIMING_A5`, which do not exist, under `#ifdef TIMING` | fixed on branch `opt/base` (commit 251a8fca, together with ENV-B2 in `cmake/BuildTypes.cmake`). Build-only change; no effect on refine numerics | rebuild of `baseline-bench` |

**Branch policy:** `upstream-afdd8167` (tag, pristine) → `opt/base` (build-only fixes; **all baseline measurements and all WP branches start here**) → `wp/<ID>` → `opt/integration`.

### First baseline datapoints (opt/base 251a8fca, Benchmarking build, 1 run each — noise floor still pending)
`relion_refine --K 1 --iter 1`, sub1000 (1000 particles), box 256, C1, `--j 4 --pool 10`, RTX 2000 Ada Laptop. Timers come from the TIMING table.

| regime | resolution / sampling (coarse → fine)                       | E-step (s) | M-step (s) | wall (s) | E-step ms/particle |
| ------ | ----------------------------------------------------------- | ---------- | ---------- | -------- | ------------------ |
| G2     | 24.5 Å; 4 608 → 36 864 orientations, 21 → 84 translations   | 4.72       | 2.49       | 11.4     | 4.7                |
| G3     | 11.8 Å; 36 864 → 294 912 orientations, 21 → 84 translations | **30.33**  | 2.96       | 36.9     | **30.3**           |
| L4     | 7.1 Å; local (39 → 312 orientations per particle)           | 7.32       | 3.22       | 15.2     | 7.3                |
| L5     | 4.5 Å; local (39 → 312 orientations per particle)           | 13.10      | 3.45       | 20.5     | 13.1               |

Observations:
- The global order-3 search dominates, as the cost model predicted.
- The M-step is a fixed ~2.5–3.5 s per iteration, independent of particle count, and it is dominated by `RcS17_WindowReal` (2.3–2.9 s, CPU).
- In this `--K 1` classification mode, gridding is skipped (`RcS3_skipGridding`). Auto-refine (L3) must be checked separately for the 10 gridding iterations.
- Setup and I/O overhead outside the E-step and M-step is about 4 s per run.

| ENV-B5 | 2026-11-21 | `Profiling` build type fails at CMake generate with CUDA 13: `find_library(nvToolsExt)` returns NOTFOUND because NVTX3 is header-only (`src/apps/CMakeLists.txt:245`) | fixed on `opt/base` (fa609278): link the library only when found | rebuild of `baseline-prof` |

| ENV-B6 | 2026-11-21 | `Profiling` build: `-DCUDA_PROFILING` reaches only the C++ compiler, so the CTIC/CTOC NVTX ranges in `.cu` code are compiled out | fixed on `opt/base` (fa28d0b9) | profiling rebuild pending |

## P0 findings, part 1 (measured; 1000 particles, 1 iteration, RTX 2000 Ada Laptop)

**GPU utilisation at `--j 4`** (nsys, Profiling build; union of kernel intervals over the kernel span):

| regime | GPU busy | dominant kernels (share of kernel time) |
|---|---|---|
| G2 | 12 % | diff2_coarse 37 %, backproject3D 10 %, cuFFT 13 %, wavg 6 % |
| G3 | 30 % | diff2_coarse 91 % (9.86 ms per particle) |
| L4 | 12 % | diff2_coarse 34 %, backproject3D 27 %, wavg 14 % |
| L5 | 8 % | diff2_coarse 37 %, backproject3D 30 %, wavg 17 % |

Per 1000 particles: ~63 000 `cudaStreamSynchronize`, 65–72 000 `cudaEventCreate`/`Destroy` (average ~220 µs each under contention in G3), and 53–59 000 `cudaMemcpyAsync` calls.

**BUG-P0-1: thread-scaling inversion.** More host threads make the E-step **slower** (E-step timer in s; baseline-bench build, CachedAlloc ON):

| regime | j1 | j2 | j4 | j8 | j16 |
|---|---|---|---|---|---|
| G3 | **12.97** | 18.74 | 30.33 | 44.14 | 44.41 |
| L5 | **8.90** | 11.21 | 13.10 | 17.32 | 26.06 |

- The CachedAlloc=OFF Release build (`relion-5.1.1-noalloc`) shows the same pattern: L5 wall 16.3 s at j1 vs 21.2 s at j4. The custom allocator alone is not the cause.
- At j1, G3 is close to kernel-bound: 13.0 s E-step vs 9.9 s of diff2_coarse. L5 at j1 is still host-bound (8.9 s E-step vs 3.0 s of kernels).
- Consequences:
  - Every L2 baseline must state `--j`. **Default L2 setting is now `--j 1`** (fastest).
  - A new top-priority quick-win WP, **Q0 "host-path contention / thread scaling"**, takes precedence over the kernel work; diagnosis is in progress (nsys CPU sampling, j1 vs j4).
  - Kernel-level speedups will not show at the E-step level until the host path is fixed.

### BUG-P0-1 diagnosis (nsys OS-runtime trace, L5, j4 vs j1; CPU sampling is not permitted in this container)
- Host threads block on the CUDA driver's context **rwlock**. Attribution of lock waits to the enclosing CUDA runtime call (j4):

  | lock wait | inside call | total wait | waits |
  |---|---|---|---|
  | `pthread_rwlock_wrlock` | `cudaEventCreate` | **5.97 s** | 19 231 |
  | `pthread_rwlock_wrlock` | `cudaEventDestroy` | 1.69 s | 10 688 |
  | `pthread_rwlock_rdlock` | `cudaMemcpyAsync` | 1.10 s | 3 174 |
  | `pthread_rwlock_rdlock` | `cudaLaunchKernel` | 0.66 s | 2 034 |
  
  At j1 there are no rwlock waits.
- Runtime API totals at j4 for 1000 particles:

  | call | count | average | total |
  |---|---|---|---|
  | `cudaStreamSynchronize` | 63 002 | 233 µs | 14.7 s |
  | `cudaEventCreate` | 72 016 | 85 µs | 6.1 s |
  | `cudaMemcpyAsync` | 59 003 | 79 µs | 4.6 s |
  | `cudaEventDestroy` | 72 016 | 28 µs | 2.0 s |
- **Root cause (first part):** `CudaCustomAllocator::Alloc::markReadyEvent()` creates a new timing-enabled event for every deferred free (`src/acc/cuda/custom_allocator.cuh:98-103`, called from `acc_ptr.h:1308,1326` and `cuda_utils_cub.cuh:221,249,354`). Each create and destroy takes the driver write lock, which also stalls the other threads' memcpys and launches.
- **Fix Q0a** (branch `wp/Q0-event-pool`, commit b4e46964): a per-device pool of `cudaEventDisableTiming` events, recycled and never destroyed in the hot path. Building; to be measured on L5/G3 at j1/j2/j4/j8.
- **Remaining suspect, Q0b:** ~63 stream syncs per particle (the existing #8, work package Q5).

### Q0a result (event pool): **no measurable gain** (E-step in s, 1 run each; baseline-bench vs Q0-bench)
| regime | j1 base / Q0 | j2 | j4 | j8 |
|---|---|---|---|---|
| L5 | 8.90 / 9.92 | 11.21 / 10.25 | 13.10 / 12.64 | 17.32 / 16.75 |
| G3 | 12.97 / 12.91 | 18.74 / 17.97 | 30.33 / 30.22 | 44.14 / 44.08 |

- The event-create lock waits were a symptom, not the bottleneck.
- Run-to-run variance is large: L5 j4 measured 12.6, 13.1 and 18.1 s on the same configuration. The noise floor (ENV-3) is needed before any claim under ~20 %.
- With CPU time measured: L5 j1 used 12.3 s user / 4.8 s sys for 18.0 s real; j4 used 16.7 s user / 4.2 s sys for 32.8 s real. **Threads are mostly waiting, not spinning.**
- Host: Intel Core Ultra 7 165H (6 P-cores + 8 E-cores + 2 LP-E cores, 22 logical CPUs, laptop power limits). Threads may land on E-cores. CPU sampling and scheduler tracing are not permitted in this container.
- Branch `wp/Q0-event-pool` is kept (harmless; it fixes an event leak) but **not merged as a speed-up**.
- Next diagnosis step: per-thread, per-stage wall and CPU-time instrumentation inside `accDoExpectationOneParticle` (part of ENV-4), plus a test of multiple MPI ranks per GPU, the usual RELION practice.

### MPI ranks sharing the GPU (baseline-bench, `--j 1` per rank, sub1000)
| regime | single process j1 (E-step / M-step / wall, s) | mpirun -n 3, 2 followers (E / M / wall, s) | mpirun -n 5 |
|---|---|---|---|
| L5 | 8.9 / 3.1 / 15.4 | 58.3 / 16.1 / 118.7 | killed (exit 137, out of memory) |
| G3 | 13.0 / 2.4 / 18.9 | 59.3 / 14.5 / 124.6 | killed (exit 137) |

- Multiple ranks on this single 8 GB laptop GPU are much slower, and four followers exhaust memory.
- **The L2 baseline is therefore a single process with `--j 1`.**
- These host-scaling results may be specific to this laptop (hybrid P/E cores, 35–46 W GPU). Q0 conclusions must be re-validated on a workstation or server before generalising.

| ENV-B7 | 2026-11-21 | **Timing noise from concurrent CPU jobs.** With an offline NumPy agent running (load ~2.7), G3 j1 measured E = 22.4 s vs 13.0 s on a quiet host, using the same binary | mitigation: `gpu_lock.sh` now logs the load average and top CPU consumers before each run. Rule: timed L2 runs only when no CPU-heavy job is running, and reports must quote the logged load | `runs/stages/*` logs |

## ROOT CAUSE of BUG-P0-1 found: container CPU quota (environment, not RELION)
- `/sys/fs/cgroup/cpu.max` = `100000 100000`: the container may use **1 CPU of time** in total, although 22 logical CPUs are visible (`nproc`=22, affinity=22).
- `cpu.stat`: `nr_throttled 581423` of `nr_periods 608631` (95 % of scheduling periods throttled), `throttled_usec` ≈ 133 000 s cumulative.
- The thread sampler (`testbed/tools/sample_threads.py`, `/proc` wchan + state) on G3 `--j 4` showed the 4 worker threads in state R (runnable) ~75 % of the time, yet their accumulated CPU time was only ~25 % of wall. They were runnable but **not scheduled** because of the quota.
- Explains:
  - the inverse thread scaling;
  - the low GPU utilisation at j>1;
  - multi-rank MPI being slow and running out of memory;
  - the large timing noise whenever another agent runs NumPy (both share the same 1-CPU quota);
  - why builds run at user≈real time despite `make -j20`.
- **Status:** BUG-P0-1 is reclassified as ENV-B8. **Q0 is cancelled as a RELION work package** (the `wp/Q0-event-pool` branch is kept, unmerged). All j>1 and MPI measurements above are invalid as RELION characterisations.
- **Action needed (host side, user):** raise the container CPU limit, e.g. `podman update --cpus=16 <container>`, or recreate the container with `--cpus=16` or no limit. Then redo the baseline runs, the j-sweep and the noise floor.
- j1 numbers (single CPU) remain valid as a host-limited baseline, but under-represent a normal workstation.

## ENV-2 tools — done and verified (lead re-ran `testbed/tools/self_test.py`: **19/19 checks pass**)
- job019 vs job025 under D2: median angular difference 0.368° (p95 0.79°).
- Half-map FSC at 0.143: 3.884 Å, vs 3.932 Å in RELION's unmasked log.
- Timer parser matches `printTimes`.
- The `run_regime.sh` dry run works.

## Phase-M harness H0 — built, self-check passes on poses, **posterior calibration open**
(The lead re-read `phaseM/h0/out/selfcheck_report.json`.)
- Local search (order 5, 50 particles): 100 % within one step; median 0.97°.
- Global order 2 (10 particles): 90 % within 15°.
- diff2 direct vs expanded form agree to 1.5e-16.
- E_s at the true pose (median / p10 / p90): 361 / 331 / 394 nats. Global best-vs-median log-likelihood gap: median 171 nats.
- **Open issue H0-1:** the harness posteriors are far sharper than RELION's. Harness pmax median is ≈1.0 vs 0.44 for job019, with negative rank correlation. Pose agreement is fine, but **M1-BB (prune rates) and M-P depend on posterior calibration**, so this must be fixed first.
- Candidate causes:
  - an unregularised half-map used as the reference (RELION uses the tau2/FSC-regularised reference);
  - a missing `sigma2_fudge` or norm/scale correction;
  - a different sampling (job019's final HEALPix order is 6);
  - a narrow local window.
- Acceptance: the harness pmax distribution matches job019's (median within ±0.1) for the same sampling.

## 2026-11-21 22:07 — CPU limit raised by user
- `cpu.max` = `2000000 100000` (20 CPUs). ENV-B8 is resolved. All j>1 / MPI measurements are being redone (`runs/jsweep2`).
- Allocator note from the other agent: the custom-allocator bug came from #1369 (95017d25, exact-size free-block reuse) and is fixed by #1375 (5a450ba2). Both landed after the 5.1.1 tag. **`opt/base` contains both (verified with `git merge-base --is-ancestor`)**, so every testbed build uses the fixed allocator with CachedAlloc ON.
- The other agent's assets in `/opt/relion-opt-tools` are kept as an independent reference and are not modified by this project:
  - `relion-fixed`: GPU-verified Release install at afdd81;
  - `relion-build-fixed`: its build directory;
  - `relion-src`: the source checkout, the origin of the testbed clone.

## Thread sweep redone on 20 CPUs (`runs/jsweep2`; baseline-bench at opt/base 7fcce363; sub1000; 1 run each)
| regime | j1 | j2 | j4 | j8 | j12 |
|---|---|---|---|---|---|
| L5 E-step (s) | 9.63 | 6.24 | 5.42 | 5.31 | 5.28 |
| G3 E-step (s) | 16.17 | 13.68 | **12.32** | 13.11 | 13.69 |

- Scaling is normal now. **The L2 default is `--j 4`** (near-optimal; no gain beyond).
- Stage timers show that thread CPU time ≈ wall time, i.e. threads **spin** in CUDA syncs while waiting.
- **G3 is GPU-bound** at j4: 12.3 s E-step vs ≈9.9 s of `diff2_coarse` kernel time from the nsys profile. The coarse diff2 kernel is the lever for global searches (work packages A1–A3, B1, E1).
- **L5 saturates at ~5.3 s** with ~3.0 s of kernel time. Host-side per-particle work and syncs still cost ~40 %.
  - Largest stage at j1: getFourierTransformsAndCtfs, 3.9 of 8.0 s per-particle total.
  - Targets: Q6 (FFT/CTF cache), A2 (batching), Q5 (syncs).

## ENV-3 noise floor — DONE (`runs/baseline-noise`, run_regime.sh, warm-up + 3 repeats, opt/base 7fcce363, sub1000, j4, 20 CPUs)
| regime | E-step median s (IQR; values) | M-step s | wall s | max ang diff between repeats | max abs Δpmax | max abs Δloglik | min map FSC |
|---|---|---|---|---|---|---|---|
| G2 | 2.18 (0.03; 2.15, 2.18, 2.22) | 2.86 | 8.71 | 0 | 3.7e-05 | 9.3e-05 | 0.99999998 |
| G3 | 12.44 (0.07; 12.42, 12.56, 12.44) | 2.94 | 18.97 | 0 | 1.2e-04 | 4.0e-04 | 0.99999999 |
| L4 | 2.82 (0.03; 2.78, 2.82, 2.84) | 2.97 | 9.60 | 0 | 2.0e-04 | 9.8e-04 | 1.00000000 |
| L5 | 4.38 (0.01; 4.38, 4.38, 4.39) | 3.27 | 11.30 | 0 | 3.7e-04 | 0 | 1.00000000 |

- **Timing noise is ≤1.5 % IQR on a quiet host** with 20 CPUs, so differences ≥5 % are resolvable with 3 repeats.
- Repeats are pose-identical; only tiny non-determinism appears in pmax and log-likelihood (atomics ordering).
- Thresholds are in `testbed/fixtures/thresholds.json`: "exact" work packages must stay within 1.5× floor (with minimums: ang p95 0.05°, frac>1° 0.2 %, shift 0.5 Å, Δpmax 1e-3, Δloglik 0.05, map FSC ≥ 0.9999). Approximation work packages define their own looser criteria but report these metrics.
- Stage wall time summed over 4 threads (median s) — **getFourierTransformsAndCtfs is the largest host stage in local regimes**:
  - L5: FT/CTF 5.28, coarse D2 1.49, coarse weights 0.56, fine D2 0.64, fine weights 0.48, storeWSums 1.94, total 10.55;
  - G3: FT/CTF 8.63, coarse D2 17.58, coarse weights 7.73, fine 2.79 + 3.08, storeWSums 3.37, total 45.20.
- The M-step (≈2.9–3.3 s, CPU `RcS17_WindowReal`) now exceeds the E-step in G2, L4 and L5. **This raises the priority of the GPU M-step work package (#27).**

## ENV-5 L3 — started
`fixtures/L3.sh` = job019 flags (auto-refine, D2, ctf, norm, scale, healpix 2→local 4, offset 5/2), mpirun -n 3, j4, 4501 particles. Baseline running → `runs/L3/baseline` (+ GPU CSV). No CPU-heavy jobs during the run.

## ENV-B9 — container MEMORY limit 5 GiB blocks L3 (and explains earlier MPI OOM)
- The L3 baseline (`mpirun -n 3`, j4, `--preread_images`) died after 8 s: rank 2 got SIGKILL (exit 137).
- `/sys/fs/cgroup/memory.max` = 5368709120 (5 GiB); `memory.peak` = 5.37 GB; `memory.events` oom_kill = 9.
- `free` shows 30 GB on the host, but the cgroup allows 5 GiB.
- The earlier "4 followers OOM-killed" MPI result (p0_mpi n5) was this cgroup limit, not the GPU. The multi-rank slowness itself was the 1-CPU quota (ENV-B8). **The MPI-per-GPU conclusions are void.**
- Estimated need for L3, per follower:
  - pre-read stack: 4501 × 256² × 4 B ≈ 1.2 GB;
  - padded backprojector data + weights in double: ≈ 1.6 GB;
  - reference/projector and FFTW buffers: ≈ 1 GB;
  - so ≈ 4 GB per follower, 2 followers + leader ≈ 9–10 GB. Without `--preread_images`: ≈ 7–8 GB.
- **Action (user, host side):** raise the limit, e.g. `podman update --memory=24g --memory-swap=28g <container>`. L3 is postponed until then.
- L2 runs (single process, sub1000) peak well below 5 GiB and remain valid.

## H0-1 posterior calibration — PARTIAL (lead re-read `phaseM/h0/out/selfcheck_report.json`, 2026-11-22 00:33)
- **Fix:** score against the regularised `run_it020_half?_class001.mrc` instead of `_unfil`, at current_size 256, with RELION's last-iteration local sampling (order 6 + oversampling) and Gaussian angle/offset priors.
- **Median pmax: 1.0 → 0.353** (job019: 0.436; Δ 0.083 — meets the ±0.1 criterion).
- **Pose:** 98 % within one step; median 0.37°. Global order 2: 100 % within 15°, gap median 168 nats.
- **E_s (signal energy at the true pose) is now 202 nats median, previously 361.** The old value came from the unregularised map. **Use 202 for M1-BB bound estimates.**
- **Fails the rank criterion: Spearman(harness pmax, job019 pmax) = −0.05** (target ≥ 0.5). The subagent attributes this to noise. **The lead does not accept that explanation:** the harness re-scores the same images, so a faithful re-score should correlate.
- Remaining suspects:
  - the final iteration's reference differs from it020 (it021 or the joined-halves final map);
  - per-particle `rlnNormCorrection` / scale handling;
  - the translation grid and oversampling details;
  - per-particle priors that use the previous iteration's pose, not the final one.
- Open as **H0-1b**.
- **Consequence:** H0 is fit for distribution-level experiments (aggregate prune-rate and gap statistics in M1-BB, M-P) but **not yet for per-particle claims**. Any M1-BB result must be cross-checked on the GPU path (E1-proto) before a build decision.

## 2026-11-22 — memory raised to 24 GiB (swap 4 GiB); **all fixtures switched to `--pad 1` (user directive)**
- `fixtures/regimes/common.sh` and `fixtures/L3.sh` now use `--pad 1`.
- **pad-2 numbers above are superseded as baselines.** pad 1 halves the projector and backprojector size in each dimension (8× fewer voxels) and changes the numerics.
- `thresholds.json` must be regenerated from the pad-1 noise run (`runs/baseline-noise-pad1`).
- The L3 baseline with pad 1 then runs (`runs/L3/baseline_pad1`).
- L3 deviates from job019 (pad 2) in padding only. The final resolution is compared with job019's 3.93 Å; a small loss is expected.
- H0 harness: its projector assumes pad 2 → H0-2 (add pad-1 projector mode) before the M-P/M1-BB numbers are taken.

# Phase "max speed, resolution must match" (user directive 2026-11-22: any shortcut OK if final resolution matches baseline)

## L3 baseline with pad 1 (baseline-bench, opt/base 7fcce363; mpirun -n 3, j4; 4501 particles; job019 flags except pad 1)
| run | wall s | iterations | E-step sum s | RELION final unmasked res | postprocess masked FSC 0.143 (interp.) | masked FSC 0.5 | mean corrected FSC, shells 60–120 |
|---|---|---|---|---|---|---|---|
| baseline_pad1 | 601.2 | 20 | 503.9 | 3.747 | 3.0087 | 3.4951 | 0.49726 |
| S0_base_rep2 | 603.4 | 20 | 504.2 | 3.747 | 3.0103 | 3.4938 | 0.49723 |

- **Baseline is highly reproducible** (wall ±0.4 %, mean FSC ±3e-5).
- `relion_postprocess` uses the job020 mask (job021 flags); its quantised value is 3.03299 Å = shell 105, identical to job021.
- New tools: `tools/postproc.sh`, `tools/fsc_metrics.py` (interpolated crossings + mean FSC), `tools/l3_summary.py`.
- **Acceptance rule for "matches baseline":**
  - masked FSC 0.143 within 0.02 Å;
  - masked FSC 0.5 within 0.02 Å;
  - mean FSC within 0.005 (≈100× the run-to-run noise but well below a visible change).
- Time profile (s per iteration):
  - global order 2, iterations 1–8: 11–25 s each, with 5 iterations stuck at ≈9 Å;
  - order 3, iterations 9–10: 18–25 s;
  - local iterations 11–17: 15–32 s;
  - **iterations 18–20 at 0.23° sampling: 64–66 s each = 1/3 of the total**.
  - The M-step is ≈0.6 s per iteration at pad 1, so it is negligible.

## Schedule shortcut experiments (flags only)
| run | flags                                           | wall s | speedup | iterations | masked 0.143 | masked 0.5 | mean FSC | verdict                                      |
| --- | ----------------------------------------------- | ------ | ------- | ---------- | ------------ | ---------- | -------- | -------------------------------------------- |
| S1  | `--maximum_angular_sampling 1.0`                | 344.5  | 1.75×   | 16         | 3.0103       | 3.5317     | 0.48202  | **FAIL** (FSC 0.5 +0.037 Å; mean FSC −0.015) |
| S2  | S1 + `--auto_ignore_angles --auto_resol_angles` | 287.5  | 2.09×   | 12         | 3.0180       | 3.5363     | 0.47889  | **FAIL**                                     |

- Stopping at 0.94° sampling costs measurable high-resolution signal. The finest sampling helps even though the 0.143 resolution hardly moves.
- Next: cap at 0.47° (S3, S4), and D1 subsets (`wp/D1-subsets` 1b0ad7e4, `--auto_subset_frac`; leader and followers agree via a healpix-order broadcast).
| S3 | `--maximum_angular_sampling 0.5` | 401.3 | 1.50× | 18 | 3.0196 | 3.4889 | 0.49934 | **PASS** |
| S4 | S3 + `--auto_ignore_angles --auto_resol_angles` | 341.1 | 1.76× | 13 | 3.0301 | 3.5006 | 0.49656 | borderline (0.143 +0.021 Å) → rejected |
| S5 | S3 + `--auto_resol_angles` | 375.7 | **1.60×** | 16 | 3.0170 | 3.4862 | 0.49976 | **PASS (current best)** |
| D1a | S4 + subsets 30 % (min 1000 per half) | 273.2 | 2.20× | 13 | 3.0198 | 3.5283 | 0.48107 | FAIL: premature local convergence from `--auto_ignore_angles` |
| D1b | S3 + subsets 30 % | 478.4 | 1.26× | 31 | 3.0330 | 3.4905 | 0.50099 | slower: stuck in the global phase |
| D1c | S5 + subsets 30 % | 480.8 | 1.25× | 31 | 3.0339 | 3.4904 | 0.50055 | slower, same cause |

- **Key insight (D1b/D1c):** with random subsets, the "changes in hidden variables" convergence statistic compares each particle with a pose from many iterations ago. It never settles, so the global phase stalls for 12–20 iterations.
- **Fix: D1 v2** (`wp/D1-subsets`) ignores that criterion only during the subset global phase. Local-phase criteria are unchanged, because `--auto_ignore_angles` in the local phase caused D1a's quality loss.
- Masked 0.143 crossings are noisy at the ±0.01 Å level near 3.0 Å. FSC 0.5 and mean FSC are the more sensitive discriminators.
| D1d | S5 + subsets 30 % (v2: ignore hidden-variable changes in the subset phase) | 436.0 | 1.38× | 20 | 3.0195 | 3.5444 | 0.47899 | FAIL: particles that were never or rarely posed under a good reference enter local searches with bad poses |
| D1e | S5 + subsets 15 % (v2) | 387.4 | 1.55× | 23 | 3.1686 | 3.7398 | 0.42173 | FAIL (same cause, stronger) |
| D1f | S5 + subsets 30 % (v3: all particles at the last exhaustive order, a catch-up pass) | 454.8 | 1.32× | 19 | 3.0081 | 3.4866 | **0.50097** | PASS but slower: the schedule stretches |

**D1 verdict for this dataset:** subsets save only the order-2 iterations (≈30 s) and disturb the convergence schedule.
- A catch-up pass of all particles under a good reference is **mandatory**: without it, quality drops to 3.17 Å.
- With 4501 particles, the 1000-per-half minimum is already 44 % of the data. D1 is expected to pay off only for large datasets (≥50 k). It is parked as "correct but not beneficial here".

## Runtime and environment wins (S5 flags)
| run | build | layout | wall s | vs baseline | masked 0.143 | 0.5 | mean FSC |
|---|---|---|---|---|---|---|---|
| T1 | baseline-bench | n3, j8 | 374.0 | 1.61× | 3.0170 | 3.4869 | 0.49970 |
| T2 | INT (= opt/base + Q0 event pool + D1 off) | n3, j8 | 357.4 | 1.68× | 3.0164 | 3.4863 | 0.49972 |
| **T3** | INT + **CUDA MPS daemon** | n3, j8 | **266.4** | **2.26×** | 3.0164 | 3.4862 | 0.49981 |

- **Q0 re-evaluated under 20 CPUs:** L2 L5 E-step j4 3.19 → 2.90 s, j8 2.75 → 2.39 s, j12–16 ≈2.25 s. The earlier "no gain" verdict was an artefact of the 1-CPU quota. Q0 is now merged into `opt/integration`.
- **MPS:** two follower processes share one GPU. Without MPS their contexts time-slice. With MPS, kernels overlap, saving 25 % on every iteration (global and local). This is an operational change, no code.
- L2 L5 nsys (pad 1, j4): GPU busy 26 %; kernels 1.42 ms per particle vs 3.2 ms wall; per particle 63 syncs, 59 memcpy, 72 events. The local phase is latency-bound, so Q5 (sync/copy removal) is next; a subagent is writing the line-level inventory.

## Rank layout with MPS (INT build, S5 flags)
| run | layout | wall s | vs baseline 601 s | masked 0.143 | 0.5 | mean FSC |
|---|---|---|---|---|---|---|
| T4 | n5 (4 followers) j4, preread, MPS | **199.9** | **3.01×** | 3.0135 | 3.4893 | 0.50047 |
| T5 | n7 (6 followers) j3, no preread, MPS | 192.7 | 3.12× | 3.0126 | 3.4883 | 0.50000 |

- GPU utilisation ≈85 % at n5 with MPS, so further rank scaling gives little; the GPU is now the bottleneck.
- Host RAM peak ≈19 GB at n5 with preread.
- `gpu_lock.sh` now ignores `nvidia-cuda-mps-server`. `tools/mps.sh start|stop` manages the daemon.

## Kernel share in the L3 workload (nsys per follower, T4 config, 3 of 4 followers)
`diff2_coarse` 45 %, `backproject3D` 25 %, `wavg` 13 %, memcpy 11 %, `diff2_fine` 6 %, `diff2_CC_coarse` 1.4 %.

L2 per particle, j8: G3 coarse 5.62 ms (GPU-bound); L5 coarse 0.76 + BP 0.63 + wavg 0.31 ms; L4 coarse 0.40 + BP 0.31 + wavg 0.155 ms.

Per-iteration non-loop overhead (follower timers, T4):
- expectationSetup ≈0.57 s;
- calculateExpectedAngularErrors ≈0.86 s (serial over 100 particles);
- M-step ≈0.8 s;
- writing ≈0.2 s;
- in total ≈2.4 s per iteration, about 40 s per run.

Iteration 2 (after the CC iteration) has very broad posteriors: median 237 significant samples, max 6653, vs ≤20 later. It costs 17–24 s.

## Work in flight
- **K1** (subagent): `diff2_coarse` kernel → `wp/K1-diff2coarse`.
- **K2** (subagent): `backproject3D` + `wavg` → `wp/K2-bp-wavg`.
- **Q5 inventory** (subagent): sync/copy removal plan → `reports/Q5-sync-inventory.md`.
- **H1** (lead, `wp/H1-acc-omp` c5ef9043): OpenMP-parallel `calculateExpectedAngularErrors`, deterministic through a thread-private glibc `random_r` replica. Not yet built.
- **T7** (lead): `--maxsig 100` shortcut for iteration 2's broad posteriors.
- New `fixtures/thresholds_pad1.json`: pad-1 noise floor; repeats are pose-identical, map FSC 1.0.

## Q5 inventory — DONE (`testbed/reports/Q5-sync-inventory.md`, 668 lines; code reading only)
- The code-derived counts match the nsys counts: 63 syncs, 59 memcpy, ~70 events, 8 host-returning cub reductions per particle.
- Causes:
  - all host buffers are pageable, so every D2H copy blocks;
  - kernels run on two unordered streams (`cudaStreamPerThread` and `classStreams`), so hand-overs need pairs of host syncs;
  - 79 shared-allocator calls per particle;
  - the Fourier image makes a GPU→host→GPU round trip three times.
- Top 10 bitwise-safe changes would take a particle from 63/33/24/70 (syncs / H2D / D2H / events) to 5/6/7/0. **Estimates only; must be measured.**
- Side findings:
  - uninitialised `my_significant_weight` (`acc_ml_optimiser_impl.h` 1994/2540);
  - `powerClass` ignores its stream argument;
  - the image is copied by value three times;
  - an unsynced host read in the helical + noise-mask path, which breaks once buffers are pinned.
- Implementation dispatched as **Q5** (subagent, `wp/Q5-syncs`, build `Q5-bench`).

## Q5 implementation (subagent; `wp/Q5-syncs` aa1667db; report `testbed/reports/Q5-implementation.md`)
- Done:
  - Q5-1: 25 same-stream syncs removed; `powerClass` now honours its stream.
  - Q5-2: 8 cross-stream sync pairs replaced by an event fork/join.
  - Q5-4: reduction scalars kept on the device.
  - Q5-6a: dead D2H copy removed.
- Not done: Q5-3 pinned buffers, Q5-5, Q5-6b–f, Q5-8, Q5-9.
- nsys, L5 per particle: syncs 63 → **17**; memcpy 61 → 55; D2H 24 → 19; events 72 → 80.
- E-step at j8: L4 **+5.0 %**, L5 +1.3 %, G3 +1.3 % (no regression); j4 within noise.
- Correctness (subagent report): poses and shifts identical in all four regimes; pmax and log-likelihood within the noise floor.
- **Verdict:** small gain, as expected once MPS and multiple ranks hide latency. Merged into `opt/int2`.

## Rate-limit incident (13:00)
K1 and K2 subagents stopped on HTTP 429.
- K2 had committed d21609cc (pixel-tiled BP and wavg kernels behind `RELION_BP_IMPL` / `RELION_WAVG_IMPL`).
- K1 had uncommitted `diff2_coarse_tiled.cuh`.
- Both resumed with `continue`.

## opt/int2 = opt/integration + Q5 + H1 (building `INT2-bench`)

## K2 BP + wavg kernels — DONE, verified, merged into opt/int2 (`wp/K2-bp-wavg` d21609cc; report `testbed/reports/K2-bp-wavg.md`)
- **Root cause:** one block per fine orientation looping over all pixels gives only 8–48 blocks for 24 SMs. The new kernels tile pixels into 384–856 blocks with the same per-pixel arithmetic; only the order of the atomic adds differs.
- Kernel time per particle (nsys):

  | regime | BP before → after (µs) | BP speedup | wavg before → after (µs) | wavg speedup |
  |---|---|---|---|---|
  | L5 | 659 → 29 | 22.6× | 338 → 7.7 | 43.9× |
  | L4 | 325 → 17 | 18.8× | 162 → 5.4 | 29.9× |
  | G3 | 248 → 20 | 12.6× | 138 → 8.6 | 16.1× |

- E-step, j8, 10 repeats: L5 **−13.8 %**, L4 −9.5 %, G3 unchanged.
- Correctness gate passes: angle and shift diff 0; map FSC ≥ 0.9999999939.
- **Lead re-check:** L5 under load 7, INT 2.976 s → K2 2.500 s (−16 %). Angle and shift diff 0, Δpmax 2.7e-4, map FSC 0.9999999993.
- `RELION_BP_IMPL=orig` / `RELION_WAVG_IMPL=orig` restore the original kernels.
- The original kernels are still used for subtomograms, SGD, 2D BP, and launches with more than 65535 orientations or more than 4000 translations.
- In L3, BP + wavg was 38 % of GPU kernel time, so the gain should be larger at L3 (GPU-bound with MPS) than at L2.

## U1: L3 on opt/int2 (Q0 + Q5 + H1 + K2) at n5 j4, MPS, S5 flags + `--maxsig 100`
- **181.4 s = 3.31× vs 601 s**, 16 iterations.
- masked 0.143 3.0199, 0.5 3.4883, mean FSC 0.50001 → **PASS**.
- Caveat: the K1 subagent was profiling at the same time (load 6, nsys on the GPU), so a quiet re-time is pending.
- Iteration 2: 16.8 → 5.2 s (maxsig). Local iterations 14–16 barely changed (14.9 → 14.8 s): under MPS with 4 ranks the local phase is not limited by BP/wavg any more. The remaining costs are the coarse diff2, host prep (`getFourierTransformsAndCtfs`) and contention from the concurrent GPU job. To be re-measured when quiet.

## K1 diff2_coarse — DONE, verified, merged into opt/int2 (`wp/K1-diff2coarse` 1b74b07d; report `testbed/reports/K1-diff2coarse.md`)
- **The G3 bottleneck was texture projection** (≈5.2 of 6 ms), not sincosf or thread mapping. Local searches went through the slow one-orientation-per-block fallback.
- New kernel:
  - the 21 translated, weighted images are precomputed per particle;
  - each thread computes a 3×7 register tile of orientations × translations;
  - 48-orientation blocks with pixel splitting;
  - pipelined texture fetches;
  - a float2 model texture (one extra 8 B/voxel copy);
  - rounding order identical to the original kernel.
- Kernel time per particle: G3 5.85 → 3.65 ms (1.60×); L5 0.88 → 0.099 (8.9×); L4 6.5×; G2 1.42×.
- E-step: G3 1.52×, L5 1.14×, L4 1.09×, G2 unchanged (host-bound).
- Captured diff2 values: max relative deviation ~1e-6; compare_runs within the exact thresholds in all four regimes.
- **Lead re-check (quiet host):** G3 7.974 → 5.328 s; angle and shift diff 0; Δpmax 6e-5; map FSC 0.99999999386.
- `RELION_D2C_IMPL=0` restores the original kernel; `=2` selects the expanded form (slower, not recommended).
- Untested: K > 1 classes, pad 2, helical/tomo.
- Remaining headroom: G3 at 18.8 G projections/s vs a ~31 G/s ceiling.

## U2/U3: L3 on opt/int2 (+K1) — quiet host
| run | layout | wall s | speedup | masked 0.143 | 0.5 | mean FSC |
|---|---|---|---|---|---|---|
| U2 r1 | n5 j4 MPS, S5 + maxsig 100 | **167.1** | **3.60×** | 3.0113 | 3.4879 | 0.50045 |
| U2 r2 | same | 167.6 | 3.59× | 3.0124 | 3.4877 | 0.50026 |
| U3 | n7 j3 MPS | **161.6** | **3.72×** | 3.0104 | 3.4897 | 0.49988 |

All PASS; U2 is reproducible within 0.3 %.

Per-iteration E (U2 r1):
- order 2: 3.8–5 s;
- order 3: 6.1 / 13.2 / 13.2 s;
- local: 4.7–8.4 s, then **13.6–14.0 s at 0.47°**.

Stage timers on L3 (per follower, under nsys): **getFourierTransformsAndCtfs = 55 % of particle-thread wall time** (14.4 ms wall / 6.4 ms CPU per particle). It is now the dominant cost. Next: Q6 (cross-iteration particle FT/CTF cache) after a named-timer breakdown (`diag/named-timers` branch, `DIAG-bench` build).

## Named-timer breakdown (DIAG build, L2 L5, j8, 1000 particles; thread-summed wall)
- getFourierTransformsAndCtfs: 6.29 s total, of which **nonZeroProb = 4.04 s** (CPU 4.03 s, ≈4 ms per particle).
  - That is `HealpixSampling::selectOrientationsWithNonZeroPriorProbability`.
  - For every particle it loops over ALL HEALPix directions (order 5 = 12 288) with heap-allocating `Matrix1D`/`Matrix2D` temporaries for each direction and symmetry operator, then calls `ACOSD`.
  - Cost grows 4× per HEALPix order, which explains the slow late iterations at order 6.
- Other stages: CTFRead2D 0.37 s, TranslateAndNormCorrect 0.36 s, preread copy 0.33 s, storeWeightedSums 1.13 s.

## H2 (lead, `wp/H2-nonzeroprior` 714672e9, on opt/int2)
- Fast path for the common case (3D, rot+tilt prior, no symmetry relaxation, no tilt-from-90 prior, no bimodal psi).
- Direction vectors and their symmetry mates are precomputed once per sampling. The cache is validated by memcmp of the angle arrays and is thread-safe.
- Uses the same `Matrix1D` ops and `dotProduct` order, so the arithmetic is identical. `ACOSD` is evaluated only above a conservative cos(cutoff) pre-filter.
- `RELION_H2_OFF=1` restores the generic loop. Building `H2-bench`; A/B on L5 with a bitwise data.star check.
- **H2 result (L2 L5, j8, 2 reps each):**

  | variant | E-step s |
  |---|---|
  | INT2 | 1.627 / 1.625 |
  | **H2** | **1.186 / 1.189 (−27 %)** |
  | H2 with `RELION_H2_OFF=1` | 1.598 / 1.601 |

  - Poses and shifts identical; nr-significant ratio exactly 1; Δpmax 2.4e-4 (the same as the GPU-atomics noise between two INT2 runs).
  - Merged into opt/int2. L3 re-time running (V1 n5, V2 n7, V3 n5 repeat).
- Note: L2 L5 E-step is now 1.19 s at j8 vs 3.41 s for the pad-1 baseline at j4 (2.9×).

## V: L3 on opt/int2 + H2 (quiet host; n5 j4 MPS; S5 + maxsig 100)
| run | layout | wall s | speedup | masked 0.143 | 0.5 | mean FSC |
|---|---|---|---|---|---|---|
| V1 | n5 j4 | **137.0** | **4.39×** | 3.0184 | 3.4875 | 0.50055 |
| V3 | n5 j4, repeat | 137.1 | 4.38× | 3.0186 | 3.4865 | 0.50074 |
| V2 | n7 j3 | 137.0 | 4.39× | 3.0178 | 3.4885 | 0.49982 |

All PASS; reproducible to 0.1 s.

**E-loop time: 504 s (baseline) → 99.8 s (5.05×).**

Time budget of V1 (137 s):
- startup 6.2 s;
- 16 iterations: particle loop 78.1, expectation setup 7.0, accuracy estimate + sampling 8.5, M-step 12.1, write 2.8, combine 1.5;
- final iteration 14.1 s.

Global order-3 iterations (it8–9): 13.2 s each, GPU-bound coarse. Local iterations at 0.47°: 6.9–7.3 s each (were 14 s before H2).

Fixed per-iteration overhead ≈2.4 s × 16 ≈ 38 s is now **28 %** of the run. It does not scale with particle count, so larger datasets would see a bigger end-to-end speedup.

| run | flags | wall s | masked 0.143 | 0.5 | mean FSC | verdict |
|---|---|---|---|---|---|---|
| W1 | V1 + `--auto_local_healpix_order 3` | 126.3 (4.76×) | 3.0274 | 3.4917 | 0.49467 | passes the rule, but mean FSC −0.003 vs baseline and −0.006 vs V1 → **not adopted as default** ("aggressive" profile only) |

M1 (opt/int2 2ed4451d): env `RELION_MSTEP_THREADS=N` sets FFTW threads during the M-step. Testing at N=16 (X1).

## F1 multithreaded FFTW (`wp/F1-fftw-threads` 089f5a5a): **no gain → not merged**
- X2 (F1 build, n5 j4 MPS, S5 + maxsig): 138.3 s vs V1 137.0 s; quality PASS (3.0192 / 3.4890 / 0.49973).
- Per-run sums, X2 vs V1: expectation setup 7.0 vs 7.0 s; accuracy 8.8 vs 8.5 s; M-step 12.5 vs 12.1 s.
- **The fixed per-iteration overhead is not FFT-bound.** The load was 12 because the K1b subagent was building, so this is a small caveat.
- M1 (env thread override) was reverted earlier: the default build links single-threaded FFTW, so the hooks are MKL-only.

## K1b projection library (subagent, `wp/K1b-projlib` a2873e4d; report `reports/K1b-projlib.md`): **not merged**
- G3 kernel 3.40 → 3.00 ms (FP32, bit-identical) / 2.70 ms (FP16). E-step 1.09× (FP32) / 1.18× (FP16).
- FP16 flipped 1 of 1000 particles by about 180° → rejected.
- Full L3 with FP32: 136.9 s vs 137.0 s → **no end-to-end gain**. The kernel now hits its FMA/shared-memory floor, and order-3 global iterations are only ~2 of 16 iterations.
- Kept as an option for global-search-heavy jobs (3D classification, order ≥ 3).
- Note: the subagent's claim that "L3 never reaches order 3" is wrong (iterations 7–9 are coarse order 3). The no-gain conclusion holds anyway, given the small G3 gain.

## 2026-11-22 15:19 — GPU performance counters enabled (user set NVreg_RestrictProfilingToAdminUsers=0 and rebooted)
- `ncu` works in the container: driver 595.99.02; `cpu.max` 20 CPUs and `memory.max` 24 GiB intact after the reboot. `/proc/driver/nvidia/params` is not visible inside the container.
- First counter read, K1 `diff2_coarse_v3_kernel<3,7,16,3,3,8,0>` on G3 (grid 768×384 threads):

  | metric | value |
  |---|---|
  | duration | 4.37 ms (ncu locks clocks to base: SM 1.45 GHz) |
  | Compute (SM) | 58.6 % |
  | L1/TEX | 44.9 % |
  | L2 | 22.6 % |
  | DRAM | 0.5 % |

- Reading: neither compute- nor memory-saturated → latency or issue-bound. A full ncu section set (warp state, occupancy, instruction mix) is the next step for K1/K2.
- Report: `runs/prof/ncu_G3_test.ncu-rep`.
