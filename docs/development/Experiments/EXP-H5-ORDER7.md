---
type: "experiment"
id: "EXP-H5-ORDER7"
title: "H5: coarse order-7 C1 and D2 selector trial"
issues: ["[[H5]]"]
kind: "comparison"
test_layer: "L3"
fixture_id: "FIX-BG-L3"
policy_id: "POL-GATES"
execution_state: "complete"
quality_verdict: "exact same-call selector; pose replay within expanded repeat spread; all 12 full BG runs strict pass"
performance_verdict: "qualified warmed host-stage gain; no attributable 10x or full-refinement performance credit"
provenance: "measured"
paired_n: 3
wall_delta_pct: -0.90
source_shas: ["3701edccc2592562e76692584e1d1fb82933dc52", "188268102e45f6148724f326f46ec271522dd186", "c9ba5551c0455c9bfc77c78644af31d5f2ad9de4"]
artifact_paths: ["runs/H5/order7/host.py", "runs/H5/order7/red/C1-7-check.txt", "runs/H5/order7/host-r1/summary.json", "runs/H5/order7/host-r1/inputs.json", "runs/H5/order7/build.sh", "builds/H5Order7/source.sha", "builds/H5Order7/executables.sha256", "runs/H5/order7/check-small.sh", "runs/H5/order7/mpi-r1/high-order-parity.json", "runs/H5/order7/mpi-r1/fsc.log", "runs/H5/order7/check-repeat.sh", "runs/H5/order7/mpi-repeat-r1/pose.json", "runs/H5/order7/l3.sh", "runs/H5/order7/report.py", "runs/H5/order7/l3-r1/summary.json", "runs/H5/order7/l3-r1/check/engagement.txt", "runs/H5/order7/l3-r1/gate-pinned.txt", "runs/H5/order7/l3-r1/reports", "runs/H5/order7/l3-r1/deleted.tsv", "runs/H5/order7/probe-breadth.py", "runs/H5/order7/breadth-r1/inputs.json", "runs/H5/order7/breadth-r1/summary.json"]
---

# H5 at coarse order 7

Isolated trial `wp/H5-order7` @ `c9ba5551` (tree `1b8b928ba07bbc4d3ec104f99abc1fe8cc19d759`). Widen only the H5 tree dispatch to order 7 (including the D2 grid with 771 blocks); retain the conservative narrow query cutoff, identical leaf/likelihood arithmetic and full-scan fallback. `RELION_H5_ORDER7=0` restores the order-8+ policy in the same executable. `RELION_H5_TREE=0` remains the all-orders opt-out. No release is modified by the trial.

## Host selector

The pre-change binary failed the new engagement assertion at coarse order 7. The trial engages, passes `RELION_BB1_CHECK=1` against the same-call full scan, and produces identical ordered ID/weight fingerprints in the stock, order-7 opt-out and trial paths, for all 318 queries per symmetry. Representative warmed timings are medians of three rotated process blocks; each block's time is the median of seven in-process samples over the same 256 narrower queries.

| Symmetry | Retained BB1 blocks | Stock v11 (µs) | Same binary flat (µs) | Tree (µs) | Paired saving vs flat (range) |
|---|---:|---:|---:|---:|---:|
| C1 | 3,072 | 13.72 | 16.41 | 8.27 | 42.9–50.4% |
| D2 | 771 | 37.05 | 37.65 | 34.89 | 5.4–10.9% |

Against stock the paired selector-time savings are 32.9–46.5% (C1) and 5.5–7.9% (D2). Whole direction-cache build medians with tree off/on were 30.85/36.52 ms for C1 and 22.43/23.83 ms for D2; these include pre-existing cache work and are not isolated tree-build timings. At order 7 the D2 global BB1 radius was 0.2991 rad, versus 0.0572 in C1; the larger bound weakens culling, and the smaller retained grid offers fewer centroid tests to avoid.

## CUDA/MPI and 10× goal

Native sm_89 serial and MPI executables built and passed SHA-256 receipts. Both 1,000-particle C1/D2 two-update trials engaged coarse order 7, passed the same-call check, and passed strict masked FSC (both crossing deltas round to 0.00000 Å). The initial two-update gate exited 1: one D2 pose changed in update 2 (rot 0.176°, tilt 0.169°) against zero in the first off repeat. Significant counts matched and minimum D2 update-2 cross-arm half-map FSC was 0.9999999968. Four more independently executed same-seed off controls reproduced the exact changed pose for the same particle; the five off controls had 0/2/1/2/1 differing poses against the original off run. The expanded production gate passed both updates. Retain the initial failure and its resolution; neither production repeat variation nor matched FSC replaces the exact same-call gate.

All full D2 beta-gal arms ran 21 expectations on AC with matched coarse/fine schedules. The untimed same-call check confirmed H5 dispatch at coarse order 7 (771 blocks); this is updates 18–20 and the final joined pass. No check-arm timing is counted. At j8 the three scored pairs had 6.76–8.37 start load, 53–57 °C GPU temperature during sampling and no sampled cgroup CPU throttling. Both FSC crossings and the shell-band mean passed strict in all five pairs and all 12 runs against the frozen reference.

| Pair | Threads per rank | Flat wall (s) | Tree wall (s) | Δ wall (s) | Δ E-step in updates 18–20 (s) |
|---|---:|---:|---:|---:|---:|
| 1 | 8 | 66.9 | 66.3 | −0.6 | −0.023 |
| 2 | 8 | 67.9 | 66.6 | −1.3 | −0.043 |
| 3 | 8 | 66.9 | 66.4 | −0.5 | −0.157 |
| screen | 12 | 67.8 | 68.2 | +0.4 | +0.022 |
| screen | 16 | 70.4 | 70.3 | −0.1 | +0.077 |

The j8 paired median wall change is −0.90%, within the 1.0 s flat repeat range. The smaller order-7 E-step deltas and variable joined-pass and pre-order-7 timings do not support attributing the full observed wall delta to H5. The tree's 66.4 s median is **9.05×** against 601.0 s, **6.3 s short** of the 60.1 s goal in this session; the historical 64.2 s best remains unchanged. Deleting even the whole flat selector at the isolated D2 host cost would correspond to about 0.68 s of serial work across those four passes, not a measured wall bound. Use the host gain and exactness to qualify the guarded order-7 branch, not as a new full-refinement speedup or a release change. The j12/j16 single pairs do not change the j8 layout decision.

Per-iteration reports for all 12 arms and FSC curves are under `runs/H5/order7/l3-r1/reports`; the joined pass has no printed expectation timer and is excluded from the E-step column. The report generator initially failed on an optional `angular_step` field; it was corrected to use actual sampling records and regenerated from the preserved runs without rerunning refinements.

![[h5-order7-fsc.svg]]

## Prior-width follow-up

`runs/H5/order7/probe-breadth.py` reuses the same real selector source from `c9ba5551` on 96 fixed centres per case. It varies only the angular prior width: one coarse step, and effective BB1 caps at 90%, 99%, and 101% of the existing π/8 H5 limit. Exact ordered selection passed against the same-call full scan in all 16 cases; the 101% cases never entered H5. The timings are warmed, on AC, three alternating flat/tree pairs on performance core 4, and exclude tree construction. Some nominally non-engaging timing deltas were large (D2 order 7 had −10.7% median with neither arm taking H5); do not declare a regression or benefit of that size from a marginal screen cell. See `runs/H5/order7/breadth-r1/{inputs.json,summary.json}` and its individual process logs.

| Symmetry | Coarse order | One-step median H5 vs flat | Median at 90% cap | Median at 99% cap | Leaf block fraction visited at 90% |
|---|---:|---:|---:|---:|---:|
| C1 | 7 | −53.9% | −9.8% | +1.3% | 10.68% |
| D2 | 7 | −3.7% | +3.0% | −2.9% | 42.30% |
| C1 | 8 | −75.0% | −6.1% | −3.6% | 6.96% |
| D2 | 8 | −21.1% | −4.9% | −10.9% | 28.10% |

The guard is on the angular prior/window geometry **before scoring**. A broad posterior inside a tight cap cannot enlarge H5's traversal. H5 can do more work for a wider prior even before it hits the cap fallback; the margin shrinks as a bigger fraction of the tree survives. Near-cap differences at order 7 are not robust enough to choose a runtime policy. At order 8 a real narrow-prior win is established, not a guarantee for every workload or machine. Decision: keep the existing narrow order-8+ candidate, keep the order-7 trial branch unpromoted, and don't add a per-pass timer to select these marginal cases.
