---
type: "experiment"
id: "EXP-INT14-MB"
title: "opt/int14 (v12 + I66 + I77 + I78 + I67): multi-body head, per-point attribution and L3-MBRIB qualification"
issues: ["[[I66]]", "[[I67]]", "[[I77]]", "[[I78]]"]
kind: "qualification"
test_layer: "L3"
fixture_id: "FIX-RIB-MB6K"
policy_id: "POL-GATES"
execution_state: "running"
quality_verdict: "pending"
performance_verdict: "pending"
provenance: "measured"
source_shas: ["8225086f42573a96419b066fbb8d98938b68f651"]
artifact_paths: ["runs/INT14/build.sh", "runs/INT14/queue-r3.sh", "runs/INT14/check-r1", "runs/INT14/ab-r1/summary.md", "runs/INT14/ab-r1/summary.json", "runs/I66/l3.py"]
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

## L3-MBRIB

Pending:
- **Control:** `runs/I79/control-r1` (V11-Ada, PTX JIT on).
- **Candidate:** `runs/INT15/l3-r1` (INT15 = INT14 + I72-H1) if the I72 check passes, else `runs/INT14/l3-r1`.
