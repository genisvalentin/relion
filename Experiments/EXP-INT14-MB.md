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

## L3-MBRIB

Pending: control `runs/I79/control-r1` (V11-Ada, PTX JIT on) and candidate `runs/INT14/l3-r1` (`runs/I66/l3.py --build INT14`).
