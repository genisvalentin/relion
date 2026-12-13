---
type: "experiment"
id: "EXP-H5-BLOCK-TREE"
title: "H5: ordered BB1 block tree for order-8+ local priors"
issues: ["[[H5]]"]
kind: "diagnostic"
test_layer: "L2"
fixture_id: "FIX-BG-L2"
policy_id: "POL-GATES"
execution_state: "complete"
quality_verdict: "exact selector; order-8 paired quality and L3 default strict pass"
performance_verdict: "qualified host-selector gain, no end-to-end speedup claimed"
provenance: "measured"
source_shas: ["3701edccc2592562e76692584e1d1fb82933dc52", "188268102e45f6148724f326f46ec271522dd186"]
harness_shas: []
artifact_paths: ["runs/H5/summary-final.json", "runs/H5/screen-final", "runs/H5/host-final", "runs/H5/build-tree.sh", "runs/H5/qualify-tree.sh", "runs/H5/score-tree.py", "runs/H5/postproc-order8.sh", "runs/H5/gpu-qualification/parity-production.log", "runs/H5/gpu-qualification/high-order-parity-expanded.json", "runs/H5/gpu-qualification/C1/order8-gate.txt", "runs/H5/gpu-qualification/D2/order8-gate.txt", "runs/H5/gpu-qualification/L3/cand1/gate.txt", "runs/H5/gpu-qualification/L3/cand2/gate.txt", "runs/H5/order8-c1-lower-start/C1/order8-gate.txt", "runs/H5/order8-c1-lower-start/parity.json"]
---

# H5 — ordered BB1 block tree

**Decision:** accept on `wp/H5-hierarchical-cull` (tested tree `950d511d77eef436379eeb4153350229cabdea8e`). Enabled by default in that branch for narrow C1/D2 local searches at **coarse order ≥8** with ≥1,024 BB1 blocks and `rmax + cutoff + 1e-5 < π/8`. The leaf test, ascending candidate order, dot/ACOS/Gaussian arithmetic, sum and nearest-direction fallback are unchanged. Broad or unsupported searches and lower orders use the existing paths, including `RELION_BB1_CULL=0` and `RELION_H5_TREE=0` controls. Existing releases and canonical fixtures are unchanged.

## Host screen and measured selector cost

The pinned v11 source used the production HEALPix grids and symmetry reductions, RFLOAT double, GCC 14.2, `-O3 -march=x86-64-v3 -ffp-contract=off`, one pinned performance core on AC. Each screen covered 318 deterministic queries per grid: 256 narrow cases (σ 1–3 coarse steps), seams, near-boundary cases, tiny empty-prior candidates, and a broad control. Separating lazy scratch initialization from flat BB1 and replacing only traversal by an untimed precomputed passing-block list showed material traversal cost at order 8+; this oracle was not used as a performance claim. The real implementation tested three rotated blocks (tagged stock, candidate opt-out, candidate default), each with seven within-process timing samples, no precision/check flags. The percentages are medians of paired per-block improvements, not ratios of pooled medians.

| Symmetry | Coarse order | Screen traversal-removal proxy | Tagged v11 / H5 default (µs per warmed call) | Matched H5 gain vs tag |
|---|---:|---:|---:|---:|
| C1 | 7 | 58.4% | 13.09 / 13.30 | 2.6% (mixed; tree off) |
| C1 | 8 | 82.1% | 36.24 / 10.87 | 70.4% |
| C1 | 9 | 93.4% | 125.45 / 20.21 | 83.6% |
| D2 | 7 | 9.8% | 36.75 / 36.30 | 1.2% (mixed; tree off) |
| D2 | 8 | 27.9% | 61.61 / 49.39 | 16.4% |
| D2 | 9 | 49.4% | 109.58 / 70.41 | 35.7% |

C1 order-8/9 paired improvements ranged 67.3–74.1% / 83.0–84.1%; D2 ranged 15.7–19.9% / 35.1–36.0%. The tagged order-7 path showed no consistent material regression in the final series; an earlier split-loop prototype regressed order 7 and was discarded. Cache build times are in the `GRID` rows and varied with load; steady-state figures exclude construction. Per-grid tree data is bounded by node boxes for the existing mate centroids (roughly 0.13–0.96 MiB of live node/box payload on the tested order-8/9 grids, excluding reserved capacity and the original BB1 cache). No asymptotic timing claim.

The focused test passed 21,504 block selections, including 4,490 that pruned at least one block, also under ASan/UBSan. `RELION_BB1_CHECK=1` compared actual ordered directions, weight bits, unnormalized sum and empty-window nearest direction against a full scan; it engaged at orders 8/9, not 7. In separate real-selector runs, per-case fingerprints of ordered direction/psi IDs and weights matched stock, opt-out and default on 1,908 input queries. The hash is a compact cross-process check, not a substitute for the in-call exact comparison.

## Live CUDA/MPI coverage and limits

A fresh sm_89 CMake build produced `relion_refine` and `relion_refine_mpi` with verified SHA-256 receipts. Each high-order MPI arm was a two-update split-half beta-gal auto-refinement, a deliberately truncated fixture with retained coarse order 8 in both sampling STARs. Separate full-scan shadow runs confirmed engagement and exact selector parity. The normal on/off arms matched 1,000 particle IDs and half assignments, and pose/significant-count changes stayed within the expanded off-repeat envelope for both iterations in C1 and D2. Minimum cross-arm FSC over individual half-maps was **0.999983**. The initial single-repeat gate flagged significant-count drift in the instrumented arm. Expanded controls resolved the C1 exception; D2's instrumented first update retained two count differences of one against at most one count difference in the off controls. The instrumented arm intentionally runs the full scan on every call and is evidence for same-call selector parity only, not a production repeat or timing control. The default arms were scored separately without the instrumentation and passed unchanged pose/count and half-map gates.

- **D2 order-8, 4.5 Å initial filter:** paired strict masked FSC passed after update 2 (Δ0.143 **+0.00049 Å**, Δ0.5 **+0.00002 Å**).
- **C1 order-8, 4.5 Å initial filter:** neither arm's corrected FSC fell below 0.143 (minimum ~0.2085); standard crossing gate returned FAIL for missing crossings. Do not treat this as a strict pass. A separate C1 control/candidate pair with a **10 Å start and no low-resolution half joining**, shared by both arms, retained coarse order 8, reproduced poses, had half-map FSC ≥0.99999999 and passed both strict crossing limits (Δ round to 0.00000 Å).
- **Normal BG L3, default feature settings:** two complete n3/j8 runs passed strict against `baseline_pad1` (Δ0.143 **+0.00014/+0.00050 Å**, Δ0.5 **+0.00068/+0.00069 Å**). That regime does not exercise H5 during normal local updates. Wall 67.0/67.1 s is compatibility evidence, not an H5 speedup.

No validation on the reported 500k ribosome run, native Pascal, other symmetries, or complete order-8+ convergence. The host-stage gain is not credited toward the beta-gal 10× target.
