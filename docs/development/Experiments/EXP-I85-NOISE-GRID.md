---
type: "experiment"
id: "EXP-I85-NOISE-GRID"
title: "I85: exact inverse-noise grid reuse and local CUDA qualification"
issues: ["[[I85]]"]
kind: "qualification"
test_layer: "L3"
fixture_id: "FIX-BG-L3"
policy_id: "POL-GATES"
source_shas: ["c4a38e126fa0b69d742ba31ba1994e16b7b1f242", "d2f7f0a03d2ff7d7f5989c850ceb91631d458c0e"]
execution_state: "complete"
quality_verdict: "strict pass against exact opt-out; serial and MPI same-call audit passed"
performance_verdict: "all three Ada pairs favor reuse; median -0.90%, near local run-to-run spread; no P100 timing"
provenance: "Pinned mixed CUDA 12.9 build; native Ada local runs, compiled sm_60 images only"
artifact_paths: ["runs/I85/qual-r1", "runs/I85/qual-r2", "runs/I85/qual-r3", "builds/I85-Mixed/executables.sha256", "runs/I85/v12-stage/artifact.sha256", "runs/I85/v12-stage/verified.txt", "runs/I85/wide600-r1/run.log"]
---

# I85 — Inverse-noise grid reuse

The new path makes one immutable likelihood inverse-noise array per eligible optics group and active coarse/fine grid in each rank's expectation. The per-particle copy stays owned by its worker; the weighted-sum caller still writes DC separately. `RELION_I85_NOISE_GRID=0` exercises the original calculation. `=2` checks all applied grid elements bitwise against the legacy per-particle loop. The tests are at `tests/i85_noise_grid.py`.

## Build and same-call audit

- Source `c4a38e126fa0b69d742ba31ba1994e16b7b1f242` against v11 `3701edccc2592562e76692584e1d1fb82933dc52`. CUDA 12.9, `CUDA_ARCH=60;89`, `RELION_NATIVE_ARCH_VALUE=haswell`, Pascal FP32 opt-in compiled, GCC's FP contraction off. Both serial and MPI artifacts were hash-checked and contain `sm_60` and `sm_89` cubins. Independent source review reported no blocking findings.
- Red: successful stock G3 emitted no I85 comparison, and the verifier rejected it as intended (`runs/I85/red-r1/run.log`).
- First candidate pass failed in the MPI reference `cufftMakePlanMany` before the worker loop; the global `CUDA_DISABLE_PTX_JIT=1` in the harness was the cause on this library/cache state. Keep the failed log (`qual-r1`). Removing only the JIT restriction passed with the identical candidate and checkpoint (`qual-r2`, repeated in `qual-r3`); this is not a RELION source fix.
- G3 serial with GEMM: one audited rank-iteration, two prepared grids, 250 GEMM calls. The 360 px ribosome checkpoint direct-scoring MPI continuation verified both follower ranks at iterations 2 and 3 (four audited rank-iterations, exit 0, no reported I49 fallback). The checkpoint and both reference maps were hash-checked before execution.

## Same-binary Ada L3 test

Beta-gal (`n3/j8`), one GPU, unchanged scoring/placement/inputs, opt-out vs default, ordered off1/on1/on2/off2/off3/on3, all 21 updates. Every candidate emitted 40 engaged follower-iteration rows (CC excluded), none in the off arms. Timings are unprofiled launcher wall. A quick standalone read-only FSC check of the first pair may have overlapped the third control arm; retain that pair and treat the small timing difference as indicative rather than a portable speed claim.

| Pair | Off, s | Default, s | Default − off | Masked 0.143 ΔÅ | Masked 0.5 ΔÅ | Strict |
|---|---:|---:|---:|---:|---:|---|
| 1 | 67.7 | 65.5 | −3.25% | −0.00031 | −0.00042 | PASS |
| 2 | 65.9 | 65.8 | −0.15% | +0.00154 | +0.00077 | PASS |
| 3 | 66.3 | 65.7 | −0.90% | −0.00080 | −0.00252 | PASS |

Median times 66.3 → 65.7 s; median paired change −0.90%. All three point in the same direction, but the median is near the normal local spread. This is not a Haswell/P100 estimate or a speedup claim for a 500k-particle dataset. The release candidate transfer is the narrow exact change, not a claim about the entire host bottleneck. No scientific or timing credit for the 360 px smoke alone.

## Source archive handoff

The tested release commit `d2f7f0a03d2ff7d7f5989c850ceb91631d458c0e` differs from the benchmark commit only in `README-opt.md` and the displayed version suffix. A fresh extraction, with no Git metadata, configured for default Pascal (no GEMM define), built and installed the mixed profile, reported `5.1.1-relion-opt-v12`, and completed G3 using the installed MPI executable. Installed executables and source archive were hash-verified and both `sm_60` and `sm_89` images inspected. A small clean serial classification on a center-padded 96-particle ribosome extraction at 600 px ran to completion, produced a 600³ mode-2 class map and passed the cache byte audit (`runs/I85/wide600-r1/`). Its active likelihood grids were smaller; no timing or scientific transfer verdict from this smoke.
