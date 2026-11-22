---
tags: [relion, cuda, optimization, tier-3]
status: proposed (revised after EM/MAP framework audit)
impact: medium
risk: medium
files: [src/ml_optimiser.cpp, src/ml_optimiser.h, src/acc/acc_ml_optimiser_impl.h, src/acc/acc_projectorkernel_impl.h, src/acc/cuda/cuda_kernels/diff2.cuh, src/backprojector.cpp]
---
# T3: Per-Particle Coherence-Envelope Cutoff as a Consistent Forward-Model Term

> [!warning] Revision round 6 (2026-11-21)
> **Revise (gated M4, work package E2).** The "provable" bound is an expectation, not a bound. Identical E/M truncation discards M-step information, so model delocalisation/mask instead. Details: `_review/T3-review.md`.


> Second revision (round 3, EM/MAP framework audit) of the former #6 proposal. The round-2 version (`k_lim = min(k_env, k_fit)`, truncating only the E-step comparison) is withdrawn below — it still invalidated the framework because it backprojected truncated particles at full weight. This version fixes that by making the cutoff a consistent forward-model term applied identically in the E-step and the M-step.

## Bottleneck & Root Cause
`exp_current_image_size` (`6833-6840`) is the same box size for every particle in an optics group, in both passes. Per-particle defocus `EMDL_CTF_DEFOCUSU` (`10514`) is read but never used to cap the window. The window size drives GPU grid size, shared memory and bandwidth via `windowFourierTransform` -> `exp_local_Minvsigma2` -> `AccProjectorKernel::makeKernel(imgX,imgY,imgZ,imgMaxR)`.

## Why the original version was withdrawn (framework audit)
- RELION's likelihood CTF has no coherence envelope. Under that model, shells between k_lim(i) and current_size contribute pose-dependent terms -2Re(X* CTF P) + |CTF P|^2 that are not small, so truncating them shifts particle i's posterior by an amount with no provable bound (check 2). A worst-case Cauchy-Schwarz bound scales like N_excluded_pixels * SSNR and never certifies.
- Only high-defocus particles were affected (check 3). The M-step then backprojected the full-size Fimg_nomask (`6301`) with full CTF^2 weight, using the broader posteriors. That attenuates high-resolution signal in the reference (biasing tau2 and the FSC low), inflates high-shell wsum_sigma2_noise (shared per optics group, so it reaches every particle's Minvsigma2), and biases the class, offset and direction statistics of the high-defocus subset.
- Check 1 passed (the weights are fresh).

## Proposed Optimization Strategy (revised)
1. Model term. Particle i's forward CTF becomes CTF_i'(k) = CTF_i(k) * M_i(k), where M_i(k) = 1 for k <= k_lim(i) and 0 beyond. k_lim(i) depends only on metadata: delta-f U, optics, a declared spatial-coherence parameter, and the CTF-fit maximum resolution if present. It is fixed before the E-step and independent of both the data and the halfset, so it is a legitimate per-particle forward model, just as the CTF itself is.
2. E-step consistency. diff2 sums over shells <= k_lim(i). Shells from k_lim(i) to current_size contribute the pose-independent term 0.5 * Minvsigma2 * |X|^2, exactly RELION's existing treatment beyond current_size (the high-res Xi2 path). Each particle's diff2 is therefore a correct log-likelihood under its own model.
3. M-step consistency. This replaces the old rule of backprojecting at the full image_current_size (`6301`), which was the source of the bias. For shells beyond k_lim(i), particle i contributes zero data and zero CTF^2 weight to the backprojector, and its |X|^2 goes to wsum_sigma2_noise (the model's expected residual when it predicts no signal). Per-shell counts stay consistent. Scale and norm correction use the same shell set.
4. Provable choice of k_lim (adaptive_fraction-style, on information), recomputed every iteration from the current model's SSNR_k (tau2_class / sigma2_noise, or data_vs_prior). Define I_lost(i) as the sum over k > k_lim of N_k * E_i(k)^2 * <CTF_i^2>_k * SSNR_k, and I_tot(i) as the same sum over all k <= current_size. Pick the smallest quantised k_lim with I_lost <= delta_info * I_tot (default 1e-3). This bounds the expected pose-discriminating log-likelihood that is dropped. It also bounds the relative upward bias in sigma2_k from routing residual signal into |X|^2 at f_k * max(E_i(k)^2 * <CTF_i^2>_k) * SSNR_k, where f_k is the fraction of particles truncated at shell k. Report this per shell and assert it is <= 1e-3.
5. Keep the clamp to [image_coarse_size[g], image_current_size[g]] (pass 0 is unaffected), quantised to at most 3 sizes per optics group.
6. If no coherence parameter is available (E_i = 1), rule 4 will correctly almost never truncate. Truncating on k_fit alone is allowed only as an explicit, user-declared model choice, with the sigma2-bias monitor from rule 4 reported.

## Required refactor (beyond the current code shape)
- Per-particle size, not per optics group, in getFourierTransformsAndCtfs, exp_local_Minvsigma2, the high-res Xi2 term (computed beyond each particle's own k_lim), and the CTF windowing.
- storeWeightedSums windows Fimg_nomask and Fctf per particle to k_lim(i) for backprojection, and accumulates wsum_sigma2_noise as a residual for k <= k_lim(i) and as |X|^2 above it.
- Batch particles by quantised size bucket so each bucket shares one makeKernel configuration.

## Framework audit (revised design)
- Check 1: fresh weights.
- Check 2: discarded expected information is at most delta_info, and the sigma2 bias is bounded and reported.
- Check 3: each particle's likelihood is exact under its own declared model, and the E-step and M-step use the same model, as RELION already does for per-particle CTFs. Any lost information is bounded by delta_info, not by an arbitrary threshold.

## Gold-Standard Guardrail
k_lim depends only on microscope metadata and the current model's SSNR, and both halves use the same rule. The sigma2-bias and information-loss certificates are reported per halfset.

## Follow-up (added after a per-particle HEALPix order review pass)
See [[T3-Per-Particle-Healpix-Order-Gradient-Certified-Stop]] Part A: this note's resolution-ceiling mechanism does NOT generalize to an angular ceiling — the CTF envelope bounds the forward operator deterministically for every noise realization, while angular sharpness depends on the realized residual, which has no comparable operator-side bound.

## Follow-up (added after a cohort-behavior review pass)
See [[T3-Defocus-Cohort-Seeding-and-Prior]], which reuses `defocusBucket()` as a legitimate cohort key for seeding and a reduced defocus-conditional prior (pose was explicitly ruled out as a cohort key — see that note's Part B).

## Related Notes
- [[00-MOC-RELION-CUDA-Optimization]]
- [[T3-Per-Particle-Adaptive-Budget-and-Convergence]] (consumes `defocusBucket()`-style per-particle metadata)
- [[T3-Certified-Partial-Shell-Bound-Pruning]] (orthogonal resource: this note fixes the per-particle box size as a forward-model term; certified pruning then decides which samples within that box get a full evaluation)
