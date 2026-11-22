---
tags: [relion, cuda, optimization, tier-3]
status: proposed (revised after EM/MAP framework audit)
impact: high
risk: medium
files: [src/ml_optimiser.cpp, src/ml_optimiser.h, src/ml_optimiser_mpi.cpp, src/healpix_sampling.cpp, src/healpix_sampling.h, src/ml_model.h, src/acc/acc_ml_optimiser_impl.h]
---
# T3: Per-Particle Certified Support Reuse, History-Ordered Search, and Quality-Aware Convergence Statistic

> [!warning] Revision round 6 (2026-11-21)
> **R1 is unsound as specified and parked behind M2.** The grid is perturbed every iteration (`--perturb 0.5` default, `ml_optimiser.cpp:735`), local windows are re-centred, and the drift bound misses scale/norm drift. R0 is dropped unless R1 is built. R2 → WP-SCHED.


## Bottleneck & Root Cause
No per-particle convergence state persists between iterations. Search width comes from the dataset-wide sigma2_rot/tilt/psi scalars (`healpix_sampling.cpp:695`, called at `5983, 6030`), identical for every particle. Per-particle PMAX, DLL, NORM and angular-drift signals are computed every iteration in `monitorHiddenVariableChanges()` (`9177`) and then discarded after being averaged into one scalar (`9263-9272`). `checkConvergence` (`10155-10158`) uses an unweighted mean over all particles. The cost problem: particles whose posteriors have not changed still pay for the full coarse search every iteration.

## Why the original mechanisms were withdrawn (framework audit)
- Tier 2 sigma narrowing and early per-particle local search. Sigma sets both the support and the prior weights at `healpix_sampling.cpp:695`, so this was a per-particle prior built from the particle's own past posteriors. That counts the data twice, and it cuts away about half of the model prior's mass with no bound (checks 2 and 3 fail).
- Tier 0 throttle. A stale top-K (K <= 8) posterior fed storeWeightedSums. Incremental EM tolerates stale q_i only if the retained mass is bounded and the objective is unchanged. A fixed K violates the first condition, and RELION's per-iteration changes to tau2, sigma2_noise, current_size, the grid and the priors violate the second (check 1 fails).
- Part B freeze. A point-mass posterior from an old reference was reused indefinitely. F_i drops by -log q_old(z*) every iteration, the reconstruction is over-sharpened, and sigma2_noise and sigma2_offset are biased low, which feeds overconfidence.
- Part A is valid and kept (stopping rule only).

## Proposed Optimization Strategy (revised)
### R0. ParticleQualityState (kept, re-scoped)
Keep the EMA drift/PMAX, the cohort-normalised composite score (Welford moments within (optics_group, defocusBucket) cohorts, merged across ranks of the same halfset with Chan's formula, using the previous iteration's moments), leastSquaresSlope(), and confidence_tier. These may decide ONLY (a) which particles attempt certified reuse and (b) evaluation order, i.e. which poses are evaluated first to get a tight d_ref for the File 4 (#4) Strategy A' bound pruning. They never change a prior, sigma2_*, the support, or the weights that reach the M-step.

### R1. Certified support reuse (replaces Tier 2 narrowing, the Tier 0 throttle and the Part B freeze)
After each full search, store per particle:
- S_i: the coarse-significant set produced by adaptive_fraction. Its size varies (no K cap); if it exceeds a storage cap, do not store it, and the particle always gets a full search, which is safe.
- d_excl_i: the smallest pass-0 diff2 among coarse samples outside S_i (one float).
- t_last_i: the iteration of that search.
Here diff2 means the pose-dependent pixel sum over shells up to that iteration's current_size.

At iteration t, for each particle that attempts reuse:
1. Fresh restricted evaluation. Run pass 0 under the current model on S_i only and take d_S = min over S_i of diff2_t, plus the current weights w_t(z) for z in S_i.
2. Lower bound for every excluded sample z:
   - Noise change: r = min over k of sigma2_{t_last,k} / sigma2_{t,k}, giving diff2' >= r * d_excl_i.
   - Reference change, by the reverse triangle inequality in the weighted L2 norm: diff2_t(z) >= (sqrt(r * d_excl_i) - sqrt(D_t))^2 whenever sqrt(r * d_excl_i) > sqrt(D_t).
   - D_t is the sum over k of N_k * 0.5 * Minvsigma2_{t,k} * (sum over s from t_last to t-1 of M_s(k))^2. M_s(k) is the per-shell-band maximum of |V_{s+1} - V_s| on the projector grid. This is valid because |CTF| <= 1, interpolation is a convex combination, and translations only change phase.
   - Shells added since t_last only add non-negative terms for z outside S_i. A current_size decrease forces a full search.
3. Certificate. Let Pi_t be the sum of current priors (pdf_class * pdf_orientation * pdf_offset) over the full coarse grid; these are small prior arrays, so this is cheap. Let B_lb be the bound from step 2. Accept if Pi_t * exp(-(B_lb - d_S)) <= delta_reuse * sum over S_i of w_t(z). Then the excluded mass under the current model is provably at most delta_reuse (default 1e-3).
4. If accepted: run the normal convertAllSquaredDifferencesToWeights with adaptive_fraction on these fresh weights, run pass 1 on the survivors, and call storeWeightedSums with fresh posteriors. If rejected: run a full search in the same iteration (with #4 A' pruning), then refresh S_i, d_excl_i and t_last_i.
5. Forced full search: any updateAngularSampling() step, any offset-range or grid change, a current_size decrease, or a change in the class count.
6. Tier 0 particles: no throttling. Their broad posteriors fail certification naturally; they save compute only through #4 A' pruning.
7. The certificate passes exactly where the old freeze intended to save compute (stable particles near a reference plateau) and fails automatically where freezing would have been wrong. Measure pass rates; a failed attempt costs only |S_i| extra evaluations. isReferencePlateau() from File 2 may gate the attempt as a heuristic, never as the guarantee.

### R2. Part A (kept, valid)
Particles with non_convergent_windows >= chronic_unstable_window_count are excluded from sum_changes_optimal_orientations / sum_changes_count (`9219-9222`). This affects only checkConvergence(). Add a cap: the excluded fraction must be <= 5% or the exclusion is suspended. Log the excluded set. Excluded particles still receive full, fresh E-steps.

## Required refactor (beyond the current code shape)
- getAllSquaredDifferences pass 0 accepts a per-particle sparse candidate list, reusing the Mcoarse_significant sparse path from pass 1.
- Persistent per-particle store (S_i as compact coarse indices, d_excl_i, t_last_i), keyed by global particle id and carried in the per-particle metadata that MPI already scatters and gathers each iteration, so it survives dynamic rank assignment.
- A model-history ring per halfset: per-iteration, per-class, per-shell vectors of max|delta V| and sigma2 (a few KB per iteration).
- Two-phase scheduling inside doThreadExpectationSomeParticles: certification attempts first, then failed particles join the full-search batch in the same iteration.
- Remove per-particle sigma narrowing, the top-K throttle and the point-mass freeze.

## Framework audit (revised design)
- Check 1: every posterior reaching wsum_model is recomputed under the current model.
- Check 2: excluded mass is at most delta_reuse by the certificate, plus the existing adaptive_fraction truncation.
- Check 3: the same certificate and delta apply to every particle, the prior is unchanged, and every particle's likelihood is the same function.

## Follow-up (added after a dedicated "freezing/giving-up/need-based-sampling/iteration-cut" review pass)
See [[T3-Freezing-and-Giving-Up-Null-Component]] (Part 1 maps directly to this note's R1), [[T3-Need-Based-Sampling-Gate-Branch-and-Bound]] (a block-level generalisation that makes R1's restricted re-evaluation cheap), and [[T3-Contribution-Weighted-Convergence]] (supersedes this note's R2/Part A).

## Follow-up (added after a per-particle HEALPix order review pass)
See [[T3-Per-Particle-Healpix-Order-Gradient-Certified-Stop]] Part C: a declared per-particle angular-trust parameter does not escape the double-counting pathology that already killed this note's withdrawn sigma-narrowing draft — the problem is what the prior is conditioned on (the same particle's own history), not whether the parameter is openly declared as a model extension.

## Follow-up (added after a cohort-behavior review pass)
See [[T3-Defocus-Cohort-Seeding-and-Prior]] Part A: R1's own-previous-pose seed is the baseline a cohort-informed seed must beat; expected gains are concentrated at iteration 1 and immediately after a sampling step-up, where R1's own history is least informative yet.

## Gold-Standard Guardrail
All stored supports, reference deltas and sigma2 histories are per halfset. Cohort moments are merged only across ranks of the same halfset. No particle is ever removed from reconstruction. Part A affects only the stopping decision.