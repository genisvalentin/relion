---
tags: [relion, cuda, optimization, tier-3]
status: proposed (new; mostly-negative verdict with one real, gated refinement — do not build without profiling first)
impact: low (gated; only worth building if profiling shows a real bottleneck)
risk: medium (framing B, if built) / n/a (A, C rejected)
files: [src/ml_optimiser.cpp, src/ml_optimiser.h, src/healpix_sampling.cpp, src/acc/acc_ml_optimiser_impl.h]
---
# T3: Per-Particle HEALPix Order — Mostly Rejected, With One Real Gradient-Certified Refinement (Gated)

> [!warning] Revision round 6 (2026-11-21)
> **Archived** (B dropped; the "independent of N_pix" claim is false). Details: `_review/T3-review.md`.


> Responds to: "is a per-particle HEALPix order possible without breaking the Bayesian ML/MAP framework; if not, could the model be extended to enable it?" Builds directly on the existing G2/G3 findings in `[[T3-Need-Based-Sampling-Gate-Branch-and-Bound]]`, which already rejected a closely related "hold a cell at a coarser grid" idea.

## Part A — Static, metadata-derived per-particle ceiling: REJECTED

**Why resolution and angular depth are NOT analogous**, despite both being "per-particle ceilings" on the surface:
- The CTF-envelope resolution cutoff (`[[T3-Per-Particle-CTF-Envelope-Fourier-Cutoff]]`) works because the CTF envelope `E_i(k)` multiplies the forward operator itself: for every hidden value `z`, `|CTF_i(k)P_z(k)| ≤ E_i(k)|P_z(k)|`. Beyond `k_lim(i)`, any likelihood difference is bounded by `||X||·E_i(k)·||ΔP||`, and `E_i` decays super-exponentially (`~exp(-B·k²/4)`) — fast enough to beat the `√N_pix` that `||X||` contributes, for **every possible noise realization**. This is a property of the operator, true deterministically, not just in expectation.
- Angular sharpness has no such operator-side envelope. From G2: `d(z) - d(c) = -Re⟨R_c, ΔP⟩_W + ½‖ΔP‖²_W`. The operator-side factor `ΔP` grows roughly linearly in angular displacement and is **not small where alignment information lives** — it IS the information. The only deterministic bound on the data-side residual `R_c` is `‖R_c‖_W ~ √N_pix`, the exact looseness that already sank G2. A certified metadata-only angular ceiling built this way would need to sit about **7 HEALPix orders finer than the posterior-width step to be safe — meaning it would never actually bind, and would save nothing.**
- Defocus specifically does not even correlate monotonically with angular need: higher defocus lowers `k_lim(i)` but raises low-frequency contrast, which can *sharpen* low-resolution orientation discrimination rather than dulling it. Angular need is also view-dependent and anisotropic (e.g. top views are flat in psi) — a single scalar order per particle cannot describe it even if a bound existed.
- Per-particle "SNR estimates" that might look like metadata (`rlnMaxValueProbDistribution`, `rlnLogLikeliContribution`) are **posterior statistics from a previous iteration**, not metadata — using them to set this iteration's angular grid would feed stale information into a fresh decision, violating check 1 outright.

**Unassessed side idea, flagged for future work, NOT evaluated here:** compute `d_i` only on a per-particle Nyquist-rate *angular* grid (matched to that particle's own angular bandwidth, itself derivable from `k_lim(i)` and the reference's support radius), then interpolate `d` (not `exp(-d)`) using the band limit. This is NOT "a coarser grid, skip detail" — it would need its own dedicated interpolation-error certificate, genuinely different from anything in this note. Not pursued further without a separate investigation.

## Part B — Dynamic, branch-and-bound-based refinement: the one real finding (GATED — do not build without profiling)

**What G3 already covers, and what it doesn't.** G3's certified pruning already gives each particle a data-driven depth: cells with provably-negligible mass are never refined into finer children. **What it does NOT cover is G2's harder case: stopping refinement of a cell that already carries real, non-negligible mass.** That's the specific case G2 rejected as too loose.

**Why G2's bound can be tightened (not just restated).** G2's bound was the best possible using only the coarse cell's score `d(c)` — a first-order estimate bounded by worst-case Cauchy-Schwarz. The refinement: expand `ΔP_z = J_c·u + Q(u)` around the cell center in the tangent coordinates (3 rotation + 2 translation), where `‖Q_k(u)‖_W ≤ ½|u|²·M2_{i,k}` per shell (`M2` a Bernstein-type bound, computable from the model/CTF/sigma2 before the E-step, independent of the data). Compute the exact gradient `g_c = Re J_c^H W R_c` — a handful of inner products (3 rotation components from gradient-slice contractions, 2 translation components nearly free via phase multiplication) — **not a full child re-evaluation**. Then for every descendant `z` within radius `r` of the cell center:
```
d(z) = d(c) - g_c·u + rho(u),   |rho| ≤ B_c(r)
```
The first-order cross term, which G2 had to bound by `√N_pix·Λ`, is now **computed exactly**. Cauchy-Schwarz applies only to the tighter second-order remainder. Order-of-magnitude result: the new bound recovers roughly **7 of the orders of magnitude G2 lost**, leaving a residual gap of roughly **3 orders** (depends on per-pixel SSNR; does not depend on `N_pix` at all, unlike G2's bound).

**The constraint that must never be relaxed:** if `B_c(r) ≤ ε`, skip explicit diff2 evaluation of the cell's descendants — but **the M-step must still receive data at the children's actual global-grid orientations**, via cheap gradient-extrapolated surrogate log-weights (`-(d(c) - g_c·u_z) + log prior`), never lumped onto the single coarse orientation. "Hold the particle's data at the coarse cell for the M-step" stays rejected exactly as G2 rejected it — this refinement changes only how cheaply the E-step can evaluate deep descendants, never what resolution the M-step sees.

**Guarantee, if built correctly:** every unnormalized weight stays within `e^{±ε}` of its true value; the particle's normalized posterior and every M-step sufficient statistic it contributes are within relative `e^{2ε}-1`; its log-marginal-likelihood is within `ε`. Satisfies all three checks: (1) fresh every iteration under the current model; (2) one likelihood, scored via a deterministic bracket, never a different function; (3) an explicit, stated `ε`.

**Real costs that make this gated, not a default build:**
- The projector is padded and trilinear-interpolated, hence only `C⁰`-continuous — `M2` needs an added interpolant-kink correction term, or the bound is invalid.
- Gradient slices need either 3 extra Fourier gradient volumes per class per halfset (~4x GPU memory for that structure — heavy) or analytic gradients of the trilinear interpolant computed on the fly from the same 8 voxels already touched.
- diff2 kernels need per-shell residual-norm accumulation added.

**Where it would actually help:** this binds only for particles whose posterior is roughly 10x or more *wider* than the global fine step — diffuse, junk, high-defocus, or thick-ice particles. This is precisely where G3's existing pruning helps **least** (many coarse-pass cells remain "significant" and get oversampled). For a cell that does certify, roughly 3-5 inner products replace 32 full child evaluations (at `adaptive_oversampling=1`).

**Explicit build gate:** log the certificate (`B_c(r)` vs. `ε`) WITHOUT acting on it first. Build this mechanism only if that logging shows fine-pass diff2 time on cells it would have passed accounts for **≥~20% of total E-step time**. Otherwise, park it — the GPU memory and numerical-correctness cost is real, and this is explicitly a second-order refinement of an already-working mechanism, not a missing foundational piece.

## Part C — A declared model extension (per-particle/cohort angular-trust parameter): REJECTED

Three distinct, independent reasons, any one of which is sufficient:

1. **Category error.** `sigma2_rot/tilt/psi` control the *search window extent* (how many grid points fall within the prior's support), not the *grid step size* (`healpix_order`). Even a perfectly legitimate, properly-estimated per-particle sigma would not produce a per-particle HEALPix order — it answers a different question than the one being asked.
2. **Neyman-Scott / incidental-parameter collapse.** Estimating a width from a single particle's own history (one datum per parameter) is a classic incidental-parameter problem. The EM update for such a width decreases monotonically toward zero whenever the posterior peak sits close to the prior center — which is most particles at convergence. The particles would simply freeze; this creates no new capability.
3. **Declaring the parameter does not fix the double-counting pathology** that already killed an earlier per-particle sigma-narrowing draft. RELION's local-search prior is *already* centered on that particle's own previous pose estimate (computed from that particle's own data). Narrowing a per-particle width specifically toward that same particle's history turns an already-small, tolerable double-count into counting the same particle's evidence almost twice over — the problem is WHAT the prior is conditioned on, not whether the parameter is openly declared.

**The only legitimate variant identified** (and it does not achieve a per-particle HEALPix order either): a cohort-level width (metadata-only cohort — optics group, defocus bin, micrograph), estimated separately per halfset in the M-step, applied as a prior with a DATA-INDEPENDENT center (e.g. an external orientation prior, as already exists for helical/subtomogram refinement). This is valid empirical Bayes, but it only adjusts the search *window*, never the grid *step*, and single-particle cryo-EM has no natural data-independent center to condition it on in the first place (unlike helical/STA refinement, where one exists).

## Final Recommendation

**Do not build a literal per-particle HEALPix order.** (A) and (C) are both cleanly rejected, for different and independent reasons. The only mechanism with a real, provable guarantee is (B), and it is explicitly a *gated, measure-first* refinement of the already-built branch-and-bound engine's G2 bound — not a new per-particle grid-order feature. Instrument first; build only if the numbers justify the GPU memory and numerical-correctness cost.

## Gold-Standard Guardrail
- Part B (if ever built): `g_c`, `M2`, and all gradient-slice reference data are computed per halfset from that halfset's own reconstruction only, exactly mirroring every other mechanism's halfset scoping. The certificate (`ε`) and bracket-construction rule apply identically to every particle in both halves.
- Parts A and C: rejected; no implementation, no guardrail needed.

## Related Notes
- [[00-MOC-RELION-CUDA-Optimization]]
- [[T3-Need-Based-Sampling-Gate-Branch-and-Bound]] — owns the original G2/G3 findings this note directly extends; Part B's gradient bracket is a refinement of that note's own bound, not a separate mechanism
- [[T3-Per-Particle-CTF-Envelope-Fourier-Cutoff]] — the disanalogy in Part A is precisely why that note's resolution-ceiling mechanism does NOT generalize to an angular ceiling
- [[T3-Per-Particle-Adaptive-Budget-and-Convergence]] — owns the earlier per-particle sigma-narrowing draft whose double-counting failure Part C shows recurs even when the parameter is openly declared
