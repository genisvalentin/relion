---
type: "experiment"
id: "EXP-I62-BASELINE-288"
title: "I62: qualify the memory-bounded three-body ribosome reference"
issues: ["[[I62]]"]
kind: "qualification"
test_layer: "L3"
fixture_id: "FIX-RIB-MB6K"
policy_id: "POL-GATES"
execution_state: "complete"
quality_verdict: "all six corrected masked repeat differences within 0.10 A; historical strict passed for SSU body only"
performance_verdict: "not-scored; same-binary baseline repeat timings only"
provenance: "measured"
source_shas: ["5897ed9d0039444a38ad37890d32153539950e64"]
artifact_paths: ["runs/I62/prepare288.py", "runs/I62/run288.sh", "runs/I62/baseline288.py", "runs/I62/report_baseline.py", "runs/I62/replay288.py", "runs/I62/fixture-288-r1/fixture.json", "runs/I62/fixture-288-r1/inputs.sha256", "runs/I62/baseline-288-r1/restart.sha256", "runs/I62/baseline-288-r1/result.json", "runs/I62/baseline-288-r1/reports-r2/summary.json", "runs/I62/baseline-288-r1/reports-r2/body001-fsc.svg", "runs/I62/baseline-288-r1/reports-r2/body002-fsc.svg", "runs/I62/baseline-288-r1/reports-r2/body003-fsc.svg", "runs/I62/baseline-288-r1/native-a/quality.json", "runs/I62/baseline-288-r1/native-b/quality.json", "runs/I62/baseline-288-r1/native-a/launch.json", "runs/I62/baseline-288-r1/native-b/launch.json", "runs/I62/baseline-288-r1/native-a/runmon.csv", "runs/I62/baseline-288-r1/native-b/runmon.csv", "runs/I62/smoke-two-body-r1/smoke.json", "runs/I62/smoke-two-body-r1/native/run.log", "runs/I62/probe-j2-r1/memory.csv", "runs/I62/baseline-6k-r1/native-a/exit.json", "builds/V11-Ada/executables.sha256"]
---

# Native three-body reference repeats

## Plan and receipts

Follow [[FIX-RIB-MB6K]]. Fix all settings and run the identical n3/j2 native Ada executable twice from the same numbered consensus checkpoint; require real convergence, original half labels, active subtraction scope, and six finite corrected masked first-crossing values per repeat. Require all six absolute repeat differences ≤0.10 Å. `native-a` is the reference, `native-b` the repeat. Both used the user's mask segmentation at a resampled grid and `--reconstruct_subtracted_bodies`. No performance candidate.

The 360-pixel n3/j4 attempt ended via SIGKILL in expectation 2 (status 137); the bounded n3/j2 diagnostic passed two updates but approached the host memory budget. The 288-pixel stage preserved particle identities and half assignments and kept the field of view. Resized mask support intersections (LSU–SSU / LSU–head / SSU–head) were 19,194 / 1,035 / 10,169 voxels; the ordinary overlap variants remained enabled. The two-body smoke exited 0 and wrote four verified independent half-maps; the earlier three-body smoke is [[EXP-I62-MASK-SMOKE]]. The alternate `--unsubtracted-reconstruction` one-update replay at the frozen 288 grid also exited 0 with unchanged half labels, all three body tables and six distinct finite half-maps (`runs/I62/replay-first-update-r1/`). No alternate-mode quality or timing verdict.

Both 288-pixel runs exited 0 with native convergence and final joined expectation 14. Both followers reported 39,000 direct-scored particles and no A2 batches (13 expectations × 3,000 particles). There were 12 independent expectations; numbered checkpoint 13 was the all-fixed update with no expectation. Both runs fixed the head, then the SSU body, then the LSU at the same recorded updates (6, 11, 13), with the same work-grid schedule. The native likelihood path necessarily subtracts other bodies for active targets (`src/acc/acc_ml_optimiser_impl.h:1192–1317`); stage attribution belongs to [[I63]]. Postprocessed each body's final independent unfiltered pair; RELION saved the two half accumulators prior to joining (`src/ml_optimiser_mpi.cpp:4436–4440,4524–4531,3819–3853`). Verified all final half-map hashes and that input/restart manifests still verify. Timing receipts: 2544.05 s and 2552.05 s (0.31% repeat spread), not a speedup; AC was online in every monitor sample.

## Corrected masked FSC (Å)

| Body | A · 0.143 / 0.5 | B · 0.143 / 0.5 | B−A · 0.143 / 0.5 | Mean FSC Δ (shells 60–120) | 0.10 Å / strict |
|---|---:|---:|---:|---:|---|
| LSU | 4.12136 / 6.57188 | 4.15978 / 6.57444 | +0.03843 / +0.00256 | +0.00005 | PASS / FAIL |
| SSU body | 4.76896 / 8.04215 | 4.77525 / 8.02327 | +0.00629 / −0.01888 | +0.00034 | PASS / PASS |
| SSU head | 8.88292 / 30.54095 | 8.85839 / 30.53185 | −0.02453 / −0.00910 | +0.00299 | PASS / FAIL |

Final corrected LSU and SSU-body curves have one downward crossing of each threshold. The SSU head had nine in-run 0.5 warning messages in each repeat; both final corrected head curves also recross each threshold (two downward crossings of 0.143 and four of 0.5). The prespecified first downward crossings reproduce; this accepts the fixture for engineering comparisons, not a unique or high-resolution head-resolution interpretation. Retain full curves and alternatives in the report, without selecting a more favorable crossing or tightening the mask to force a result.

## Reporting failure and recovery

The campaign wrapper returned 1 **after** both refinements and all six postprocessing jobs succeeded. The shared FSC plotting CLI tried to load numbered optimizer metadata in a body postprocess-only directory. Reproduced the error on saved `body001`, then changed the CLI to resolve a present postprocess STAR before requiring a refinement trajectory. Retested body-only plotting, the prior consensus postprocess layout and numbered gold-standard lookup. Regenerated all tables/plots in `reports-r2` from unchanged saved results; the earlier partial `reports` directory is retained. The three SVGs each parse with two curves and a difference panel. The report exited 0; no refinements were rerun to fix reporting.
