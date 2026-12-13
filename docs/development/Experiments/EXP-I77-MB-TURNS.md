---
type: "experiment"
id: "EXP-I77-MB-TURNS"
title: "I77: H10 GPU turns in multi-body iterations (screen on v11, decision on opt/int14)"
issues: ["[[I77]]"]
kind: "comparison"
test_layer: "L2"
fixture_id: "FIX-RIB-MB6K"
policy_id: null
execution_state: "complete"
quality_verdict: "not-scored; turn policy does not change results, L3 gates in EXP-INT14-MB"
performance_verdict: "faster; no turns -15.6 s U1 / -72.0 s U12 on v11, -10.9 s U1 / -8.8 s U12 / +2.3 s (+0.3%, neutral) J14 on opt/int14"
provenance: "measured"
source_shas: ["5897ed9d0039444a38ad37890d32153539950e64", "8a939ec64156d0493dafc96ab2bdef4037932b91", "8225086f42573a96419b066fbb8d98938b68f651"]
artifact_paths: ["runs/I77/screen-r1/summary.md", "runs/I77/screen-r1/summary.json", "runs/I77/summarize.py", "runs/INT14/ab-r1/summary.md", "runs/INT14/ab-r1/summary.json"]
---

# I77: H10 turns for multi-body loops

## Screen on v11

Same binary `builds/V11-Ada`; P = default turns, H = `RELION_H10_TURNS=0`; order P, H, H, P (`runs/I77/screen-r1`). Update wall from the run's own STARs, AC power, PTX JIT on, no I49 fallback.

| point | P update s | H update s | delta |
|---|---|---|---:|
| U1 | 95.1, 94.8 | 80.3, 78.4 | −15.6 s (−16.4%) |
| U12 | 180.1, 182.8 | 109.5, 109.4 | −72.0 s (−39.7%) |

The J14 screen on v11 was not run: [[I66]] removes most of J14's host work, so the J14 decision was taken on opt/int14 instead.

## Decision arms on opt/int14

`builds/INT14` @ `8225086f` contains `wp/I77-mb-turns`: no turns when `nr_bodies > 1` unless `RELION_H10_TURNS` is set. M = default; MT = `RELION_H10_TURNS=2` (v12 turns). Interleaved with the other opt-outs (`runs/INT14/ab-r1`).

| point | M update s | MT update s | delta |
|---|---|---|---:|
| U1 | 68.6, 67.7 | 79.3, 78.7 | −10.9 s (−13.8%) |
| U12 | 24.4, 24.4 | 33.4, 33.0 | −8.8 s (−26.5%) |
| J14 | 670.4, 672.3 | 669.3, 668.9 | +2.3 s (+0.3%) |

## Conclusion

Concurrent follower loops win wherever multi-body loops are host-bound (orders 4–7, any number of active bodies). They are neutral in the GPU-bound joined Nyquist pass. The default rule (`nr_bodies > 1` ⇒ no turns) needs no per-iteration criterion. Single-body behaviour is unchanged by construction: the rule tests `nr_bodies`, and any explicit `RELION_H10_TURNS` keeps its old meaning.
