---
type: "experiment"
id: "EXP-I67-REFPREP"
title: "I67: fused multi-body mask x reference + COM translation on the --j host threads"
issues: ["[[I67]]"]
kind: "comparison"
test_layer: "L2"
fixture_id: "FIX-RIB-MB6K"
policy_id: null
execution_state: "complete"
quality_verdict: "not-scored; prepared maps bitwise identical, L3 gates in EXP-INT14-MB"
performance_verdict: "faster; U1 -1.7 s per update (-2.5% of the INT14 update), n=2"
provenance: "measured"
source_shas: ["be5401c672e8a6c5d0b90ca2c37842b783930150", "8225086f42573a96419b066fbb8d98938b68f651"]
artifact_paths: ["runs/INT14/check-r1", "runs/INT14/ab-r1/summary.md", "runs/INT14/ab-r1/summary.json"]
---

# I67: host reference preparation for body projectors

## Change

`wp/I67-mb-refprep` (from v12), `MlModel::setFourierTransformMaps`: `i67MaskTranslate` writes `selfTranslate(Iref[ibody] * masks_bodies[iclass], -com, DONT_WRAP)` in one pass, with output rows split over the `--j` host threads.

- **Exactness:** each row uses applyGeometry's per-row start expression and increments. Each corner product is formed where it is read, so it equals the product array's value.
- **Effect:** no product array, no copy, and no single-threaded interpolation per PPref entry.
- **Opt-out:** `RELION_I67_REFPREP=0`.
- **Check mode:** `=2` runs both and aborts unless the maps (values and origin) are identical.

## Receipts

- **Same-call check:** all 9 PPref entries (3 bodies + 6 overlap variants) on both followers were identical at U1 (MK), U12 and J14 (MC) (`runs/INT14/check-r1`).
- **Timing** (`runs/INT14/ab-r1`, same binary):

  | point | all on (M) | stock preparation only (MR, `RELION_I67_REFPREP=0`) | delta |
  |---|---|---|---:|
  | U1 | 68.6, 67.7 | 70.0, 69.7 | −1.7 s |

## Conclusion

Exact, with a small gain. The follower set-up still prepares and uploads all 9 entries when targets are fixed, although by the overlap pointers 6 of 9 are unreferenced at U12 and 3 of 9 at U7. Skipping those belongs to [[I75]]. The CUDA volume preparation in the issue's design is not needed for this gain.
