---
tags: [relion, cuda, optimization, tier-3]
status: proposed (new; answers the "per-particle convergence to cut iterations" ask, on the principle that only a subset of particles constrain the high-resolution shells; supersedes R2's convergence-statistic exclusion, which is kept only as a fallback)
impact: high
risk: medium
files: [src/ml_optimiser.cpp, src/ml_optimiser.h, src/ml_optimiser_mpi.cpp]
---
---
tags: [relion, cuda, optimization, tier-3]
status: proposed (new; supersedes R2 convergence-statistic exclusion, which is kept only as the fallback)
---
# T3: Per-Particle, Contribution-Weighted, Shell-by-Shell Convergence (reducing the number of iterations)

> [!warning] Revision round 6 (2026-11-21)
> **Revise → WP-SCHED (D2), gated on M3.** S2 duplicates the exact FSC RELION already computes; S3 is ill-defined; S1 changes the meaning of the 3 %/40 % thresholds. Details: `_review/T3-review.md`.


## How the existing mechanisms relate
- R1 (Certified Support Reuse) and the B mechanism (Shell- and Level-Progressive Branch-and-Bound) make saturated particles cheaper per iteration. They do not reduce the number of iterations.
- R2 removes chronically unstable particles from the unweighted change statistic using a count window and a 5% cap. It targets noise in the statistic but does not use the principle that only some particles constrain the high-resolution shells. It is subsumed below and kept only as the fallback.

## Turning the principle into a measured quantity
The high-resolution shells of V are determined by the particles whose fresh posterior is coherent at those shells. Frontier band B_t = shells from (1 − β)·k_res(t−1) up to current_size, with β = 0.25 and k_res the FSC = 0.143 shell.
- m_i = Σ_z w_i,t(z)·CTF_i·P_z restricted to B_t (the posterior-mean predicted image), κ_i = ‖m_i‖²_W, ε_i = Σ_z w_i,t(z)·‖CTF_i·P_z|B_t‖²_W.
- Jensen: 0 ≤ κ_i ≤ ε_i, so coh_i = κ_i/ε_i ∈ [0,1] is the fraction of the particle's predicted band-B signal that survives averaging over its own posterior. κ_i is the coherent whitened signal power the particle contributes to the frontier band under the current model. Particles with diffuse or chronically unstable posteriors get κ_i ≈ 0 automatically, because a spread-out posterior averages `CTF_i·P_z` over many dissimilar poses, which cancels rather than reinforces — no special hidden value is needed for this; it falls out of `m_i`'s own definition for ANY particle whose posterior genuinely is diffuse.
- Cost: accumulated in the existing storeWeightedSums weighted-sum (wavg) pass, which already re-projects the reference for every significant sample to form the scale-correction sums (wdiff2s_AA / wdiff2s_XA style). ε_i is the band-B shell sum of the AA-type accumulator. The only addition is one complex accumulate per band pixel per significant sample. All inputs are fresh posteriors.

## Statistics (stopping and scheduling only)
S1, contribution-weighted change: Ĉ_t = Σ_i κ_i·Δθ_i / Σ_i κ_i, computed the same way for Δoffset_i and class changes. Δθ_i is RELION's existing per-particle change in best orientation. It replaces sum_changes_optimal_orientations, _offsets and _classes divided by sum_changes_count, both in checkConvergence() and in the sampling-advance trigger of updateAngularSampling(). Each particle's saturation σ_i = κ_i·Δθ_i is its share of Ĉ_t, which is the per-particle convergence signal. It is used only inside this aggregate. Guard: effective sample size N_eff = (Σκ)²/Σκ² ≥ N_min (default max(1000, 0.01·N)); otherwise fall back to the unweighted statistic with R2.
S2, exact shell-by-shell change in the model: for each halfset h, class c and shell k ≤ current_size (shells common to both iterations), θ_h,k = arcsin(‖V^h_t,k − V^h_{t−1},k‖ / ‖V^h_{t−1},k‖) if the ratio is < 1, else π. Claim: |FSC_k(t) − FSC_k(t−1)| ≤ θ_1,k + θ_2,k. Proof: FSC_k is the cosine of the angle between the half-map shells, treated as real vectors. The angle between a and a + δ is ≤ arcsin(‖δ‖/‖a‖) when ‖δ‖ < ‖a‖. The angular metric obeys the triangle inequality. cos is 1-Lipschitz. Certificate: max_k (θ_1,k + θ_2,k) ≤ ε_FSC (default 0.01). It uses half-maps RELION already writes every iteration. For classification, which has no FSC, use the ratio ‖ΔV_k‖/‖V_k‖ directly.
S3, objective has flattened: the regularised EM objective F_t = Σ_i log-evidence_i + log-prior(V) is computed exactly (RELION already sums per-particle log-likelihoods). At fixed grid and current_size, require ΔF_t ≤ ε_F·N (default 1e-3 nats per particle).

## Decisions
- Advancing the sampling (updateAngularSampling): RELION's existing per-stage criterion, applied to Ĉ_t instead of the unweighted mean. The stage advances once the particles that constrain the frontier band have settled, not when the jitter of non-contributing particles dies down.
- Stop (has_converged): RELION's existing final-stage conditions using S1, plus S2 and S3 holding for 2 consecutive iterations at the final sampling. S2 and S3 replace the MAX_NR_ITER_WO_RESOL_GAIN wait counter by measuring FSC stability directly.
- No particle's E-step or M-step treatment ever changes. wsum_model is untouched, and κ comes from fresh posteriors. Checks 1–3 hold trivially because the statistic never enters the M-step.

## Limits
- No EM stopping rule certifies optimality. S2 certifies exactly how much the last iteration moved each shell's FSC. S3 shows the objective has flattened. Together they replace a proxy dominated by non-contributing particles with exact functions of the model the M-step actually produced.
- Ĉ_t can be dominated by a few high-κ particles, which is why the N_eff guard exists.
- Iterations are saved through earlier sampling advances at each autosampling stage plus removal of the final wait counter, and the savings compound across stages. The size of the saving is data-dependent and must be measured on benchmark datasets: same final FSC and map within the S2 tolerance, in fewer iterations.

## Required refactor
- wavg/storeWeightedSums: per-particle complex accumulator restricted to the band, plus κ/ε reduction. κ_i, coh_i and Δθ_i stored in metadata. MPI gathers Σκ, Σκ², Σκ·Δθ, Σκ·Δoffset into the existing change accumulators.
- checkConvergence() and updateAngularSampling(): accept weighted statistics, keep or read back the previous half-maps for S2, and track F_t.
- has_converged decoupled from the fixed wait counter. R2 retained only on the fallback path.

## Gold-Standard Guardrail
- S2 (the exact shell-by-shell FSC-change bound) is computed PER HALFSET (`for each halfset h`, as stated above) from that halfset's own consecutive half-maps — it never compares or mixes data across the two halves; the `max_k` certificate is taken over each halfset's own shell changes.
- S1 (`kappa_i`-weighted change) and S3 (objective flatness) are both computed from fresh, within-halfset posteriors only (`kappa_i` derives from `storeWeightedSums`'s existing per-iteration weighted-sum pass, already halfset-scoped by the existing MPI rank-to-halfset assignment) — no particle's `kappa_i` or `coh_i` is ever computed from or compared against the other halfset's data.
- **Critically, none of S1/S2/S3 ever reaches `wsum_model`** — they are stated explicitly to affect ONLY `checkConvergence()`'s stopping decision and `updateAngularSampling()`'s schedule-advance trigger, exactly like the already-validated Part A/R2 mechanism they extend. This means even if the kappa-weighting were somehow miscalibrated, the failure mode is "iterates too long or too short," never "which particles' data build the map" — the latter is the only failure mode `--split_random_halves` is designed to catch, and this mechanism cannot produce it by construction.
- The `N_eff >= N_min` guard (effective-sample-size floor before trusting the weighted statistic) applies identically and independently to each halfset's own computation — a cap, not a cross-half comparison.

## Related Notes
- [[00-MOC-RELION-CUDA-Optimization]]
- [[T3-Per-Particle-Adaptive-Budget-and-Convergence]] — this note explicitly supersedes that note's Part A/R2 (binary, heuristic-window exclusion), which remains as the fallback path when `N_eff < N_min`
- [[T3-FSC-Driven-Angular-Schedule]] — this note's S2 (exact per-shell FSC-change bound) is a more rigorous, provably-bounded alternative to that note's heuristic least-squares slope detector; the two could in principle be unified, but that note's `isReferencePlateau()` interface is untouched here and remains valid as currently specified
- [[T3-Freezing-and-Giving-Up-Null-Component]] — genuinely unstable particles end up with `kappa_i` near zero here automatically (rather than needing an explicit "give up" classification), which is the mechanism by which chronically non-convergent particles stop delaying convergence without ever being excluded from `wsum_model`; that note's earlier null-hidden-value proposal is withdrawn (it crossed the E-step/M-step boundary) — "giving up" is now understood purely as R1/the B engine's search cost reaching its natural floor, with this note's `kappa_i` handling the DOWNSTREAM convergence-statistic consequence
