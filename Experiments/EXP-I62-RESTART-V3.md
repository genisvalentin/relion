---
type: "experiment"
id: "EXP-I62-RESTART-V3"
title: "FIX-RIB-MB6K v3: the user's new body masks, native-a control and replay checkpoints; same-mask comparison with v2"
issues: ["[[I62]]", "[[I89]]", "[[I90]]"]
kind: "qualification"
test_layer: "L3"
fixture_id: "FIX-RIB-MB6K"
policy_id: "POL-GATES"
execution_state: "complete"
quality_verdict: "fixture built; with the scoring mask held fixed, the SSU head improves (0.143 -0.79 / -0.17 A, unmasked 18.2 -> 15.3 A), the LSU is 0.10-0.15 A coarser, the SSU body is mixed (single runs)"
performance_verdict: "not-scored; v3 native-a is the v3 timing control (1,715.2 s, 12 updates); not comparable with v2 (2,193.6 s, 14 updates)"
provenance: "measured"
source_shas: ["5897ed9d0039444a38ad37890d32153539950e64"]
artifact_paths: ["runs/I62/intake_masks_r2.py", "runs/I62/mask-intake-r2/intake.json", "runs/I62/mask-intake-r2/overlay.png", "runs/I62/rebuild288_v3.py", "runs/I62/rebuild-v3.out", "runs/I62/fixture-288-r2/inputs.sha256", "runs/I62/fixture-288-r2/fixture.json", "runs/I62/baseline-288-r3/restart.sha256", "runs/I62/baseline-288-r3/checkpoints.sha256", "runs/I62/baseline-288-r3/checkpoints.json", "runs/I62/baseline-288-r3/structure.json", "runs/I62/baseline-288-r3/native-a/body_fsc.json", "runs/I62/baseline-288-r3/native-a/exit.json", "runs/I62/maskcmp.py", "runs/I62/maskcmp-r1/summary.json"]
---

# FIX-RIB-MB6K v3: new body masks

## Inputs

- **Masks:** the user supplied `LSU_mask_hermes.mrc`, `SSU_body_mask_hermes.mrc` and `SSU_head_mask_hermes.mrc` on 2026-12-09, because the SSU head was problematic with the v1/v2 masks. All jobs from then on use v3, and completed v2 benchmarks are not re-run.
- **Intake** (`intake_masks_r2.py`): same 360³, 1.34 Å grid as v1, values in [0, 1]. Compared with v1:
  - effective volume 1.82× (LSU), 1.65× (SSU body), 1.87× (SSU head);
  - soft Jaccard 0.55 / 0.60 / 0.53;
  - much larger body–body overlaps ([[FIX-RIB-MB6K]]).
- **Fixture** `fixture-288-r2` (`rebuild288_v3.py`): masks resampled 360 → 288 with the r1 routine; particles and reference are r1's; body rows unchanged.

  Body radii as RELION computes them (`ml_model.cpp:1338–1348`): 173 / 131 / 101 Å, against 143 / 122 / 97 Å for v2.
- **Restart:** the v2 consensus `baseline-288-r2/consensus/run_it002`, since the consensus does not read body masks.
- **native-a** `baseline-288-r3/native-a`: the v2 argv with only `--o` and `--multibody_masks` changed (V11-Ada `5897ed9d`).

## Trajectory

- **Fixed bodies:** RELION prints body indices from 0 (`ml_optimiser.cpp:10300`): 0 = LSU, 1 = SSU body, 2 = SSU head.
  - SSU head fixed from update 6 (4.09° accuracy);
  - SSU body as well from update 9 (1.14°);
  - converged after update 10 (LSU 0.557°, SSU body 1.29°, head 5.05°);
  - joined Nyquist pass = update 12.
- **Compared with v2:** joined pass at 14, head fixed from 6, SSU body from 11.
- **Wall:** 1,715.2 s, against 2,193.6 s for v2 (12 updates against 14). This is a different fixture and not a speed claim.
- **Replay checkpoints** chosen from the v3 log (`checkpoints.json`): it005, 006, 008, 009, 011.
- **Census points (v3):**
  - U1: from the consensus restart, all bodies active;
  - U7: from it006, head fixed;
  - U10: from it009, SSU body and head fixed;
  - J12: joined pass from it011.

## Same-mask comparison with v2 (`maskcmp.py`, pinned scorer, single runs)

Each run's own scoring and the cross-scoring agree exactly. FSC crossings in Å:

| body | scoring masks | v2 maps 0.143 / 0.5 | v3 maps 0.143 / 0.5 |
|---|---|---:|---:|
| LSU | v2 | 4.118 / 6.572 | 4.271 / 6.625 |
| LSU | v3 | 4.538 / 7.738 | 4.639 / 7.955 |
| SSU body | v2 | 4.772 / 8.051 | 4.823 / 8.122 |
| SSU body | v3 | 5.583 / 8.409 | 5.472 / 9.014 |
| SSU head | v2 | 8.863 / 30.537 | 8.078 / 30.243 |
| SSU head | v3 | 9.042 / 12.924 | 8.870 / 14.894 |

Unmasked FSC 0.143 (mask-independent): LSU 8.36 / 8.39, SSU body 9.63 / 9.61, SSU head 18.15 / 15.28 (v2 / v3 maps).

- **SSU head:** improves under both scoring masks at 0.143 (−0.79 and −0.17 Å) and in the unmasked FSC (−2.9 Å).
- **LSU:** 0.10–0.15 Å coarser under both masks.
- **SSU body:** mixed.
- **Masked numbers across fixture versions:** they also depend on the scoring mask. The larger v3 masks report coarser crossings for the same maps (LSU 4.12 → 4.54 Å).
- **Repeat spread:** single runs; the native repeat spread of v3 is not measured.

## Conclusion

FIX-RIB-MB6K v3 is built and pinned, and the harness defaults to it (`FIX_RIB_VERSION`, see [[FIX-RIB-MB6K]]). The new masks help the SSU head and cost the LSU about 0.1 Å in single runs. v3 numbers are comparable only with v3 runs.
