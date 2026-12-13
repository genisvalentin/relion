---
type: "experiment"
id: "EXP-D4-TRACE"
title: "D4 step 1 (offline): particle x update traces of the native BG, HA and RIB trajectories"
issues: ["[[D4]]"]
kind: "diagnostic"
test_layer: "L3"
fixture_id: "FIX-BG-L3"
policy_id: "POL-GATES"
execution_state: "planned"
quality_verdict: "n/a"
performance_verdict: "n/a"
provenance: "measured"
source_shas: ["4e887dad5ff687026b694d3d907019fd2d065739"]
harness_shas: []
artifact_paths: ["runs/D4/trace-native", "runs/D0/traj-bg-head-1", "runs/D0/traj-ha50k-head-1", "runs/EMPIAR-10028/baseline-30k-r1"]
---

# D4 step 1 (offline): particle x update traces of the native BG, HA and RIB trajectories

**Issues:** [[D4]]

## Plan (predeclared before any run)

[[D4]] work package step 1, offline part. No new run. Inputs are the saved per-iteration STARs of the native trajectories: BG `runs/D0/traj-bg-head-1` (N 4501, D2, D = 200 Å), HA `runs/D0/traj-ha50k-head-1` (N 50000, C3, D = 180 Å), RIB `runs/EMPIAR-10028/baseline-30k-r1` (N 30000, C1, D = 360 Å, older build).
- **Tool:** `tests/d4_trace.py` (harness worktree). It writes a joined particle × update dataset (`*.npz`: half, optics, defocus, pose, shift, symmetry-aware Δθ in rad, Δshift, edge ratio, pmax, n_sig, logL, view bin) and a per-update summary (`*.json` / `*.md`).
- **Per-update fields:** order, coarse step, d_align = 2·apix·box / current_size (source: `rlnCurrentImageSize`), d_model, q = (D/2)·step/d_align.
- **Not available from STARs:** posterior mass by common parent, competing modes and within-mode spread. These need the instrumented diagnostic run.

## Run receipts

`runs/D4/trace-native/{bg,ha,rib}.{npz,json,md}`.

## Comparison and conclusion

**Readings (discovery; not predeclared).**
- **Scale indicator:** all three global phases run at q ≈ 5–8.
  - The coarse step blurs the particle edge by 5–8 resolved details at the actual alignment bandwidth (d_align ≈ 4.8 / 4.8 / 5.9 Å).
  - Median per-update displacement is 4.1–4.9° (edge ratio 1.5–2.6) and does **not** shrink across order-2 repeats.
  - Most particles hop between neighbouring cells every update, so the order-2 grid cannot localise them at that bandwidth.
  - q roughly halves at each step-down; edge ratios fall below 1 at order 3–4.
- **Large-jump cohort** (Δθ > 30°, and "persist" = also > 30° in the previous update):

| Specimen | Order 2 | Order 3 |
|---|---|---|
| BG | 43% (it02) → 25% → **1.8% (it04)** → 0.4–0.8% | 0.5%, 0.0% |
| HA | 42% → 37% → 17% → 12% → 14% (persist 4–8%) | **13.7 → 9.6 → 6.9 → 5.9 → 5.8%** (persist 2–3%) |
| RIB | 22% → 18% → 7.5% → … → **2.6% (it14)**, slow monotone decline (persist ≈ 2%) | 1.5–2.3% |

- **Interpretation (hypothesis for D4 step 3):** whether another global update is useful seems to track the **mode-switching cohort**, not median pose jitter.
  - BG's cohort is gone by it04: its repeats are jitter, and advance5 was safe ([[EXP-D0-FORK-BG]]).
  - HA still resolves a 6–10% cohort at order 3: the update slice 2 skipped and lost ([[EXP-D2-S2]]).
  - RIB's cohort declines slowly while its FSC creeps: the updates slice 3 cut ([[EXP-D2-S3-RIB]]).
  - The slice-3 statistic (mean Δθ) mixes jitter with jumps, and slice 4's equal-weight and pmax-weighted votes did the same.
- **Caveats:**
  - This was found after looking at all three specimens, **including the ribosome reserved for testing a frozen rule**. A rule frozen from it needs a fresh, independent check: a new specimen, or at least the live D4 pair outcome, not this trajectory.
  - Δθ > 30° is a proxy for mode switches. The posterior-mass-by-parent readout from the instrumented run must confirm that these are competing modes, not coverage noise.
  - The RIB trajectory comes from an older build. Its first 8 updates are identical to the current head ([[EXP-D2-S3-RIB]]).

Pending.

<!-- relopt:begin bg -->
| iter | order | d_align_A | d_model_A | q | dtheta_deg_median | dtheta_deg_p90 | edge_ratio_median | edge_ratio_p90 | frac_edge_gt1 | frac_edge_gt1_view_min | frac_edge_gt1_view_max | pmax_median | nsig_median |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 1 | 2 | 19.9 | 53.1 | 1.31 | — | — | — | — | — | — | — | 1 | 1 |
| 2 | 2 | 8.38 | 12.7 | 3.12 | 22.3 | 68.9 | 4.64 | 14.3 | 0.934 | 0.86 | 1 | 0.0256 | 237 |
| 3 | 2 | 8.61 | 9.95 | 3.04 | 11.4 | 60.9 | 2.31 | 12.3 | 0.846 | 0.677 | 1 | 0.317 | 8 |
| 4 | 2 | 4.98 | 9.1 | 5.26 | 4.45 | 8.71 | 1.56 | 3.05 | 0.963 | 0.865 | 1 | 0.891 | 3 |
| 5 | 2 | 4.76 | 9.37 | 5.51 | 4.12 | 7.86 | 1.51 | 2.88 | 0.88 | 0.308 | 1 | 0.99 | 2 |
| 6 | 2 | 4.83 | 9.1 | 5.42 | 4.39 | 7.67 | 1.59 | 2.77 | 0.866 | 0.67 | 1 | 0.99 | 2 |
| 7 | 2 | 4.76 | 8.85 | 5.51 | 4.36 | 7.46 | 1.6 | 2.74 | 0.962 | 0.819 | 1 | 0.973 | 2 |
| 8 | 2 | 4.69 | 9.1 | 5.59 | 4.2 | 7.84 | 1.57 | 2.92 | 0.963 | 0.873 | 1 | 0.993 | 2 |
| 9 | 3 | 4.76 | 7.58 | 2.75 | 3.39 | 5.94 | 1.25 | 2.18 | 0.658 | 0.507 | 1 | 0.728 | 6 |
| 10 | 3 | 4.31 | 7.58 | 3.04 | 2.08 | 3.6 | 0.842 | 1.46 | 0.356 | 0 | 0.593 | 0.944 | 2 |
| 11 | 4 | 4.31 | 6.63 | 1.52 | 1.41 | 2.68 | 0.57 | 1.09 | 0.137 | 0.0538 | 0.373 | 0.782 | 4 |
| 12 | 4 | 3.98 | 6.63 | 1.64 | 1.05 | 1.69 | 0.46 | 0.739 | 0.0338 | 0 | 0.222 | 0.923 | 2 |
| 13 | 5 | 3.98 | 4.83 | 0.822 | 0.635 | 1.14 | 0.278 | 0.501 | 0.00978 | 0 | 0.0449 | 0.766 | 3 |
| 14 | 5 | 3.25 | 4.62 | 1.01 | 0.523 | 0.81 | 0.281 | 0.435 | 0.00333 | 0 | 0.0221 | 0.841 | 2 |
| 15 | 5 | 3.15 | 4.62 | 1.04 | 0.499 | 0.797 | 0.276 | 0.441 | 0.00444 | 0 | 0.0207 | 0.839 | 2 |
| 16 | 6 | 3.15 | 4.62 | 0.519 | 0.306 | 0.527 | 0.169 | 0.291 | 0.000889 | 0 | 0.00629 | 0.621 | 2 |
| 17 | 6 | 3.15 | 4.62 | 0.519 | 0.228 | 0.387 | 0.126 | 0.214 | 0.000444 | 0 | 0.00407 | 0.654 | 2 |
| 18 | 7 | 3.15 | 4.62 | 0.259 | 0.153 | 0.259 | 0.0846 | 0.143 | 0 | 0 | 0 | 0.269 | 6 |
| 19 | 7 | 3.15 | 4.62 | 0.259 | 0.131 | 0.217 | 0.0722 | 0.12 | 0.000222 | 0 | 0.00208 | 0.266 | 6 |
| 20 | 7 | 3.15 | 4.62 | 0.259 | 0.139 | 0.189 | 0.0769 | 0.104 | 0.000222 | 0 | 0.00205 | 0.277 | 6 |
<!-- relopt:end bg -->

<!-- relopt:begin ha -->
| iter | order | d_align_A | d_model_A | q | dtheta_deg_median | dtheta_deg_p90 | edge_ratio_median | edge_ratio_p90 | frac_edge_gt1 | frac_edge_gt1_view_min | frac_edge_gt1_view_max | pmax_median | nsig_median |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 1 | 2 | 16 | 30.5 | 1.48 | — | — | — | — | — | — | — | 1 | 1 |
| 2 | 2 | 7.8 | 16.8 | 3.02 | 22.7 | 88.8 | 4.57 | 17.9 | 0.914 | 0.588 | 1 | 0.545 | 3 |
| 3 | 2 | 6.45 | 9.86 | 3.65 | 14 | 85.7 | 3.41 | 20.9 | 0.895 | 0.802 | 0.976 | 0.221 | 15 |
| 4 | 2 | 5.08 | 9.06 | 4.64 | 6.05 | 63.5 | 1.87 | 19.6 | 0.925 | 0.757 | 1 | 0.442 | 6 |
| 5 | 2 | 4.86 | 8.83 | 4.85 | 5.25 | 40.2 | 1.7 | 13 | 0.886 | 0.688 | 1 | 0.58 | 6 |
| 6 | 2 | 4.79 | 8.83 | 4.92 | 5.6 | 59.7 | 1.84 | 19.6 | 0.889 | 0.628 | 1 | 0.655 | 5 |
| 7 | 3 | 4.79 | 8.38 | 2.46 | 4.49 | 56.1 | 1.47 | 18.4 | 0.739 | 0.618 | 0.934 | 0.484 | 12 |
| 8 | 3 | 4.66 | 8.18 | 2.53 | 2.68 | 27.6 | 0.903 | 9.29 | 0.453 | 0.361 | 0.596 | 0.629 | 4 |
| 9 | 3 | 4.59 | 8.18 | 2.56 | 2.52 | 12.5 | 0.86 | 4.28 | 0.408 | 0.243 | 0.677 | 0.726 | 3 |
| 10 | 3 | 4.59 | 8.18 | 2.56 | 2.54 | 9.66 | 0.867 | 3.3 | 0.409 | 0.269 | 0.602 | 0.727 | 3 |
| 11 | 3 | 4.59 | 8.18 | 2.56 | 2.53 | 10.1 | 0.864 | 3.46 | 0.395 | 0.311 | 0.987 | 0.759 | 3 |
| 12 | 4 | 4.59 | 7.8 | 1.28 | 1.7 | 3.19 | 0.581 | 1.09 | 0.135 | 0.0623 | 0.316 | 0.336 | 7 |
| 13 | 4 | 4.47 | 7.98 | 1.32 | 1.06 | 1.98 | 0.373 | 0.695 | 0.034 | 0.0208 | 0.0571 | 0.412 | 5 |
| 14 | 5 | 4.53 | 7.8 | 0.65 | 0.786 | 1.41 | 0.272 | 0.487 | 0.00798 | 0 | 0.0181 | 0.129 | 17 |
| 15 | 5 | 4.47 | 7.98 | 0.659 | 0.538 | 1.02 | 0.189 | 0.357 | 0.00264 | 0 | 0.00654 | 0.138 | 16 |
| 16 | 5 | 4.53 | 7.98 | 0.65 | 0.537 | 0.913 | 0.186 | 0.316 | 0.00236 | 0 | 1 | 0.157 | 15 |
<!-- relopt:end ha -->

<!-- relopt:begin rib -->
| iter | order | d_align_A | d_model_A | q | dtheta_deg_median | dtheta_deg_p90 | edge_ratio_median | edge_ratio_p90 | frac_edge_gt1 | frac_edge_gt1_view_min | frac_edge_gt1_view_max | pmax_median | nsig_median |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 1 | 2 | 26.8 | 60.3 | 1.76 | — | — | — | — | — | — | — | 1 | 1 |
| 2 | 2 | 9.1 | 21.9 | 5.18 | 6.1 | 101 | 2.11 | 34.7 | 0.926 | 0.796 | 1 | 0.056 | 94 |
| 3 | 2 | 13 | 17.2 | 3.61 | 6.45 | 91.9 | 1.55 | 22.2 | 0.742 | 0.588 | 0.925 | 0.309 | 14 |
| 4 | 2 | 6.61 | 15.6 | 7.13 | 4.63 | 13.7 | 2.2 | 6.5 | 0.985 | 0.762 | 1 | 0.534 | 9 |
| 5 | 2 | 6.35 | 14.6 | 7.42 | 4.65 | 10.9 | 2.3 | 5.4 | 0.986 | 0.812 | 1 | 0.66 | 8 |
| 6 | 2 | 6.18 | 14.2 | 7.62 | 4.75 | 9.98 | 2.41 | 5.07 | 0.928 | 0.466 | 1 | 0.724 | 8 |
| 7 | 2 | 6.11 | 13.4 | 7.72 | 4.55 | 9.6 | 2.34 | 4.94 | 0.986 | 0.827 | 1 | 0.752 | 8 |
| 8 | 2 | 5.96 | 14.2 | 7.91 | 4.49 | 9.11 | 2.37 | 4.81 | 0.988 | 0.718 | 1 | 0.786 | 8 |
| 9 | 2 | 6.11 | 13 | 7.72 | 4.65 | 9.13 | 2.39 | 4.7 | 0.927 | 0.422 | 1 | 0.806 | 8 |
| 10 | 2 | 5.88 | 13.4 | 8.01 | 4.45 | 8.81 | 2.38 | 4.7 | 0.891 | 0.613 | 1 | 0.82 | 8 |
| 11 | 2 | 5.96 | 13 | 7.91 | 4.49 | 8.65 | 2.37 | 4.56 | 0.905 | 0.459 | 1 | 0.827 | 8 |
| 12 | 2 | 5.88 | 12.7 | 8.01 | 4.89 | 8.59 | 2.61 | 4.59 | 0.963 | 0.638 | 1 | 0.822 | 8 |
| 13 | 2 | 5.81 | 12.7 | 8.11 | 4.48 | 8.51 | 2.42 | 4.6 | 0.91 | 0.472 | 1 | 0.838 | 8 |
| 14 | 2 | 5.81 | 13.4 | 8.11 | 4.54 | 8.68 | 2.45 | 4.69 | 0.993 | 0.806 | 1 | 0.828 | 8 |
| 15 | 3 | 5.96 | 9.46 | 3.96 | 3.58 | 6.35 | 1.89 | 3.35 | 0.843 | 0.728 | 1 | 0.702 | 12 |
| 16 | 3 | 5.02 | 9.46 | 4.69 | 2.28 | 4.49 | 1.43 | 2.81 | 0.777 | 0.347 | 0.96 | 0.935 | 3 |
| 17 | 3 | 5.02 | 9.28 | 4.69 | 2.18 | 4.2 | 1.37 | 2.63 | 0.703 | 0.413 | 0.992 | 0.95 | 3 |
| 18 | 3 | 4.97 | 9.28 | 4.74 | 2.14 | 4.34 | 1.35 | 2.74 | 0.905 | 0.642 | 1 | 0.955 | 3 |
| 19 | 4 | 4.97 | 8.46 | 2.37 | 1.56 | 2.98 | 0.988 | 1.88 | 0.49 | 0.293 | 0.848 | 0.708 | 6 |
| 20 | 4 | 4.73 | 8.32 | 2.49 | 1.14 | 2.02 | 0.755 | 1.34 | 0.207 | 0.0374 | 0.753 | 0.88 | 2 |
| 21 | 4 | 4.68 | 8.32 | 2.52 | 0.997 | 1.85 | 0.669 | 1.24 | 0.188 | 0.0361 | 0.754 | 0.912 | 2 |
| 22 | 5 | 4.68 | 7.78 | 1.26 | 0.673 | 1.21 | 0.451 | 0.812 | 0.0537 | 0 | 0.492 | 0.729 | 4 |
| 23 | 5 | 4.51 | 7.78 | 1.31 | 0.503 | 0.893 | 0.35 | 0.622 | 0.0193 | 0 | 0.296 | 0.783 | 2 |
| 24 | 6 | 4.51 | 7.66 | 0.653 | 0.291 | 0.505 | 0.203 | 0.352 | 0.00683 | 0 | 0.216 | 0.714 | 2 |
| 25 | 6 | 4.47 | 7.66 | 0.659 | 0.233 | 0.394 | 0.164 | 0.277 | 0.00493 | 0 | 0.142 | 0.765 | 2 |
| 26 | 7 | 4.47 | 7.54 | 0.33 | 0.152 | 0.262 | 0.107 | 0.184 | 0.0018 | 0 | 0.0625 | 0.42 | 4 |
| 27 | 7 | 4.43 | 7.54 | 0.333 | 0.142 | 0.205 | 0.101 | 0.145 | 0.0015 | 0 | 0.0346 | 0.422 | 4 |
| 28 | 7 | 4.43 | 7.54 | 0.333 | 0.124 | 0.198 | 0.0879 | 0.14 | 0.000567 | 0 | 0.03 | 0.482 | 3 |
<!-- relopt:end rib -->

