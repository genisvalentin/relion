---
type: "experiment"
id: "EXP-H5-ORDER7"
title: "H5: coarse order-7 C1 and D2 selector trial"
issues: ["[[H5]]"]
kind: "comparison"
test_layer: "L3"
fixture_id: "FIX-BG-L3"
policy_id: "POL-GATES"
execution_state: "running"
quality_verdict: "host same-call exactness passes; CUDA/MPI gates in progress"
performance_verdict: "host-stage gain; no full-refinement timing verdict yet"
provenance: "measured"
source_shas: ["3701edccc2592562e76692584e1d1fb82933dc52", "188268102e45f6148724f326f46ec271522dd186", "c9ba5551c0455c9bfc77c78644af31d5f2ad9de4"]
artifact_paths: ["runs/H5/order7/host.py", "runs/H5/order7/red/C1-7-check.txt", "runs/H5/order7/host-r1/summary.json", "runs/H5/order7/host-r1/inputs.json", "runs/H5/order7/build.sh", "builds/H5Order7/source.sha", "builds/H5Order7/executables.sha256", "runs/H5/order7/check-small.sh", "runs/H5/order7/l3.sh", "runs/H5/order7/report.py"]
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

Native sm_89 serial and MPI executables built and passed SHA-256 receipts. Both 1,000-particle C1/D2 two-update trials engaged coarse order 7, passed the same-call check, and passed strict masked FSC (both crossings agree to printed 0.00001 Å precision). One of 1,000 D2 poses changed at iteration 2 (rot +0.176° and tilt +0.169° in absolute magnitude) against zero in the first off repeat. Its paired reconstruction has minimum per-half-map FSC 0.9999999968, and significant counts matched. The original pose gate is retained as failed pending four further same-seed off controls; do not conflate production replay noise with selector parity. The complete matched D2 beta-gal on/off campaign is running. Historically the normal trajectory invokes the order-7 selector only in the last three numbered updates plus the joined pass. At the isolated D2 flat cost, deleting the entire selector for all four passes corresponds to about 0.68 s of serial host work (not a measured live-path bound); deleting only the measured tree delta corresponds to ~0.05 s before host concurrency and construction. The historical gap from 64.2 s to 60.1 s is 4.1 s. Count only the forthcoming complete, quality-gated launcher timings toward the goal.
