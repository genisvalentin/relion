---
type: "experiment"
id: "EXP-H10-S1"
title: "H10 GPU turns at --j 8: local-search loop -5.2% (wall -2.3%, 3 pairs); exclusive GPU per follower, global iterations stay concurrent"
issues: ["[[H10]]", "[[H7]]", "[[A2]]"]
kind: "comparison"
test_layer: "L3"
fixture_id: "FIX-BG-L3"
policy_id: "POL-GATES"
execution_state: "complete"
quality_verdict: "pass"
performance_verdict: "gain"
provenance: "measured"
paired_n: 3
wall_delta_pct: -2.3
source_shas: ["ee37f2064e0736e804d5058eeb4151d950509278", "a92bf9ab0393c553bda5f2abf5dd652a1d82c761", "0f34758f9c64b9aef087b3cb7665a8381cea18c9", "342ae688668593ec8343a4c04290090dc47d09b1"]
harness_shas: []
artifact_paths: ["runs/H10/s1.out", "runs/H10/s2.out", "runs/H10/s3.out", "runs/H10/int.out", "runs/H10/ab.sh", "runs/H10/cpuprof16_local.out", "runs/H10/cpuprof16_offcpu.out", "runs/H7/s7/jscale.sh"]
---

# H10-S1: GPU turns for the two followers on one GPU

**Summary.**

- **Turns in the local-search iterations save 2.1 s** (FIX-BG-L3 at `--j 8`, 3 ABBA pairs): wall 89.6 / 88.9 / 88.8 → 87.2 / 87.0 / 86.9 s, local it11–20 36.41 / 36.08 / 36.13 → 34.45 / 34.23 / 34.34 s (**−5.2%**). it2 and the global iterations are unchanged. FSC gates pass against the session base and the pinned v1 baseline (strict).
- **Turns in every iteration are neutral overall:** local −1.7 s and it2 −0.7 s, but the host-bound global iterations lose 2.5 s and it1 0.4 s, because one follower at a time leaves half the host idle there.
- **One follower's loop does not scale beyond 8 threads.** With the GPU to itself, a follower processes about 1,300 particles per second at j8, j12 and j16 alike; at j16 its workers block about 120 times per particle (≈ 50 at j8). Raising `--j` under turns is slower (j12 98.7, j16 110.8 s).
- **Configuration bug found and fixed ([[A2]]):** above about j8, the per-thread cuBLAS workspace (4 MB) failed its 1 GB keep-free admission and the thread ran the production coarse kernel for the whole expectation (at j16 every thread: global iterations 39.8 s instead of 21.5 s). The workspace now uses the 256 MB staging headroom. This also explains part of earlier "j12/j16 slower" results ([[EXP-H7-JSCALE]], [[EXP-H7-S8]] blocking-wait arms).
- **Decision:** accept. Turns in local-search iterations are on by default for exactly two followers on one GPU (`RELION_H10_TURNS=0` opts out); merged with the plan cache and the A2 fix into the next integration candidate.

## Setup

- FIX-BG-L3 at `--j 8` unless stated, laptop host on AC, container capped at 16 CPUs (hybrid CPU: 6 P-cores with HT, 8 E-cores, 2 LP E-cores). Same-binary arms per session; gates per [[POL-GATES]].
- Builds `builds/H10` from `wp/H10-turns` (base `wp/H7-s7` @ `3da17a82`, i.e. `opt/int6` + H7-S7 slices a and b): `ee37f206` (turns, modes 1/2), `a92bf9ab` (+ mode 3 local-only, A2 workspace admission, cuFFT plan cache), `0f34758f` (mode 3 default-on for two followers per GPU).
- Mechanism ([[H10]]): followers that use the same single GPU form a turn group (`MPI_Allgather` of "Device d on host" at initialisation). A follower waits for its predecessor's token before its first job request and passes the token right after its particle loop, before the teardown. Mode 3: the first follower decides per iteration (local-search iteration, i.e. `orientational_prior_mode != NOPRIOR`) and broadcasts the decision.

## Results

**Session `s1`** (`ee37f206`, turns in every iteration, descending rank order):

| Arm | Wall s | it1 | it2 | Global s | Local s |
|---|---|---|---|---|---|
| base j8 | 89.4 / 89.4 | 1.75 / 1.74 | 12.50 / 12.35 | 21.61 / 21.48 | 36.17 / 36.38 |
| turns j8 | 89.8 / 89.8 | 2.13 / 2.19 | 11.70 / 11.65 | 24.13 / 24.07 | 34.64 / 34.73 |
| turns j12 | 98.7 / 98.6 | 2.53 / 2.54 | 11.92 / 11.89 | 31.88 / 31.84 | 35.56 / 35.34 |
| turns j16 | 110.8 / 111.3 | 5.13 / 5.10 | 12.08 / 12.09 | 39.67 / 39.91 | 37.08 / 37.09 |

At j16 the A2 path is off on every thread (0 GEMM calls, cuBLAS fallback for all 22,180 / 22,746 batched particles); at j12 on some threads (1,527 / 1,294 particles). Stage timers at j16 (`RELION_MSTEP_TIMERS=1`): the second follower waits 45.0 s for its turns, the two particle loops take 44.7 and 47.2 s.

**Session `s2`** (one pass each, no gates; `RELION_A2_KEEP_FREE_MB=256` as a stand-in for the fix):

| Arm | Wall s | Global s | Local s | Notes |
|---|---|---|---|---|
| base j8 | 89.8 | 21.62 | 36.44 | |
| turns j16 | 102.9 | 34.08 | 36.93 | 1,690 particles still fall back |
| concurrent j12 | 90.5 | 22.18 | 36.59 | A2 complete; 3.5 s throttled |
| turns j12 | 94.6 | 27.68 | 35.37 | A2 complete |
| turns j8 | 89.8 | 24.05 | 34.70 | |

**Session `s3`** (`a92bf9ab`, mode 3 = local-search iterations only; 3 ABBA pairs):

| Arm | Wall s | it2 | Global s | Local s | CPUs used |
|---|---|---|---|---|---|
| base | 89.6 / 88.9 / 88.8 | 12.41 / 12.37 / 12.38 | 21.55 / 21.26 / 21.31 | 36.41 / 36.08 / 36.13 | 11.7–12.1 |
| turns (local) | 87.2 / 87.0 / 86.9 | 12.39 / 12.32 / 12.32 | 21.43 / 21.41 / 21.33 | 34.45 / 34.23 / 34.34 | 9.3–9.4 |

Mean wall −2.07 s (−2.3%), local −1.87 s (−5.2%); every pair agrees (smallest difference 1.7 s). Gates: vs session base Δ0.143 = −0.0001 … −0.0036 Å, Δ0.5 = −0.0008 … −0.0034 Å; vs pinned v1 Δ0.143 = −0.0005 … −0.0031 Å; all PASS (strict).

## Combined path: `opt/int7` vs `opt/int6` (session `int`, `ab.sh`)

`opt/int7` @ `0f34758f` (= `opt/int6` + [[H7]]-S7 slices a and b + H10-S1 with turns, plan cache and A2 fix, all default-on; build `builds/INT7`) against `opt/int6` @ `342ae688` (former `builds/I59`), j8, 3 ABBA pairs:

| Arm | Wall s | it2 | Global s | Local s |
|---|---|---|---|---|
| `opt/int6` | 91.7 / 90.9 / 90.8 | 12.55 / 12.47 / 12.47 | 22.09 / 22.07 / 22.00 | 37.40 / 37.01 / 36.98 |
| `opt/int7` | 87.6 / 86.6 / 87.0 | 12.40 / 12.34 / 12.32 | 21.43 / 21.30 / 21.36 | 34.73 / 34.17 / 34.45 |

**−4.1 s (−4.5%)**, local −7.1%. Gates: vs session `opt/int6` and vs the pinned v1 baseline, every arm PASS (strict; |Δ| ≤ 0.0033 Å at 0.143, ≤ 0.0018 Å at 0.5). FIX-BG-L3 now runs in **87.1 s at `--j 8` = 6.9× the 601 s v1 baseline**.

## Where a follower's loop stops scaling (CPU profile, turns j16)

nsys process-tree sampling of follower 1, local iterations (`cpuprof16_local.out`, `cpuprof16_offcpu.out`; traced run, attribution only):

- 5.5 ms on-CPU per particle-iteration: `libcuda` 41%, `libc` 25% (one copy routine called from the driver 0.55 ms, i.e. pageable staging), RELION 25% (allocator walk 0.2 ms).
- Inside particles the workers block about **120 times per particle-iteration** (mean ≈ 60 µs): 16–20 per stage in image preparation, both diff2 passes and both weight conversions. At j8 in the base the same stages block ≈ 50 times per particle.
- The follower's throughput is the same at j8 and j16 (≈ 1,300 particles per second during its turn), so a process-wide resource caps it: driver locks and the shared allocator are the candidates.

## Interpretation

- **Time-slicing costs ≈ 5% of the local loop at j8, not 13%.** With turns, a follower has the GPU alone and runs its half 2.1× faster than when sharing. MPS recovers more (−13% local) because it also overlaps the two followers' work on the GPU; turns cannot.
- **Global iterations are host-bound,** so two followers working at once beat one at a time: turns apply to the local iterations only.
- **More threads per process are not the way to fill the GPU** until the per-process host path (driver calls per particle, allocator) gets cheaper: the next H7 work should cut API calls and host copies per particle (device-resident images), not add threads.

## Decision

- Accept H10-S1: turns in local-search iterations, default-on for two followers per GPU (`RELION_H10_TURNS=0` opts out; explicit modes 1–3 for any group size).
- Accept the A2 workspace admission fix (exact; removes the fallback cliff above j8; `RELION_A2_WS_KEEP_FREE_MB`).
- Merged with H7-S7 slices a and b and the cuFFT plan cache ([[EXP-H7-S8]]) into the integration candidate **`opt/int7` @ `0f34758f`** (build `builds/INT7`), qualified as a combined path above.
