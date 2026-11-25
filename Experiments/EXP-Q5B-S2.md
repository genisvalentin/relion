---
type: "experiment"
id: "EXP-Q5B-S2"
title: "Q5b slice 2: remaining scalar readbacks (min_diff2 fold, device fine max)"
issues: ["[[Q5b]]"]
kind: "comparison"
test_layer: "L2"
fixture_id: "FIX-BG-L2"
policy_id: "POL-GATES"
execution_state: "planned"
quality_verdict: "pending"
performance_verdict: "pending"
provenance: "measured"
source_shas: ["064384c50ee4a07b52afe60f7fe45fe0dec02542"]
harness_shas: []
artifact_paths: []
---

# Q5b slice 2: remaining scalar readbacks (min_diff2 fold, device fine max)

**Issues:** [[Q5b]]

## Plan (predeclared before any run)

Change: branch `wp/Q5b-s2-scalars` from `opt/int3` @ `0542a97a`. Same-binary control `RELION_SCALAR_BATCH=0`.
- **(a)** `min_diff2` is copied device-to-device into two spare floats at the end of `wdiff2s`, so the end-of-particle readback carries it. This removes one synchronous `cudaMemcpy` per particle.
- **(b)** With exactly one active class (all 3D auto-refines), the fine-pass weight maximum stays on the device: `maxToDevice` → `kernel_exponentiate_ptr` → `update_min_diff2_ptr`. This removes one blocking readback per particle; more than one class falls back to the original.

Both are bitwise by construction (same cub Max, same float/double expressions). Gates as in [[EXP-Q5B-S1]]:
1. build;
2. L2 parity (L5/G3/L4/G2, exact thresholds);
3. engagement (−1 D2H and −1 synchronous copy per particle);
4. L3 screen of 1–2 pairs vs the merged head;
5. 3 cross-binary pairs vs the merged head before merging.

Stop if parity fails, or if the screen is within spread (record as no established gain).

## Run receipts

Pending.

## Comparison and conclusion

Pending.
