---
type: "experiment"
id: "EXP-D0-INV-HA"
title: "D0 step 1: per-update trajectory inventory, HA-50K (head)"
issues: ["[[D0]]"]
kind: "diagnostic"
test_layer: "L3"
fixture_id: "FIX-HA-50K"
policy_id: "POL-GATES"
execution_state: "planned"
quality_verdict: "n/a"
performance_verdict: "n/a"
provenance: "measured"
source_shas: ["0ad1ce356f76bdf3df91737d542e7be24d3bec94"]
harness_shas: []
artifact_paths: ["runs/D0/traj-ha50k-head-1"]
---

# D0 step 1: per-update trajectory inventory, HA-50K (head)

**Issues:** [[D0]]

## Plan (predeclared before any run)

[[D0]] step 1 on [[FIX-HA-50K]] (`fixtures/HA50K.sh`, `--ini_high 30`): head behaviour (`builds/D2` @ `0ad1ce35`, option off), maps kept, `tests/d0_inventory.py` with the HA mask at 1.31 Å/px.

## Run receipts

`runs/D0/traj-ha50k-head-1`: WALL 1816.3 s (the older-build baseline took 2422 s), 17 updates, final masked 0.143 = 4.79 Å (`run/pp`).

## Comparison and conclusion

**Reading.**
- **The global order-3 phase (it07–11) costs ≈200 s per update, about half the wall.**
- The masked 0.5 crossing improves to 7.12 Å at it08, then stays flat (7.10/7.10/7.33 Å): **it09–11 (≈600 s, a third of the wall) add no half-map signal.**
- Here the hidden-variable gate holds the grid: angle changes keep falling by more than 3% per update (10.3 → 8.2 → 7.3 → 7.4°), while the resolution counter is already at 1/2/3.
- On beta-gal, order 2 was held by the shell-oscillating resolution gate instead. **Same symptom (the global phase overstays its map signal), different gate.**
- Local phases are cheap (≈50–90 s) and are ended by the usual gates.

Pending.

<!-- relopt:begin trajectory -->
| iter | healpix_order | offset_step_A | current_image_size | dt_s | log_resolution_A | no_resol_gain | d_angles_deg | no_hidden_gain | acc_angles_deg | fsc0143_A | fsc05_A | mean_fsc_60_120 | band_in_support |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 0 | 2 | 2.62 | 0 | — | 30.49 | 0 | 999 | 0 | — | — | — | — | False |
| 1 | 2 | 2.62 | 42 | 97.6 | 30.49 | 1 | 98 | 0 | 2.934 | — | — | — | False |
| 2 | 2 | 2.62 | 86 | 39.7 | 16.77 | 0 | 36.39 | 0 | 7.33 | nan | nan | 0.9691 | False |
| 3 | 2 | 2.62 | 104 | 52.4 | 9.864 | 0 | 32.37 | 0 | 5.39 | nan | nan | 0.9157 | False |
| 4 | 2 | 2.62 | 132 | 48.3 | 9.064 | 0 | 17.68 | 0 | 4.455 | nan | 7.635 | 0.7707 | False |
| 5 | 2 | 2.62 | 138 | 47.4 | 8.825 | 0 | 13.77 | 0 | 3.94 | 4.973 | 8.118 | 0.6394 | False |
| 6 | 2 | 2.62 | 140 | 47.4 | 8.825 | 1 | 16.58 | 1 | 3.885 | 4.944 | 8.186 | 0.647 | False |
| 7 | 3 | 2.37 | 140 | 103.6 | 8.384 | 0 | 15.32 | 0 | 3.082 | 4.932 | 7.398 | 0.6021 | False |
| 8 | 3 | 2.37 | 144 | 203.4 | 8.18 | 0 | 10.31 | 0 | 2.695 | 4.753 | 7.123 | 0.578 | False |
| 9 | 3 | 2.37 | 146 | 202 | 8.18 | 1 | 8.191 | 0 | 2.572 | 5.259 | 7.096 | 0.5212 | False |
| 10 | 3 | 2.37 | 146 | 201.1 | 8.18 | 2 | 7.285 | 0 | 2.525 | 5.09 | 7.099 | 0.5381 | False |
| 11 | 3 | 2.37 | 146 | 200.8 | 8.18 | 3 | 7.391 | 1 | 2.53 | 5.243 | 7.331 | 0.5365 | False |
| 12 | 4 | 1.625 | 146 | 52.8 | 7.799 | 0 | 1.933 | 0 | 2.255 | 5.262 | 7.032 | 0.4705 | False |
| 13 | 4 | 1.625 | 150 | 54.9 | 7.985 | 1 | 1.206 | 1 | 2.161 | 5.251 | 7.054 | 0.4527 | False |
| 14 | 5 | 1.523 | 148 | 90.4 | 7.799 | 0 | 0.8803 | 0 | 2.055 | 4.873 | 7.116 | 0.4412 | False |
| 15 | 5 | 1.523 | 150 | 89.4 | 7.985 | 1 | 0.6419 | 1 | 2.025 | 5.09 | 7.196 | 0.4181 | False |
| 16 | 5 | 1.523 | 148 | 83.7 | 7.985 | 2 | 0.5918 | 2 | 1.986 | 5.25 | 7.243 | 0.4306 | False |
<!-- relopt:end trajectory -->

