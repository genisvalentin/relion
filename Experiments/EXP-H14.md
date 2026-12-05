---
type: "experiment"
id: "EXP-H14"
title: "H14 device-resident particle images and device shell sums: FIX-BG-L3 68.5 -> 66.3 s at --j 8 (9.07x)"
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
wall_delta_pct: -3.2
source_shas: ["84125f476e7ee295974c431d1636aeaf60c2c5eb"]
harness_shas: []
artifact_paths: ["runs/H12/chain15.sh", "runs/H12/chain15.out", "runs/H12/h14ab.out", "runs/H12/h14chk.out", "runs/H12/h14l2chk.out", "runs/H12/h14l2.out", "runs/H12/xfer_bench.cu"]
---

# H14 device-resident particle images and device shell sums: FIX-BG-L3 68.5 -> 66.3 s at --j 8 (9.07x)

**Issue:** [[H13]]. Branch `wp/H14` @ `442e4d98` (worktree `src/wt/H14`, stacked on `wp/H13`); A/B build `builds/H14a` @ `84125f47`.

## Why

- PCIe measured at 6.1-6.6 GB/s for pageable and pinned alike (`runs/H12/xfer_bench.cu`), so the cost is bytes, not pinning.
- Per local particle the raw image was 256 KB H2D and the wdiff2s about 250 KB D2H.

## FIX-BG-L3 A/B (builds/H14a @ `84125f47`, `runs/H12/h14ab.out`)

base8 = `RELION_H14_IMGCACHE=0` `RELION_H14_WDIFF=0`.

| Arm | Wall (s) | it2 | Global it3-10 | Local it11-20 |
|---|---|---|---|---|
| base8 | 68.5 / 68.4 | 10.20 / 10.05 | 15.49 / 15.56 | 25.31 / 25.25 |
| cand8 | 66.4 / 66.1 | 10.12 / 10.05 | 14.66 / 14.58 | 24.21 / 24.18 |
| cand8 image cache off | 67.9 | 10.13 | 15.31 | 25.05 |
| cand8 device sums off | 66.8 | 10.02 | 14.87 | 24.31 |
| cand12 | 67.3 | 10.08 | 15.82 | 24.07 |
| cand16 | 70.4 | 10.13 | 18.74 | 24.22 |

No throttling in any arm.

## Gates and checks

- Gates: all pass (session and v1, strict too).
- L2 with `RELION_H14_WDIFF=2` compared every particle's device shell sums with the host sums (L5, G3, RE2; no mismatch); poses identical with the defaults vs both off (L5, G3, RE2).
- L3 verification run with `RELION_H14_IMGCACHE=2` `RELION_H14_WDIFF=2` (`runs/H12/h14chk.out`): 32,768+ cache hits compared bitwise and 32,768+ particles' sums checked, 0 mismatches; slots rank 1 2279 of 2279 particles (570 MB), rank 2 2222 of 2222 (556 MB); every particle hits from iteration 2 on.

## Conclusion

- Image cache -1.5 s, device sums -0.4 s; FIX-BG-L3 **66.1-66.4 s at `--j 8` = 9.05-9.10x** vs 601.0 s.
- More threads slow the global iterations (j12 +1.2 s, j16 +4.1 s in it3-10) while the local loop is flat: next step is an API census of the global iterations at j8 vs j16.
