---
type: "experiment"
id: "EXP-H7-S8"
title: "H7-S8 lockstep particle groups and batched fine diff2 at --j 8: slower (+4.6 s local); stop"
issues: ["[[H7]]"]
kind: "comparison"
test_layer: "L3"
fixture_id: "FIX-BG-L3"
policy_id: "POL-GATES"
execution_state: "complete"
quality_verdict: "pass"
performance_verdict: "loss"
provenance: "measured"
source_shas: ["9b12e23446366ed91ca748cfbb1ac8cb5e667d45", "d4cc5efd026444db64398b1e787825e6b87c4294", "fa07d6790f96b3328d501b232f362394f1c63d71", "811cda6b7d49edaacdc4242b83ef69b507b1f96e"]
harness_shas: []
artifact_paths: ["runs/H7/s8/coll.out", "runs/H7/s8/s2c.out", "runs/H7/s8/cdmc.out", "runs/H7/s8/blk.out", "runs/H7/s8/l2.sh", "runs/H7/s8/resid.py", "runs/H7/s8/busy.py", "runs/H7/s8/ctxsw8_an.out", "runs/H7/s7/jscale.sh"]
---

# H7-S8: lockstep particle groups at `--j 8`

**Summary.**

- **Lockstep groups are slower.** B = 8 particles per worker as stackful fibers on the worker's stream, one synchronisation per round for the whole group: FIX-BG-L3 local it11–20 **+4.6 s** (41.0 / 40.6 s vs 36.1 / 36.1 s), wall +5.2 s. This holds after removing every overhead the census found (below). The S8-1 gate (a loss above 2% stops the slice) fails.
- **Batching the fine diff2 kernel changes nothing.** One launch for all members (7.7–8 per launch, bitwise identical to the per-member kernel in check mode) vs per-member launches inside the same groups: local 41.05 / 41.02 s vs 40.87 / 40.91 s. Concurrent worker streams already fill the SMs that a 24-block launch leaves idle, so the underfill premise of S8-2 does not hold at j8.
- **Holding each round until all fibers have queued (stream gate) is much slower:** local +39 s.
- **The per-thread cuFFT plan cache is exact and saves ≈ 0.5 s** (2 pairs; 88.9 / 89.0 vs 89.2 / 89.7 s). It came out of the S8 census (per-instance plan creation loads cuFFT modules) and helps the base path too.
- **Wait policy and depth:** blocking waits cost 2 s at j8 (91.6 / 91.6 s); at j12 / j16 they are slower still (99.6 / 99.7 and 105.5 / 106.3 s), but there the global iterations carry the loss (31 / 34 s vs 21.5 s) while the local iterations stay at 36.6 s. The cause is a configuration bug found in [[EXP-H10-S1]]: above j8 the A2 per-thread cuBLAS workspace fails its 1 GB keep-free admission and those threads fall back to the production coarse kernel. `CUDA_DEVICE_MAX_CONNECTIONS` 1/2/4 is not better than the default 8.
- **Decision:** S8 stops. `wp/H7-s8` stays unmerged (opt-in `RELION_H7_LOCKSTEP`, default off). The plan cache is carried to the next slice as an exact candidate. Next: [[H10]] GPU turns (the two followers' particle loops take turns on the shared GPU), then the serial phases.

## Setup

- FIX-BG-L3 at `--j 8`, same-binary arms in one session each, laptop host on AC, container capped at 16 CPUs; FSC gates against the session base and the pinned v1 baseline ([[POL-GATES]]), all pass.
- Builds `builds/H7S8` from `wp/H7-s8` (base `wp/H7-s7` @ `3da17a82`): slice 1 `9b12e234`, slice 2a `d4cc5efd` (collective sites, fine diff2), slice 2b `fa07d679` (pinned host-to-device staging, synchronisations as group rounds, optional gate), slice 2c `811cda6b` (plan cache, pinned and stack pools, continuous refill).
- L2 L5 (local regime): poses identical to the per-particle path in every slice; the other columns differ at the run-to-run floor (L5 floor: 79 particles differ in `rlnMaxValueProbDistribution` between two identical base runs).

## Design as built

- **Groups.** In local-search iterations each worker runs B = 8 fibers (`ucontext`, 1 MB+ stacks), each with its own `MlOptimiserCuda` instance, all submitting to the worker's per-thread stream. Blocking points park: stream and event synchronisations become one synchronisation per round, D2H copies go to per-fiber pinned slots and complete after the round.
- **Collective site (S8-2, site 1).** `cuda_kernel_diff2_fine_pre_batch` runs every member's jobs with the per-block body of the per-particle kernel (`diff2_fine_pre_block`) in one launch; `RELION_H7_COLLECTIVE=2` recomputes every member with the per-particle kernel and aborts on any bit difference (0 differences in 512+ checked members).
- **Census (full run, per follower):** 24,442 particles in 88 groups; 1.98 rounds per particle in waves, 2.57 with continuous refill; 15.8–19.8 parks per particle; 0.13 collectives per particle with 7.7–8 members.

## Results

| Session / arm (ABBA) | Wall s | Local s | Notes |
|---|---|---|---|
| `coll`: base | 89.6 / 89.5 | 36.39 / 36.34 | |
| `coll`: lockstep 8, batched fine diff2 | 94.6 / 94.4 | 41.05 / 41.02 | slice 2a |
| `coll`: lockstep 8, per-member fine diff2 | 94.6 / 94.5 | 40.87 / 40.91 | `RELION_H7_COLLECTIVE=0` |
| `s2c`: base (plan cache on) | 88.9 / 89.0 | 36.14 / 36.13 | slice 2c |
| `s2c`: base, plan cache off | 89.2 / 89.7 | 36.33 / 36.41 | `RELION_H7_FFTCACHE=0` |
| `s2c`: lockstep 8 | 94.5 / 93.8 | 41.00 / 40.56 | continuous refill, pools |
| `s2c`: lockstep 8 + round gate | 131.6 / 130.7 | 75.54 / 74.97 | `RELION_H7_GATE=1` |
| `cdmc`: base / CDMC 1 / 4 / 2 / base | 90.1 / 95.2 / 91.2 / 90.3 / 89.3 | 36.46 / 39.01 / 37.33 / 36.81 / 36.19 | one pass |
| `blk`: base | 89.5 / 88.8 | 36.12 / 36.04 | |
| `blk`: j8 block | 91.6 / 91.6 | 37.21 / 37.05 | `RELION_H7_SCHED=block` |
| `blk`: j12 block | 99.6 / 99.7 | 36.64 / 36.67 | global 30.9 / 31.2 s (A2 fallback) |
| `blk`: j16 block | 105.5 / 106.3 | 36.64 / 36.66 | global 34.3 / 34.7 s (A2 fallback) |

## What the census found on the way

- **Per-instance cuFFT plans.** Each `MlOptimiserCuda` instance creates its plans and work-size estimates once per iteration, and each creation loads cuFFT modules (`cuModuleLoadData`, context-wide). Traced follower: 1,413 module loads (0.75 s thread time) in the base, 6,341 (2.94 s) with lockstep groups. The fix caches plans per OS thread and stream and estimates per process (`h7fft` in `cuda_fft.h`); it is exact (same plan parameters) and removes the loads after the first iteration.
- **Blocking calls inside a gated round** (found with `RELION_H7_GATE_TRAP=1`, which prints the blocked worker's stack): cuFFT plan creation, lazy kernel loading (`cudaFuncGetAttributes`) and the allocator's out-of-memory recovery. The plan cache and `h8::ungateAll` remove all but the first-use kernel loads.
- **Context residency** (GPU context-switch trace, `resid.py`): base local iterations 87% resident, 13% switching (83k switches, 44–47 µs each); with lockstep groups the median residency falls from 247 µs to 97 µs. Lockstep makes each follower's GPU work arrive in shorter pieces, not longer ones.

## Interpretation

- Lockstep serialises the B fibers of a worker on one stream. The follower still offers the GPU eight streams, now with eight particles queued back to back on each, and the host phase of all eight fibers runs between two rounds. The GPU timeline does not get denser (residency halves), and every particle waits for its group's slowest member in each round.
- The stream gate makes this explicit: holding the stream until all fibers have queued serialises host and GPU phases per worker.
- Batched launches only pay where a launch leaves the GPU idle. At j8, eight concurrent worker streams per follower already fill it; what remains is GPU time and the two-context switching (MPS −4.7 s local, [[EXP-H7-S7]]).

## Decision

- Stop S8 (S8-1 gate: loss above 2%). Keep `wp/H7-s8` as an unmerged reference (`RELION_H7_LOCKSTEP` default off).
- Carry the cuFFT plan cache (exact, ≈ −0.5 s) into the next integration candidate after a third pair.
- Next: [[H10]], followers on one GPU take turns for their particle loops (one context on the GPU at a time, each follower with the whole host during its turn); then the serial phases ([[I49]] remaining slices).
