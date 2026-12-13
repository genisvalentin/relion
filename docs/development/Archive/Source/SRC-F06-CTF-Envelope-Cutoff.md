---
tags: [relion, finding]
code: F06
status: GATED
wp: [E2]
---
# F06 — Per-particle CTF-dependent Fourier cutoff

## Summary
Every particle in an optics group is scored to the same `current_size`, although high-defocus particles carry little usable high-resolution signal inside the particle mask. The admissible form is a per-particle forward-model mask k_lim(i), fixed from metadata before the E-step and applied identically in the E-step and the M-step. A coherence envelope gives ≈0 on FEG data; the physically relevant loss is CTF delocalisation beyond the mask, but RELION backprojects unmasked images, so an identical truncation discards M-step information. The decision rests on the metadata-only experiment M8.

## Evidence
Code at afdd816:
- `exp_current_image_size` is per optics group, identical in both passes (`ml_optimiser.cpp:6833-6840`); `EMDL_CTF_DEFOCUSU` is read at `10514` but never caps the window.
- The E-step scores masked images; the M-step backprojects the unmasked `Fimg_nomask` at `image_current_size` (`6262-6301`, selection at `6299`).
- Beyond `current_size` RELION already uses the pose-independent `highres_Xi2` term (`acc_ml_optimiser_impl.h:1287-1295`).

Model estimates (beta-gal, 3.9 Å, Δf = 2.5 µm):
- Spatial-coherence envelope exp(−(π·α·Δf·k)²) with α = 0.01 mrad: E ≈ 0.96, so it almost never truncates.
- Delocalisation R = λ·Δf·k ≈ 0.0197 Å · 2.5e4 Å · 0.256 Å⁻¹ ≈ 126 Å, larger than the 100 Å mask radius: most high-resolution signal of high-defocus particles is cut by the mask in the E-step.

## Proposed change / implementation
1. **Model term.** CTF_i′(k) = CTF_i(k)·M_i(k), M_i = 1 for k ≤ k_lim(i), else 0. k_lim depends only on metadata (defocus, optics, declared coherence or a delocalisation/mask-overlap model, CTF-fit resolution) and the global SSNR; it is frozen at the start of the iteration, identical rule for both half-sets.
2. **E-step.** diff2 sums shells ≤ k_lim(i); above it the pose-independent ½·Minvsigma2·|X|² term, as for shells beyond `current_size`.
3. **M-step.** Above k_lim(i) the particle contributes zero data and zero CTF² weight to the backprojector, and its |X|² goes to `wsum_sigma2_noise`. Scale and norm correction use the same shells.
4. **Choice of k_lim.** Smallest value with expected information loss I_lost ≤ δ_info·I_tot (δ_info = 1e-3), I(k) = N_k·E_i(k)²·⟨CTF_i²⟩_k·SSNR_k. This is an expectation under the model, not a bound; evaluate it for both the masked (E-step) and unmasked (M-step) information. Monitor the σ² bias f_k·max(E²⟨CTF²⟩)·SSNR_k ≤ 1e-3 per shell.
5. **Granularity.** Round k_lim to shell-block boundaries, implemented as a per-row K limit in the batched GEMM ([[SRC-F24-TensorCore-GEMM-Batching|F24-TensorCore-GEMM-Batching]] A5); on the old kernels, size buckets per optics group.
6. **Couplings.** A k_lim change must force a full search in [[SRC-F11-Adaptive-Budget-Certified-Reuse|F11-Adaptive-Budget-Certified-Reuse]]; [[SRC-F26-Particle-Compression|F26-Particle-Compression]] C1 must use the same delocalisation model; objective comparisons across iterations are invalid when k_lim changes ([[SRC-F05-Schedule-and-Convergence|F05-Schedule-and-Convergence]]).

## Expected impact
Model estimates: coherence model ≈0–3 % of E-step time on FEG data; delocalisation model 5–20 % of fine-pass pixel work, at some map-quality cost. The fine pass is a small share of kernel time today (6 % before K1/K2), so the end-to-end value is likely small on this benchmark.

## Gate / tests
- **M8 (metadata only, ½–1 agent-day):** for job019's particles, under the coherence model (α ∈ {0.005, 0.01, 0.02} mrad) and the delocalisation/mask model, report the k_lim distribution, fine-pass pixel×particle work removed, M-step CTF² weight removed per shell, and the σ²-bias bound. **Go:** ≥15 % of fine-pass work removed with ≤1 % CTF²-weight loss below the FSC 0.143 shell.
- **E2 (if go):** L1 diff2 identical to a reference truncation; L2 at G3/L4/L5: diff2_fine and BP timers, pose agreement with the flag-off run (median and 95th-percentile angular error), per-shell σ² change; L3 acceptance rule plus resolution per defocus tercile.

## Links
[[SRC-02-Roadmap|02-Roadmap]] · [[SRC-03-Results|03-Results]] · [[SRC-F24-TensorCore-GEMM-Batching|F24-TensorCore-GEMM-Batching]] · [[SRC-F20-Branch-and-Bound|F20-Branch-and-Bound]] · [[SRC-F26-Particle-Compression|F26-Particle-Compression]] · [[SRC-F11-Adaptive-Budget-Certified-Reuse|F11-Adaptive-Budget-Certified-Reuse]] · [[SRC-F05-Schedule-and-Convergence|F05-Schedule-and-Convergence]]
