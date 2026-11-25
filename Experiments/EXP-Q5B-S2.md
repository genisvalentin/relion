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
artifact_paths: ["runs/Q5b2/build", "runs/Q5b2/parity-1", "runs/Q5b2/calls-1", "runs/Q5b2/l3-screen-1"]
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

- **Build** `builds/Q5b2`, receipt `runs/Q5b2/build`: source `064384c5`, native sm_89.
- **Parity** `runs/Q5b2/parity-1`: `OFF_ENV=RELION_SCALAR_BATCH=0`.
- **Engagement** `runs/Q5b2/calls-1`: L5 under `nsys -t cuda`, counts only.
- **Screen** `runs/Q5b2/l3-screen-1`: control `builds/Q5b`, whose `src/` is identical to `opt/int3` @ `0542a97a`.

## Comparison and conclusion

Pending.

<!-- relopt:begin parity -->
| regime | ang p95 (°) | frac >1° | shift max (Å) | |Δpmax| max | |ΔLL| max | nr-sig ratio min/max | map FSC min | verdict |
|---|---|---|---|---|---|---|---|---|
| L5 | 0.000 | 0.0000 | 0.000 | 4.74e-04 | 0.100 | 1.0000/1.0000 | 1.0000000 | PASS |
| G3 | 0.000 | 0.0000 | 0.000 | 1.21e-04 | 0.000 | 1.0000/1.0000 | 1.0000000 | PASS |
| L4 | 0.000 | 0.0000 | 0.000 | 1.53e-04 | 0.001 | 1.0000/1.0000 | 1.0000000 | PASS |
| G2 | 0.000 | 0.0000 | 0.000 | 4.10e-05 | 0.000 | 1.0000/1.0000 | 1.0000000 | PASS |

Thresholds: `fixtures/thresholds_pad1.json` exact_thresholds per regime. Overall: **PASS**
<!-- relopt:end parity -->

<!-- relopt:begin summary -->
**Gate 1 (build): PASS.**

**Gate 2 (L2 parity): PASS** in all four regimes. Poses and shifts are identical, significant-sample counts match for every particle, and map FSC is 1.0000000. L5 |Δpmax| 4.74e-4 is at the repeat floor (4.5e-4), under the 1e-3 limit; |ΔLL| 0.100 equals the floor.

**Gate 3 (engagement): PASS.** On L5 (1,000 particles): D2H 13,005 → 11,005 (−2 per particle), D2D 2,001 → 3,001 (+1, the `min_diff2` fold), blocking sync/synchronous-copy records 11,028 → 9,028 (−2 per particle).

**Gate 4 (L3 screen vs merged head):** running.
<!-- relopt:end summary -->

