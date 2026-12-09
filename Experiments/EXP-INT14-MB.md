---
type: "experiment"
id: "EXP-INT14-MB"
title: "opt/int14 (v12 + I66 + I77 + I78 + I67): multi-body head, per-point attribution and L3-MBRIB qualification"
issues: ["[[I66]]", "[[I67]]", "[[I77]]", "[[I78]]", "[[I86]]"]
kind: "qualification"
test_layer: "L3"
fixture_id: "FIX-RIB-MB6K"
policy_id: "POL-GATES"
execution_state: "complete"
quality_verdict: "pass on both runs (largest coarser delta +0.039 A, LSU 0.143, run 1)"
performance_verdict: "faster; L3 launch wall 1,299.8 / 1,297.2 s vs control 2,485.0 s (-47.7%, 1.91x)"
provenance: "measured"
source_shas: ["8225086f42573a96419b066fbb8d98938b68f651", "759c8aad2bc42bbb73944797c5eac161a1783e65"]
artifact_paths: ["runs/INT14/build.sh", "runs/INT14/queue-r3.sh", "runs/INT14/check-r1", "runs/INT14/ab-r1/summary.md", "runs/INT14/ab-r1/summary.json", "runs/I66/l3.py", "runs/INT14/queue-r7.sh", "runs/INT15/l3-r1/body_fsc.json", "runs/INT15/l3-r1/quality.json", "runs/INT15/l3-r1/exit.json", "runs/INT15/l3-r2/body_fsc.json", "runs/INT15/l3-r2/quality.json", "runs/INT15/l3-r2/exit.json", "runs/INT15/queue-r12.sh", "runs/INT14/diag-r1", "runs/INT14/stage_table.py", "runs/INT15/trace-r1/U1-NX/trace/census_r1.json", "runs/INT15/trace-r1/J14-NX/trace/census_r1.json", "runs/INT15/device_union.py", "runs/INT15/stage_api_split.py"]
---

# opt/int14 multi-body head

## Candidate

`opt/int14` @ `8225086f` = `relion-opt-v12` + `wp/I66-body-prior` + `wp/I77-mb-turns` + `wp/I78-leader-fsc` + `wp/I67-mb-refprep`. Build `builds/INT14` uses the V11-Ada configuration.

- **Opt-outs:** `RELION_I66_BODYPRIOR=0`, `RELION_H10_TURNS=2`, `RELION_I78_FSC=0` and `RELION_I67_REFPREP=0` together give v12 behaviour (arm M0).
- **Single-body scope:** single-body refinements are affected only by I78, and only with `--solvent_correct_fsc`.

## Same-call checks

[[EXP-I66-BODYPRIOR]], [[EXP-I78-LEADER-FSC]] and [[EXP-I67-REFPREP]] record the same-call checks; every check was bitwise identical.

## Per-point timing (update wall, same binary, n = 2, interleaved)

| point | all off (M0 ≈ v12) | all on (M) | delta |
|---|---|---|---:|
| U1 | 88.9, 88.4 | 68.6, 67.7 | −20.5 s (−23.1%) |

At U12 and J14 the I66 and I77 arms were paired separately; the shares are in the issue notes. The same-session V11 references are U12 181.4 s (P) and J14 949.9 s (I66-S).

| point | M update s | notes |
|---|---:|---|
| U12 | 24.4, 24.4 | v11 P 180.1/182.8 in `runs/I77/screen-r1` (−87%) |
| J14 | 670.4, 672.3 | same-binary stock prior 945.7/954.1 in `runs/I66/ab-r1` (−29%) |

## Remaining cost on opt/int14

MD arm (`RELION_STAGE_TIMERS=1`, `RELION_MSTEP_TIMERS=1`, j2, n = 1, `runs/INT14/diag-r1`; tables by `runs/INT14/stage_table.py`).

**Serial phases** (wall s, rank 1 unless noted):

| point | iterate() | E-step loop | leader FSC phase (all ranks) | follower set-up | angular errors | maximization (rank 0) |
|---|---:|---:|---:|---:|---:|---:|
| U1 | 68.5 | 49.5 | 12.3 | 3.6 | 0.9 | 1.3 |
| U7 | 42.2 | 26.1 | 8.2 | 3.8 | 1.6 | 1.0 |
| J14 | 670.1 | 637.0 | 12.8 | 4.3 | 3.0 | 4.9 |

Set-up is mostly `setFourierTransformMaps` for the 9 PPref entries: 3.5–4.0 s, including `computeFourierTransformMap` 1.1–1.7 s.

**Per-particle worker time** is the nested total summed over the two worker threads, per follower; shares are of `accDoExpectationOneParticle(total)`.

| stage | U1 | U7 | J14 | owner |
|---|---:|---:|---:|---|
| total worker s, f1/f2 | 95.1/95.7 | 50.0/50.4 | 1259/1253 | |
| `ft: rest`: mostly other-body subtraction | 24.2% | 56.6% | 8.0% | [[I72]] |
| `ft: mask/normalise/FFT` + powerClass + read | 17.7% | 10.1% | 7.2% | [[I68]] |
| convertToWeights, coarse + fine | 25.0% | 16.5% | 36.7% | [[I68]]; at J14 [[I65]] |
| `sws: wavg+BP launch + sync` | 22.2% | 3.5% | 42.1% | [[I64]] (BP); the head-body posterior |
| other weighted-sum host steps | 4.4% | 4.7% | 2.6% | [[I68]] |
| squared differences, coarse + fine | 5.0% | 7.1% | 3.0% | [[I65]] (fine) |

- **Thread occupancy:** the workers are inside these stages for 96% (U1, U7) and 98.6% (J14) of 2 × loop wall.
- **J14:** the follower threads mostly wait on weighted-sum and weight kernels. Before I66, the I63 trace showed a per-follower GPU union of 56–58% at J14, 88% of it from the head body; the INT15 trace (`runs/INT15/trace-r1`) will measure it after I66.
- **The FSC phase is now the largest serial step:** 18% (U1) and 19% (U7) of the update; [[I78]]'s remaining designs cover it.

## GPU traces of the remaining cost

INT15 under `nsys -t cuda,nvtx` on both followers, `runs/INT15/trace-r1`; per-follower census by `runs/I63/trace_census.py`, device union by `runs/INT15/device_union.py`, API split by `runs/INT15/stage_api_split.py`.

| point | loop s | device union, both followers | per-follower union | BP8 kernel | fine diff2 | wavg | coarse diff2 |
|---|---:|---:|---:|---:|---:|---:|---:|
| U1 | 50.8 | 40.5 s of the 67.9 s span (≈ 80% of the loop) | 22.4 s | 13.2–13.4 s (65%) | 2.4 s | 1.7 s | 0.7 s |
| J14 | 640 | 638.0 s of 670.3 s (95.2%) | 537 s | 257 s (48%) | 141 s (26%) | 135–137 s (25%) | 6.4 s |

- **J14 is device-saturated.** The followers' contexts time-slice the GPU, so per-process kernel durations overlap (1,075 s of per-process union against 638 s of device union). Kernel shares are meaningful; absolute per-process sums are not. Owners: BP8 [[I64]], fine diff2 [[I65]], `wavg_tiled` [[I86]] (new).
- **U1 is device-heavy.** About 80% of the loop has GPU activity, and BP8 is 65% of it.
- **Weight conversion is waiting, not working.** At U1, 10.96 s (coarse) and 10.75 s (fine) of the 12.3/12.0 s host time per follower is spent in `cudaStreamSynchronize`, while their own kernels take ≈ 0.5 s. The threads queue behind back-projections (their own and, by time-slicing, the other follower's). A faster BP8 shortens these waits too.
- **Consequences for the host-side issues:** host-side savings at U1 compete with GPU queueing, so [[I72]]'s host slice can only show where the host is the limit. Raising `--j` gives 8.5–12.9% at U1 and 1.6% at J14 ([[EXP-I71-JSWEEP]]).

## L3-MBRIB

- **Candidate:** INT15 @ `759c8aad`, which is INT14 plus I72-H1 and the opt-in I78 timers. I72-H1 is exact and was neutral in this build ([[EXP-I72-HOSTSUB]]); the timers were off. The run used `runs/I66/l3.py --build INT15`, the frozen 288 restart, n3/j2 and default env.
- **References:**
  - Timing control: `runs/I79/control-r1` (V11-Ada `5897ed9d`, PTX JIT on).
  - Native repeats: `runs/I62/baseline-288-r1/native-a|b`.

**Run 1** (`runs/INT15/l3-r1`):
- Exit 0, 0 I49 fallback lines.
- Same schedule: 12 regular updates, update 13 with all bodies fixed, then the joined pass.

| update | 1 | 2 | 3 | 4 | 5 | 6 | 7 | 8 | 9 | 10 | 11 | 12 | 13 | final | launch wall |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| control s | 90 | 108 | 101 | 100 | 104 | 80 | 84 | 82 | 155 | 146 | 196 | 201 | 8 | 1,021 | **2,485.0** |
| INT15 s | 68 | 79 | 70 | 64 | 70 | 38 | 42 | 43 | 42 | 43 | 24 | 24 | 7 | 677 | **1,299.8** |
| INT15 run 2 s | 68 | 79 | 69 | 64 | 70 | 38 | 42 | 43 | 42 | 43 | 24 | 24 | 6 | 677 | **1,297.2** |

Launch wall is −47.7% against the control on run 1 and −47.8% on run 2 (mean 1,298.5 s, 1.91×).

Per-body corrected masked crossings, Δ against native-a at 0.143 / 0.5 in Å ([[POL-GATES]]: ≤ +0.10 one-sided):

| body | native-b (repeat) | control | INT15 run 1 | verdict |
|---|---|---|---|---|
| LSU | +0.038 / +0.003 | −0.001 / +0.003 | +0.039 / +0.003 | pass |
| SSU body | +0.006 / −0.019 | +0.005 / −0.030 | +0.007 / +0.001 | pass |
| SSU head | −0.025 / −0.009 | −0.028 / −0.005 | +0.001 / +0.012 | pass |

**Run 2** (`runs/INT15/l3-r2`): exit 0, 0 I49 fallback lines, the same schedule (updates 1–12, 14) and the same in-run FSC warnings as run 1.

| body | INT15 run 2 | verdict |
|---|---|---|
| LSU | −0.008 / −0.002 | pass |
| SSU body | +0.007 / −0.025 | pass |
| SSU head | −0.036 / −0.016 | pass |

Both candidate runs pass every body at both thresholds; the run budget of [[POL-GATES]] is met. The deltas lie inside the native repeat spread.

**Cross-session caveat** ([[EXP-I62-RESTART-V2]]): the control ran at a mean CPU clock of 1,798 MHz and INT15 run 2 at 1,638 MHz. The same V11-Ada binary later ran 11.7% faster at 2,083 MHz. The 1.91× is therefore a cross-session ratio, with the candidate at the lower clock, not a paired result.

**Restart lost after these runs.** On 2026-12-09 the v1 restart half maps (`consensus/run_it002_half{1,2}_class001.mrc`) and the native-a replay checkpoints were deleted to free disk. The fixture inputs and the native final half maps survived. Later multi-body numbers use the rebuilt v2 restart (`runs/I62/baseline-288-r2`, [[FIX-RIB-MB6K]]) and are not comparable with the v1 numbers above.
