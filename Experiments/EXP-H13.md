---
type: "experiment"
id: "EXP-H13"
title: "H13 launch policy, FD3, GPU turns in every iteration and candidate-only shifts: FIX-BG-L3 75.0 -> 68.3 s at --j 8"
issues: ["[[H13]]"]
kind: "comparison"
test_layer: "L3"
fixture_id: "FIX-BG-L3"
policy_id: "POL-GATES"
execution_state: "complete"
quality_verdict: "pass"
performance_verdict: "improved"
provenance: "measured"
paired_n: 2
wall_delta_pct: -9.0
source_shas: ["70f78322342bece4c19e6335a3e27fe558f599c5", "f725571982beab5e10cef281ae8818289ac0f8c0"]
harness_shas: []
artifact_paths: ["runs/H12/chain13.sh", "runs/H12/chain13.out", "runs/H12/h13bab.out", "runs/H12/chain14.sh", "runs/H12/chain14.out", "runs/H12/h13cab.out", "runs/H12/bp8_bench.cu", "runs/H12/ksplit.out", "runs/H12/bpsplit.out", "runs/H12/h10t.out"]
---

# H13 launch policy, FD3, GPU turns and candidate-only shifts: FIX-BG-L3 75.0 -> 68.3 s at --j 8

**Issue:** [[H13]]. Branch `wp/H13` @ `70f78322` (worktree `src/wt/H13`), on `opt/int10` @ `52845764`.

## Session 2: H13-S1 + H13-S2 (builds/H13b @ `f7255719`, `runs/H12/h13bab.out`)

base8 = every H13 switch off, turns in local iterations only.

| Arm | Wall (s) | it2 | Global it3-10 | Local it11-20 | throttled s |
|---|---|---|---|---|---|
| base8 | 75.1 / 74.9 | 12.08 / 12.03 | 16.80 / 16.66 | 28.07 / 27.99 | 0.01 / 0.17 |
| cand8 (H13-S1+S2) | 72.1 / 71.9 | 10.71 / 10.66 | 16.93 / 16.85 | 26.66 / 26.47 | 0.06 / 0.22 |
| cand8 FD3 off | 73.1 | 12.08 | 16.88 | 26.33 | 0.02 |
| cand8 host loops off | 72.1 | 10.65 | 16.92 | 26.54 | 0.12 |
| cand8 + turns every iteration | 70.3 | 10.13 | 16.10 | 26.50 | 0.00 |
| cand12 | 72.4 | 11.09 | 17.31 | 26.33 | 6.08 |

## Session 3: defaults incl. H13-S3 and H13-S4 (builds/H13c @ `70f78322`, `runs/H12/h13cab.out`)

base8 = all H13 switches off and `RELION_H10_TURNS=3`.

| Arm | Wall (s) | it2 | Global it3-10 | Local it11-20 | throttled s |
|---|---|---|---|---|---|
| base8 | 75.1 / 74.9 | 12.06 / 12.04 | 16.93 / 16.79 | 28.22 / 28.03 | 0.27 / 0.07 |
| cand8 | 68.2 / 68.4 | 10.13 / 10.13 | 15.49 / 15.67 | 24.99 / 25.23 | 0.00 / 0.00 |
| cand8 shift list off | 70.4 | 10.11 | 16.12 | 26.48 | 0.00 |
| cand8 turns local only | 69.3 | 10.64 | 15.93 | 25.22 | 0.39 |
| cand12 | 68.7 | 10.15 | 16.26 | 25.04 | 0.00 |

## Gates and L2 parity

Gates (POL-GATES, one-sided 0.10 A at 0.143 and 0.5): every arm passes vs the session base and every cand arm vs the pinned v1 baseline; strict also passes.

FD3 mode 2 bitwise check: FD3_CHECK ok on L5 (20,256 scores), G3 (34,624), RE2 (5,146,944); poses identical with FD3, host loops and shift list each on vs off (L5, G3, RE2).

## Attribution and conclusion

- FD3 -1.4 s in it2 and +0.2 s in the local loop; host loops neutral; turns in every iteration -1.1 s; candidate-only shifts -2.2 s (local -1.5 s, global -0.6 s).
- FIX-BG-L3 **68.2-68.4 s at `--j 8` = 8.79-8.81x** vs the pinned v1 baseline 601.0 s (same session base 75.0 s); `--j 12` not faster.
