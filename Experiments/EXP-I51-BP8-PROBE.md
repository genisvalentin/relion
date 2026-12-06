---
type: "experiment"
id: "EXP-I51-BP8-PROBE"
title: "I51: capture-off/on and standalone BP8 input replay on opt/int11"
issues: ["[[I51]]"]
kind: "diagnostic"
test_layer: "L2"
fixture_id: "FIX-BG-L2"
policy_id: "POL-GATES"
execution_state: "complete"
quality_verdict: "scoped-bp-input-replay"
performance_verdict: "not-scored"
provenance: "measured"
source_shas: ["442e4d98002a4cae99227d09f1384d97649fd267"]
harness_shas: ["442e4d98002a4cae99227d09f1384d97649fd267"]
artifact_paths: ["runs/BacklogReview-20261206/probe_backlog.sh", "runs/BacklogReview-20261206/I51/receipt.txt", "runs/BacklogReview-20261206/I51/L5/compare.out", "runs/BacklogReview-20261206/I51/G3/compare.out", "runs/BacklogReview-20261206/I51/L5/cap/bp.dump", "runs/BacklogReview-20261206/I51/G3/cap/bp.dump", "runs/BacklogReview-20261206/I51/L5/replay.out", "runs/BacklogReview-20261206/I51/G3/replay.out"]
---

# I51: one captured BP8 input replay per regime

**Issue:** [[I51]]. Tested `builds/H14b` (`442e4d98`) with the pinned L5 and G3 one-iteration fixtures, single GPU and worker. Both capture-off and capture-on (`RELION_BP8_DUMP_AT=40`) runs returned zero in both regimes. For all 1,000 rows per regime, pose, offsets, and significant-count fields were identical off/on. Only pmax, likelihood and normalization differed. There is no full-map or numerical equivalence claim for those fields.

Built the repository's `tests/bp8_replay.cu` at the same revision as a native sm_89 executable. Replayed one recorded input per regime, using one orientation range in the standalone BP8 call. Both CUDA synchronizations returned success. BP8 and the tiled replay agreed on nonzero support for real, imaginary and weight volumes; the table gives the largest relative RMS over those three arrays.

| Regime | Tiled repeat vs tiled | BP8 vs tiled | Support differences |
|---|---:|---:|---:|
| L5 | 3.08e−8 | 3.74e−8 | 0 |
| G3 | 2.11e−8 | 2.78e−8 | 0 |

The existing dump is useful for sampled BP kernel-input replays. It does not record a production output, the weighted-average producer/consumer boundary, destination identity across particles/classes, or stream and launch policy. It cannot qualify wavg fusion or orientation sharing. No timing or integration credit.
