---
type: "experiment"
id: "EXP-H7-S3A"
title: "H7-S3a: one sync per image in the image-preparation stage (async pinned readbacks) is slower; host wait-policy screen"
issues: ["[[H7]]"]
kind: "comparison"
test_layer: "L3"
fixture_id: "FIX-BG-L3"
policy_id: "POL-GATES"
execution_state: "complete"
quality_verdict: "pass"
performance_verdict: "loss"
provenance: "measured"
source_shas: ["dc51c66c7056acc2dd17cf467f687b27b71ea2db", "448fc21f3b64c0d413a2a4fc4cf337ed493366d8", "ea7a05a88575073813ccb2031a902d5f4a95d840"]
harness_shas: []
artifact_paths: ["runs/H7/s3/census.sh", "runs/H7/s3/census.out", "runs/H7/s3/nsys_stage_census.py", "runs/H7/s3/s3a.sh", "runs/H7/s3/s3a.out", "runs/H7/s3/sched.sh", "runs/H7/s3/sched.out"]
---

# H7-S3a: removing two of three syncs from image preparation

**Issue:** [[H7]]. Base: `opt/int6` @ `ea7a05a8` ([[EXP-I49-S4]]). Branch: `wp/H7-s3` (`src/wt/H7s3`); build: `builds/H7s3`.

## Per-stage census (before the change)

Method: build @ `ea7a05a8` with NVTX stage ranges (`RELION_NVTX_STAGES=1`), nsys on follower rank 1 only (`runs/H7/s3/census.sh`), attributed by `nsys_stage_census.py`. The traced run takes 242 s, so absolute times are inflated; use the counts.

Local iterations 11–20 (22,790 particles, production path), per particle:

- 358 CUDA API calls, 56 kernel launches, 9 explicit stream syncs.
- Blocking D2H: 8 copies < 4 KB and 3 copies of 64–256 KB.
- 91 allocator event polls.

| Stage | Syncs | Blocking D2H |
|---|---|---|
| Image preparation (`ft: mask/normalise/FFT` + `powerClass`) | 3 | the two windowed transforms (unmasked, masked) and the power spectrum |
| Coarse weight conversion | 2 | filter count; `sigfinal` + significance mask |
| Fine weight conversion | 2 | weights; `sigfinal` |
| wavg + back-projection | 2 | `wdiff2s` |
| collect2 | 1 | |
| End of particle | 1 | |

The diff2 stages have no syncs.

In the global iterations (A2 blocks), every particle passes three `accDoExpectationOneParticle` scopes: stage A prepare, stage A alloc and stage C. Divide the census's per-"particle" counts accordingly.

## Change (`dc51c66c`; default on, `RELION_H7_FTASYNC=0` = base)

`getFourierTransformsAndCtfs` copies the two windowed transforms and the power spectrum asynchronously into pinned staging (process pool) and synchronises once per image. The host steps are unchanged and run in the same order after that sync: float → double conversion, `demodulatePhase`/`divideByMtf`, the `Fimg_nomask` copy.

## Results

**L2 same binary.** G3 and RE2 poses identical; ΔLL ≤ 2.5e-4; map rel diff 2.3e-6 / 3.5e-7 (float floor).

**FIX-BG-L3 ABBA** (`s3a.sh`): base 103.1 / 102.4 s, candidate 106.1 / 106.8 s, i.e. **+3.6 s (+3.5%)**. Expectation (`relopt itercmp`): +4.0% / +5.3%. Gates pass (Δ0.143 −0.003 Å).

**Stage timers, follower 1, thread-s summed over 4 threads (base → candidate):**

| Stage | Base | Candidate | Δ |
|---|---|---|---|
| Image preparation | 108.6 | 101.7 | −6.9 |
| ↳ transforms | 78.3 | 47.6 | −30.7 |
| ↳ power spectrum (now holds the one sync) | 16.9 | 37.7 | +20.8 |
| Coarse diff2 | 22.9 | 27.3 | +4.4 |
| Coarse weights | 43.6 | 50.4 | +6.8 |
| Fine diff2 | 20.7 | 22.7 | +2.0 |
| Fine weights | 40.6 | 46.2 | +5.6 |
| storeWeightedSums | 63.5 | 71.5 | +8.0 |
| Per particle total | 303.4 | 322.9 | +19.5 |

Follower CPU time rose by 28 cpu-s, because `cudaStreamSynchronize` spins.

**Where these numbers come from.** The stage-timer table printed in `s3a.out` is all zeros, because the script took the first `STAGE_TIMERS` block, which is the leader's (calls 0). The values above are follower 1's block (calls > 0) in `runs/H7/s3/a/bg/tim-{base,cand}/run.log`; each log holds three blocks, one per rank.

**Host wait-policy screen** (`sched.sh`, same binary @ `448fc21f`, `RELION_H7_SCHED` → `cudaSetDeviceFlags`; the flags apply to the active primary context, rc 0):

| Arm | Wall s |
|---|---|
| default (auto = spin) | 102.9 / 101.5 |
| `cudaDeviceScheduleBlockingSync` | 108.2 / 109.1 (+6.5%) |
| `cudaDeviceScheduleYield` | 102.1 |
| async readbacks + blocking sync | 111.4 |

Gates pass in every arm.

**`initialise()` split** (same session, rank 1, 4.30 s):

- `initialiseGeneral` 1.06 s
- `initialiseSigma2Noise` 1.15 s. It runs on rank 1 only; rank 2 waits 1.10 s at the following broadcast. The function is a serial loop over the first 1000 particles (soft mask, FFTW, power spectrum).
- `initialiseReferences` 0.50 s
- before `initialiseGeneral` (MPI/device set-up) ≈ 1.5 s

## Interpretation

This repeats the [[H7]]-S1 signature. The targeted stage gets faster, the following stages wait longer, and the loop slows down. Removing a subset of per-particle syncs does not shorten a two-context loop: whatever GPU work a particle has queued must still clear the time-sliced device before that thread's next sync. Here the loop got worse. The likely causes are longer uninterrupted per-thread submission chains plus spinning waiters, but this run did not separate them. Blocking waits cost wake-up latency on all ~10 remaining syncs per particle.

Readback removal pays only in the regime the microbenchmark measured (`graphbench2`): about one readback per particle per batch. That requires the batched redesign (H7-S3 device-side significance and job lists, then H7-S4 batched submission), not incremental sync trimming.

## Decision

Reject S3a; `wp/H7-s3` stays unmerged as evidence. The default wait policy stays. Next serial items with exact results: `initialiseSigma2Noise` (parallel with ordered reduction, ≈ −0.8 s on the critical path) and the device-resident M-step chain ([[I49]]: BP volume → symmetrisation → reconstruction without host round trips).
