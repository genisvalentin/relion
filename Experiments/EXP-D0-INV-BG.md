---
type: "experiment"
id: "EXP-D0-INV-BG"
title: "D0 step 1: per-update trajectory inventory, beta-gal L3 (head)"
issues: ["[[D0]]"]
kind: "diagnostic"
test_layer: "L3"
fixture_id: "FIX-BG-L3"
policy_id: "POL-GATES"
execution_state: "planned"
quality_verdict: "n/a"
performance_verdict: "n/a"
provenance: "measured"
source_shas: ["0ad1ce356f76bdf3df91737d542e7be24d3bec94"]
harness_shas: []
artifact_paths: ["runs/D0/traj-bg-head-1"]
---

# D0 step 1: per-update trajectory inventory, beta-gal L3 (head)

**Issues:** [[D0]]

## Plan (predeclared before any run)

[[D0]] work package step 1. One default-path run of the current head behaviour (`builds/D2`, option off; `src/` = `opt/int3` + an inactive opt-in), keeping every iteration's half-maps. Inventory tool `tests/d0_inventory.py` (harness `HARNESS` worktree): per update it records schedule, active image size, RELION's gate inputs (log lines realigned: RELION prints iteration N-1's outcome at the start of N), time, and the corrected masked FSC of the iteration half-maps. The masked FSC uses `relion_postprocess` with the acceptance mask and pixel size and an ad-hoc B-factor of 0, with crossings and mean computed by `relopt.artifacts.fsc_metrics`.

## Run receipts

`runs/D0/traj-bg-head-1` (`run.log` WALL 167.4 s; `inventory/trajectory.{md,json}`; per-iteration postprocessing under `inventory/itNNN/pp`).

## Comparison and conclusion

**Reading.**
- **Caveats on the columns:**
  - Iteration maps are RELION's regularised per-iteration reconstructions, not `_unfil`; the comparison is across identical processing.
  - `mean_fsc_60_120` is valid only when the active image size exceeds 240 (it never does here, max 202). The **0.5 crossing** is the robust per-update signal; use the 0.143 crossing once the support covers it.
- **Order 2:**
  - The masked 0.5 crossing improves to 7.70 Å at it04, then stays flat at 7.61/7.56/7.62/7.56 Å over **it05–08: four updates (≈19 s) with no half-map signal gain**.
  - The pose-change statistic plateaus at ≈5.2° from it05.
  - The step-down waits for both gates: the hidden-variable counter only reaches 3 at it08, and the resolution counter is reset by a one-shell oscillation (see [[EXP-D2-S1]]).
  - This supports the "grid advances too late" hypothesis. **First informative global repeat: it05.**
- **Order 3** (it09–10): 4.73 → 4.31 Å, a large gain from the finer grid. Orders 4–5: 4.26 → 3.61 Å.
- **Late:**
  - Order 6: 3.537/3.531 Å. Order 7 (it18–20): 3.521/3.516/3.517 Å, with the 0.143 crossing flat at 3.20 Å. **The last two updates (≈20 s) add ≈0.005 Å at 0.5.**
  - The acceptance map is the final all-data iteration, so a late-stopping fork must be judged on the final postprocessed map, not on these half-maps (a [[D2]] late-stopping question).
- **Next ([[D0]] step 2):** fork at it05 with three arms — native repeat, ordinary grid advance (order 3) with global search kept, and [[D3]] deepen. Run each arm to completion; compare update counts, wall and final quality. In parallel, inventory [[FIX-HA-50K]] and [[FIX-RIB-30K]] baselines.

Pending.

<!-- relopt:begin trajectory -->
| iter | healpix_order | offset_step_A | current_image_size | dt_s | log_resolution_A | no_resol_gain | d_angles_deg | no_hidden_gain | acc_angles_deg | fsc0143_A | fsc05_A | mean_fsc_60_120 | band_in_support |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 0 | 2 | 2.488 | 0 | — | 53.08 | 0 | 999 | 0 | — | — | — | — | False |
| 1 | 2 | 2.488 | 32 | 7 | 53.08 | 1 | 36.41 | 0 | 17.08 | — | — | — | False |
| 2 | 2 | 2.488 | 76 | 16.1 | 12.74 | 0 | 31.29 | 0 | 8.475 | nan | nan | 0.9783 | False |
| 3 | 2 | 2.488 | 74 | 4.3 | 9.952 | 0 | 21.49 | 0 | 2.532 | 4.323 | 8.725 | 0.666 | False |
| 4 | 2 | 2.488 | 128 | 4.9 | 9.099 | 0 | 6.244 | 0 | 1.7 | 5.034 | 7.698 | 0.3888 | False |
| 5 | 2 | 2.488 | 134 | 4.9 | 9.367 | 1 | 5.171 | 0 | 1.684 | 5.052 | 7.607 | 0.3381 | False |
| 6 | 2 | 2.488 | 132 | 4.7 | 9.099 | 0 | 5.213 | 1 | 1.638 | 5.026 | 7.556 | 0.3239 | False |
| 7 | 2 | 2.488 | 134 | 4.8 | 8.846 | 0 | 5.142 | 2 | 1.63 | 5.011 | 7.618 | 0.3361 | False |
| 8 | 2 | 2.488 | 136 | 4.8 | 9.099 | 1 | 5.211 | 3 | 1.662 | 4.994 | 7.557 | 0.3368 | False |
| 9 | 3 | 1.337 | 134 | 7.1 | 7.582 | 0 | 3.961 | 0 | 1.039 | 4.539 | 4.727 | -0.3249 | False |
| 10 | 3 | 1.337 | 148 | 14.1 | 7.582 | 1 | 2.231 | 1 | 0.945 | 4.233 | 4.311 | -0.2471 | False |
| 11 | 4 | 0.9166 | 148 | 5.1 | 6.635 | 0 | 1.616 | 0 | 0.728 | 3.593 | 4.257 | 0.1473 | False |
| 12 | 4 | 0.9166 | 160 | 5.5 | 6.635 | 1 | 1.127 | 1 | 0.663 | 3.881 | 3.976 | 0.1307 | False |
| 13 | 5 | 0.7112 | 160 | 6.8 | 4.825 | 0 | 0.7041 | 0 | 0.576 | 3.569 | 3.955 | 0.2535 | False |
| 14 | 5 | 0.7112 | 196 | 6.5 | 4.615 | 0 | 0.5804 | 1 | 0.554 | 3.275 | 3.625 | 0.3045 | False |
| 15 | 5 | 0.7112 | 202 | 6.8 | 4.615 | 1 | 0.5535 | 2 | 0.55 | 3.221 | 3.609 | 0.3213 | False |
| 16 | 6 | 0.56 | 202 | 7.2 | 4.615 | 1 | 0.3356 | 0 | 0.522 | 3.204 | 3.537 | 0.3466 | False |
| 17 | 6 | 0.56 | 202 | 7.1 | 4.615 | 2 | 0.2429 | 1 | 0.517 | 3.203 | 3.531 | 0.3497 | False |
| 18 | 7 | 0.56 | 202 | 10.1 | 4.615 | 1 | 0.1653 | 0 | 0.507 | 3.205 | 3.521 | 0.3554 | False |
| 19 | 7 | 0.56 | 202 | 9.9 | 4.615 | 2 | 0.1364 | 1 | 0.505 | 3.202 | 3.516 | 0.3577 | False |
| 20 | 7 | 0.56 | 202 | 10 | 4.615 | 3 | 0.1395 | 2 | 0.504 | 3.205 | 3.517 | 0.3569 | False |
<!-- relopt:end trajectory -->

