---
type: "experiment"
id: "EXP-I62-RESTART-V2"
title: "FIX-RIB-MB6K v2: rebuilt consensus restart, native-a control and replay checkpoints"
issues: ["[[I62]]", "[[I86]]", "[[I64]]"]
kind: "qualification"
test_layer: "L3"
fixture_id: "FIX-RIB-MB6K"
policy_id: "POL-GATES"
execution_state: "complete"
quality_verdict: "pass; v2 native-a within 0.04 A of the v1 control at every body crossing; same trajectory structure"
performance_verdict: "not-scored; v2 native-a is the v2 timing control (2,193.6 s, same binary as the v1 control)"
provenance: "measured"
source_shas: ["5897ed9d0039444a38ad37890d32153539950e64"]
artifact_paths: ["runs/I62/rebuild288_v2.py", "runs/I62/rebuild-v2.out", "runs/I62/baseline-288-r2/restart.sha256", "runs/I62/baseline-288-r2/checkpoints.sha256", "runs/I62/baseline-288-r2/structure.json", "runs/I62/baseline-288-r2/native-a/body_fsc.json", "runs/I62/baseline-288-r2/native-a/quality.json", "runs/I62/baseline-288-r2/native-a/exit.json", "runs/I62/baseline-288-r2/native-a/runmon.csv", "runs/I62/gate_mb.py", "runs/I62/l3pair.sh"]
---

# FIX-RIB-MB6K v2 restart

## Why

On 2026-12-09 the disk filled and the host crashed. To recover space, the user deleted, among other files, the v1 restart half maps (`baseline-288-r1/consensus/run_it002_half{1,2}_class001.mrc`) and the native-a replay checkpoints (it006, it011, it013). The fixture inputs (`fixture-288-r1`, `inputs.sha256` OK) and the v1 native final half maps survived. GPU refinements are not bitwise reproducible, so the restart was rebuilt as a new version instead of being restored.

## Procedure

`runs/I62/rebuild288_v2.py` (log `runs/I62/rebuild-v2.out`), `builds/V11-Ada` (`5897ed9d`), PTX JIT enabled, n3/j2, AC on, EPP performance:
1. **Consensus:** the v1 consensus argv byte for byte, except `--o` (2 iterations, 14.7 s in v1). Its seven dependencies are pinned in `runs/I62/baseline-288-r2/restart.sha256`.
2. **native-a:** the v1 native-a argv, except `--o` and `--continue`, scored with the I62 per-body scorer.
3. **Cleanup:** every per-iteration map and `.bild` file was deleted (224 files, 12.4 GB) except the replay checkpoints. `checkpoints.sha256` keeps 40 files: the restart plus everything a `--continue` from it006, it011 or it013 reads. The campaign directory holds a `KEEP` marker and takes 3.6 GB.

## Results

- **Trajectory structure identical to v1** (`structure.json`): the SSU head is fixed before updates 6 and 9; SSU body and head before update 11; all three bodies before update 13; then the joined pass at update 14. The census point semantics U1, U7, U12 and J14 therefore carry over unchanged.
- **native-a v2:** exit 0, 0 I49 fallback lines, launch wall 2,193.6 s.

| update | 1 | 2 | 3 | 4 | 5 | 6 | 7 | 8 | 9 | 10 | 11 | 12 | 13 | final | launch wall |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| v1 control `runs/I79/control-r1` s | 90 | 108 | 101 | 100 | 104 | 80 | 84 | 82 | 154 | 146 | 196 | 201 | 8 | 1,021 | 2,485.0 |
| v2 native-a s | 78 | 96 | 87 | 84 | 88 | 66 | 69 | 72 | 129 | 117 | 167 | 167 | 7 | 959 | 2,193.6 |

Per-body corrected masked crossings of v2 native-a, Δ against the v1 control at 0.143 / 0.5 in Å: LSU −0.002 / −0.002, SSU body −0.002 / +0.039, SSU head +0.008 / +0.001. The absolute crossings are 4.118 / 6.572 Å (LSU), 4.772 / 8.051 Å (SSU body) and 8.863 / 30.537 Å (SSU head).

## Session drift

The same binary with the same argv was 11.7% faster than the v1 control. `runmon.csv` shows the host CPU clock as the difference:

| run | mean CPU MHz | mean GPU SM MHz |
|---|---:|---:|
| v1 control (12-08) | 1,798 | 1,735 |
| INT15 L3 run 2 (12-09 04:29) | 1,638 | 1,789 |
| v2 native-a (12-09 12:02) | 2,083 | 1,755 |

Multi-body walls therefore drift by more than 10% between sessions. Earlier candidate ratios against `control-r1` (e.g. INT15 1.91× in [[EXP-INT14-MB]]) are cross-session ratios, with the candidate at the lower clock. From now on the v2 native-a is the control, and every candidate L3 pair is bracketed by a native repeat in the same session.

## Use

- **Comparability:** census campaigns and L3 runs from this point use v2 (`runs/I63/census.py` CAMP and `runs/I62/replay288.py` CAMPAIGN repointed, with comments). v2 numbers are not comparable with v1 campaigns. Same-binary paired deltas measured on v1 remain valid as deltas.
- **Gates:** `runs/I62/gate_mb.py RUN...` prints per-update walls and per-body POL-GATES deltas against the v2 native-a. It reproduced the recorded v1 numbers of INT15 run 1 and run 2 exactly.
