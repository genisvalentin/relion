---
type: "experiment"
id: "EXP-H8-S3"
title: "H8-S3 per-thread device reservation 200 -> 32 MB and H11-S1 sleeping leader: --j 16 on FIX-BG-L3 93.8 -> 79-80 s (A2 batched again), j8 unchanged 78.5 s; blocking host waits slow the local loop"
issues: ["[[H8]]", "[[H11]]"]
kind: "comparison"
test_layer: "L3"
fixture_id: "FIX-BG-L3"
policy_id: "POL-GATES"
execution_state: "complete"
quality_verdict: "pass"
performance_verdict: "gain"
provenance: "measured"
paired_n: 2
wall_delta_pct: 0.0
source_shas: ["4c5b31a9fe6ada1e8f84965efcf0d8e939522414", "2175abc87963368c056a79ad91588df866ae16e0", "e89f90da45c7d15cd420d02a34c5aeba9c09c186", "7bbd5967f4d0563c35a9478b3f28e671148325e5", "dc88d060402a71668e2613ec227a36d58f4b5a86", "b292aa22d2390826bf849f646621bb560acf9415"]
harness_shas: []
artifact_paths: ["runs/H8S2/js.out", "runs/H8S3/chain4.sh", "runs/H8S3/chain4.out", "runs/H8S3/probe.out", "runs/H11/chain5.sh", "runs/H11/chain5.out", "runs/H11/js.out", "runs/H11/chain6.sh", "runs/H11/chain6.out", "runs/H11/chain7.sh", "runs/H11/l2.out", "runs/H11/chain8.sh", "runs/H11/chain8.out", "runs/H11/ab8.out", "runs/H12/census.out", "runs/H12/census200.out", "runs/H12/census1g.out"]
---

# H8-S3 per-thread device reservation and H11-S1 sleeping leader

**Issues:** [[H8]] (S3), [[H11]] (S1). Branch `wp/H11` (worktree `src/wt/H11`) = `wp/H8-s3` (worktree `src/wt/H8S3`) + H11-S1, both on `opt/int8` @ `b292aa22`. Build `builds/H11` @ `e89f90da`.

## Why --j 16 was 20% slower than --j 8 on opt/int8

Same session, `builds/INT8` (`runs/H8S2/js.out`): j8 78.4 / 78.0 s, j12 83.1 s, j16 94.4 / 93.7 s. At j16 iteration 1 took 4.7 s instead of 1.3 s and the global iterations 30.2 s instead of 18.1 s: `A2_STATS particles_batched=0`, every projection-matrix allocation failed (`allocator 760 MB, keep-free 1074 MB`), and the CC and global coarse passes ran the production kernels.

The pool set-up (`ml_optimiser_mpi.cpp`, same code in `ml_optimiser.cpp`) keeps `GPU_THREAD_MEMORY_OVERHEAD_MB` (200, described upstream as the amount "each process occupies") free outside the pool **per worker thread**: 3.2 GB of the 8 GB card for two followers at j8, 6.4 GB at j16.

## Measurement (RELION_H8_MEMPROBE=1, `runs/H8S3/probe.out`)

Free device memory after both followers allocated their pools, and memory used outside the pools during the particle loop (both followers together, global iterations; samples after the other follower's teardown discarded):

| --j | Pool per follower | Free after set-up | Used outside the pools during the loop |
|---|---|---|---|
| 8 | 2.2 GB | 3.05 GB | 128 MB (≈ 8 MB per thread) |
| 16 | 0.67-0.72 GB | 6.1 GB | 260 MB (≈ 8 MB per thread) |

## Changes

- **H8-S3:** reserve 32 MB per worker thread (floor 256 MB per process) outside the pool; `RELION_GPU_THREAD_OVERHEAD_MB` overrides (200 = upstream, no floor). The HIP build keeps the upstream rule.
- **H11-S1:** the leader polls for job requests with `MPI_Test` and 100 us sleeps instead of a busy-polling blocking `MPI_Recv` (about 10 job requests per follower and iteration at j8); `RELION_H11_LEADER_SLEEP=0` restores it.

## Same-session --j scan (`runs/H11/js.out`, all on AC)

`base8` = same binary with `RELION_GPU_THREAD_OVERHEAD_MB=200 RELION_H11_LEADER_SLEEP=0` (today's head behaviour). `s` = CUDA default host wait (spin), `b` = `RELION_H7_SCHED=block`.

| Arm | Wall (s) | it1 | it2 | Global it3-10 | Local it11-20 | CPUs used | Throttled (s) |
|---|---|---|---|---|---|---|---|
| base8 | 78.5 | 1.30 | 12.14 | 18.04 | 30.43 | 9.88 | 0.58 |
| cand-s8 | 78.5 | 1.31 | 12.11 | 17.81 | 30.49 | 9.20 | 0.20 |
| cand-b16 | 79.2 | 1.24 | 12.11 | 17.69 | 31.15 | 5.67 | 0.10 |
| cand-s16 | 80.4 | 1.36 | 13.10 | 18.90 | 30.42 | 12.47 | 15.95 |
| cand-b12 | 79.6 | 1.33 | 12.11 | 17.63 | 31.55 | 5.07 | 0.00 |
| cand-s12 | 78.9 | 1.35 | 12.60 | 18.25 | 30.03 | 11.23 | 12.22 |
| cand-b8 | 82.1 | 1.46 | 12.06 | 18.49 | 32.70 | 4.25 | 0.00 |
| base8-2 | 78.4 | 1.34 | 12.04 | 17.93 | 30.40 | 9.89 | 0.87 |

- **j16: 93.8 s (INT8, same day) → 80.4 s spin / 79.2 s block**; A2 batches every global particle again at j12 and j16 (`particles_batched` = 22,220 / 22,790 per follower, no fallbacks).
- **j8 unchanged** (78.5 vs 78.5 / 78.4 s); the sleeping leader saves 0.7 CPU (9.88 → 9.20).
- **No --j beats j8 on this host.** Spin at j12/j16 hits the 16-CPU container quota (12-16 s throttled; it2 +0.5-1.0 s). Blocking waits remove the throttling and give the best global iterations (17.6-17.7 s), but every synchronisation pays a wake-up: local iterations +0.7 to +2.2 s. The local loop of the active follower is GPU-bound ([[EXP-H7-S9]]), so more threads add little there (s12 30.03 vs s8 30.49 s). A per-phase policy (block in global, spin in local, j12) would save ≈ 0.6 s; not pursued.
- FSC gates pass (one-sided and strict) for every arm against the session base and the pinned v1 baseline.

## Where the j8 run spends its time (`runs/H11/chain6.out`, RELION_MSTEP_TIMERS=1, rank 1)

Wall 78.5 s: start-up before `iterate()` ≈ 4.2 s (`initialise` 3.5 s); particle loops 44.6 s (rank 1) + 14.9 s waiting for the other follower's local turns; E-step set-up 2.7 s (reference build `computeFourierTransformMap` 2.3 s); GPU bundle set-up 0.75 s; teardown 0.5 s; maximisation 3.8 s (I49 GPU chain 2.65 s); symmetrisation 1.5 s; FSC 1.4 s; writes 0.9 s; solvent flattening 0.6 s; other M-step parameters 0.6 s.

## Revision: 1 GB floor (`wp/H8-s3` @ `2175abc8`, `opt/int9` @ `4c5b31a9`)

- **The 256 MB floor was too tight under a profiler.** An `nsys -t cuda` trace of follower 1 (`runs/H12/census.out`) segfaulted at the end of iteration 2 inside `cudaEventRecord` (address 0x11), called from `deferFree` in `~MlOptimiserCuda`. The same binary with `RELION_GPU_THREAD_OVERHEAD_MB=200` traced all 21 iterations (`census200.out`). CUPTI's device buffers grow after the pool is sized; once the reserve was used up, `cudaEventCreateWithFlags` in the ready-event pool failed unchecked (`DEBUG_HANDLE_ERROR`) and returned an uninitialised handle.
- **Fix:** floor 1 GB per process (32 MB per thread above j32), and event creation is checked in every build (`HANDLE_ERROR`), so an exhausted device now stops with a CUDA error message instead of a segfault. With the 1 GB floor the nsys trace completes (`census1g.out`).
- **L2 parity** (`runs/H11/l2.out`, same binary, upstream reservation + blocking leader vs defaults): L5, G3, RE2 poses identical.
- **Same-session A/B with the 1 GB floor** (`runs/H11/ab8.out`):

| Arm | Wall (s) | it1 | it2 | Global it3-10 | Local it11-20 | CPUs used | Throttled (s) |
|---|---|---|---|---|---|---|---|
| base8 (upstream reservation, blocking leader) | 79.4 | 1.30 | 11.86 | 18.14 | 31.00 | 9.93 | 0.70 |
| cand8 | 79.6 | 1.35 | 12.09 | 18.10 | 30.84 | 9.37 | 0.35 |
| cand16 | 80.2 | 1.38 | 12.72 | 19.00 | 30.34 | 12.64 | 17.73 |
| cand12 | 79.6 | 1.34 | 12.49 | 18.69 | 30.21 | 11.34 | 13.80 |
| cand8-2 | 79.0 | 1.32 | 12.03 | 17.96 | 30.71 | 9.34 | 0.10 |
| base8-2 | 79.4 | 1.31 | 12.02 | 18.06 | 31.00 | 10.12 | 0.68 |

  j8 neutral (79.3 vs 79.4 s), j12/j16 batch every global particle (79.6 / 80.2 s instead of 83-94 s on `opt/int8`). Gates pass against the session base and the pinned v1 baseline.
- **Decision:** `wp/H11` (H8-S3 + H11-S1) becomes integration candidate `opt/int9` @ `4c5b31a9`.
