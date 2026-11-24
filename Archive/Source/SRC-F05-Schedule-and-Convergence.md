---
tags: [relion, finding]
code: F05
status: GATED
wp: [D2, S1]
---
# F05 — Auto-refine schedule and convergence (includes F21)

## Summary
Auto-refine advances the HEALPix order and declares convergence through two counters with a wait of 1: a resolution-stall gate and a relative hidden-variable-change gate. These are schedule decisions; changing them never biases a posterior, but a premature step-down can lock local searches onto a worse optimum. Work package D2 combines a resolution-plateau trigger (F05), a contribution-weighted change statistic (F21, merged here) and the R2 exclusion from [[SRC-F11-Adaptive-Budget-Certified-Reuse|F11-Adaptive-Budget-Certified-Reuse]] as fallback; it is gated on the schedule replay M7. Separately, the flags `--maximum_angular_sampling 0.5 --auto_resol_angles` cut the benchmark from 601 s to 376 s at matched resolution; whether they become defaults is decision S1.

## Evidence
Code at afdd816:
- `MAX_NR_ITER_WO_RESOL_GAIN 1`, `MAX_NR_ITER_WO_LARGE_HIDDEN_VARIABLE_CHANGES 1` (`ml_optimiser.h:92-94`).
- Resolution-stall counter: `newres <= current_resolution + 0.0001` (`ml_optimiser.cpp:5678-5695`). `current_resolution` is the first shell with `data_vs_prior_class < 1` (`5615-5630`); in gold-standard runs `data_vs_prior` comes from the half-map FSC (`backprojector.cpp:1096-1123`), shared by both halves.
- Hidden-variable counter: increments when the changes are within 3 % of the smallest so far, or below 40 % of the sampling step (`9285-9297`); accumulators at `9251-9255`.
- Step-down block `9795-9812`, AND of both gates; `new_hp_order` at `9893`, counter reset `9936-9937`. `checkConvergence` at `10155-10160`.
- The resolution-based-angle path is opt-in (`--auto_resol_angles`, `217/1026`) and forced on only for gradient refinement (`2527`).

Design facts:
- F05's slope trigger (least-squares slope of `current_resolution` over 3 iterations below 5e-4 Å⁻¹/iter) is ORed into the resolution gate, so it can only make step-downs earlier, and only when the hidden-variable gate is already satisfied. The proposed double step never fires with defaults (start order 2, local order 4) and is dropped.
- F21 contribution weight: in the frontier band B_t (shells from 0.75·k_res(t−1) to current_size), m_i = Σ_z w_i(z)·CTF_i·P_z, κ_i = ‖m_i‖²_W, ε_i = Σ_z w_i(z)·‖CTF_i·P_z‖²_W. Jensen gives 0 ≤ κ_i ≤ ε_i; diffuse posteriors get κ_i ≈ 0 automatically.
- Weighted change statistic: Ĉ_t = Σκ_i·Δθ_i / Σκ_i (same for offsets and classes), with guard N_eff = (Σκ)²/Σκ² ≥ max(1000, 0.01·N); otherwise the unweighted statistic with R2. Ĉ_t is dominated by sharp particles, so the 3 %/40 % thresholds must be re-tuned.
- The per-shell FSC change is read exactly from `model.star`; an arcsin bound on it is not needed. An "objective flatness" test is not defined in gold-standard runs (tau2 comes from the FSC) and is not used.
- κ costs one extra complex accumulate and phase product per band pixel per significant sample in wavg (model: +10–50 % of wavg time on the original kernel; near-free inside the A6 wavg GEMM).

Measured (L3, 4501 particles, pad 1; acceptance rule in [[SRC-03-Results|03-Results]]):

| flags | wall s | masked 0.143 / 0.5 (Å) | mean FSC | verdict |
|---|---|---|---|---|
| baseline | 601 | 3.009 / 3.495 | 0.4973 | — |
| `--maximum_angular_sampling 0.5` | 401 | 3.020 / 3.489 | 0.4993 | pass |
| `--maximum_angular_sampling 0.5 --auto_resol_angles` | 376 | 3.017 / 3.486 | 0.4998 | pass (best) |
| `--maximum_angular_sampling 1.0` | 345 | 3.010 / 3.532 | 0.4820 | fail (FSC 0.5) |
| 0.5 + `--auto_ignore_angles --auto_resol_angles` | 341 | 3.030 / 3.501 | 0.4966 | rejected (0.143 +0.021 Å) |
| `--auto_local_healpix_order 3` (on the optimised build) | 126 vs 137 | 3.027 / 3.492 | 0.4947 | passes the rule, mean FSC −0.006 → not a default |

`--auto_ignore_angles` lets local refinement converge prematurely; stopping at 0.94° sampling loses measurable high-resolution signal.

## Proposed change / implementation
- **S1 (decision):** whether the 0.5° / `--auto_resol_angles` combination becomes the default; it only counts as a speed-up if justified as a default.
- **D2:** (1) the M7 replay tool; (2) κ/ε accumulation in wavg restricted to the band, MPI reduction of Σκ, Σκ², Σκ·Δθ, Σκ·Δoffset; (3) the weighted statistic with N_eff guard, R2 fallback and re-tuned thresholds; (4) exact per-shell ΔFSC replacing the wait counter, with the F05 slope trigger as an option; (5) state saved in `optimiser.star` for continuation.
- The plateau trigger and the weighted statistic act on the same step-down `if` and must be validated together.

## Expected impact
Model estimates: F05 0–8 % wall time (at most one iteration per global stage); F21 0–15 % fewer iterations (about one iteration per stage plus the final wait). Measured flag change: 1.60×.

## Gate / tests
- **M7:** replay job019's per-iteration `optimiser/model/sampling/data.star` (and the run with the 0.5°/`--auto_resol_angles` flags): which gate limited each step-down, and when each new trigger would have fired. Go: ≥2 iterations saved after order 3 or ≥10 % wall time (F21 part); ≥5 % (F05 part).
- L2 κ dump for 3–4 iterations at G3/L4/L5 to calibrate the thresholds (check Jensen and N_eff).
- L3 flag off/on: iterations per HEALPix stage, wall time, acceptance rule, angular accuracy vs job019 (median, 95th percentile), fraction of particles whose final pose moves by more than one sampling step.

## Links
[[SRC-02-Roadmap|02-Roadmap]] · [[SRC-03-Results|03-Results]] · [[SRC-F11-Adaptive-Budget-Certified-Reuse|F11-Adaptive-Budget-Certified-Reuse]] · [[SRC-F28-Subset-Warm-Start|F28-Subset-Warm-Start]] · [[SRC-F06-CTF-Envelope-Cutoff|F06-CTF-Envelope-Cutoff]] · [[SRC-F24-TensorCore-GEMM-Batching|F24-TensorCore-GEMM-Batching]]
