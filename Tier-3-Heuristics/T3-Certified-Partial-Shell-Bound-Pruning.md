---
tags: [relion, cuda, optimization, tier-3]
status: proposed (revised after EM/MAP framework audit)
impact: high
risk: medium
files: [src/ml_optimiser.cpp, src/ml_optimiser.h, src/acc/acc_ml_optimiser_impl.h, src/acc/cuda/cuda_kernels/diff2.cuh]
---
# T3: Certified Partial-Shell Bound Pruning and Exact Mass Selection for the Coarse Pass

> [!warning] Revision round 6 (2026-11-21)
> **Superseded:** A′ → #20 (gated M1); exact partial-sort B → #25. The zero-fill bound is nearly vacuous (it drops the noise floor of unevaluated shells). Details: `_review/T3-review.md`.


## Bottleneck & Root Cause
The E-step evaluates every orientation, translation and class combination in the coarse pass (pass 0) before sorting weights to find `exp_significant_weight`. Two-pass loop entry (`src/ml_optimiser.cpp:4557`): `int nr_sampling_passes = (adaptive_oversampling > 0) ? 2 : 1;`. After all pass-0 diff2 evaluations, `convertAllSquaredDifferencesToWeights` (`8131-8186`) sorts the full `exp_Mweight` array, which is O(N log N) (sort at `8138`). It then walks from the largest weight down until the cumulative weight exceeds `adaptive_fraction * exp_sum_weight` (default 0.999). The class gate at `7190` skips only classes with zero prior, and it runs after diff2 is computed. Root cause: nothing in pass 0 can prove a sample negligible before paying for its full diff2.

## Why the original Strategy A was withdrawn (framework audit)
- ub = pdf_class * exp(-0.5*exp_min_diff2) does not bound a class's posterior mass. It is on the absolute scale while exp_sum_weight is on the min-shifted scale; read literally it underflows to 0 and skips every gated class. It uses the global minimum, not the class minimum. It bounds one sample, not the class's sum over all (orientation, translation) samples, and it omits the pdf_orientation and pdf_offset factors. The extra 0.5 probably applies the 1/2 already carried by diff2 accumulation a second time (verify in diff2.cuh).
- Because the discarded mass is not bounded, it removes class mass from wsum_pdf_class. pdf_class then shrinks the next iteration and skipping strengthens: an unbounded, self-reinforcing bias in class occupancy.
- `7190` runs after diff2, so the original skip saved only exp and bookkeeping work. Moving it earlier is circular.
- Check 1 passed (all inputs are current-iteration), so only the bound needed replacing.

## Proposed Optimization Strategy (revised)
### Strategy B (kept, exact)
Replace the full sort at `8138` with exact cumulative-mass selection: quickselect-style partitioning that tracks the running sum of the upper partition. It must return the same `exp_significant_weight` value as the full sort, and every weight at or above that value is kept, so tie behavior is unchanged. Expected cost is O(N). Acceptance test: identical significant sets against the current sort on recorded Mweight dumps.

### Strategy A' (replacement): certified partial-shell bound pruning in pass 0
1. Invariant. In non-CC mode, diff2(z) = const + sum over pixels of 0.5 * Minvsigma2 * |X - CTF*P_z|^2, and every per-pixel term is non-negative. The partial sum over shells up to k1, LB_k1(z), is therefore a rigorous lower bound on the same sample's full diff2(z).
2. Weight upper bound. U(z) = pdf_class(c) * pdf_orientation(z) * pdf_offset(z) * exp(-(LB_k1(z) - d_ref)). d_ref is the full diff2 of a sample actually evaluated in full. S_lower is the sum of exact weights of all fully evaluated samples on the same d_ref-shifted scale, so S_lower <= exp_sum_weight.
3. Budgeted prune (the adaptive_fraction rule applied to bounds). Take samples in increasing order of U(z) and prune the largest prefix P whose total bound satisfies sum over P of U(z) <= delta_prune * S_lower. The true discarded mass is then at most delta_prune * exp_sum_weight, which is provable. Pruned samples get Mweight = 0 and Mcoarse_significant = false, so pass 1 never sees them.
4. Class-level skipping follows automatically. If the summed U over a whole class fits the remaining budget, that class's full-shell diff2 is never computed. A small pdf_class tightens the bound, but a class that actually fits this particle has a small LB and cannot be pruned. The data decides, not the prior alone.
5. Find a tight d_ref early. Fully evaluate the neighbourhood of the particle's previous best pose and class first; RELION already stores the old pose per particle for local-search priors. History decides only the evaluation order. It never decides whether a sample is eligible.
6. Per-particle certificate. Record mass_retained_lower_bound = adaptive_fraction * (1 - delta_prune), or the exact computed value, as a new per-particle diagnostic. Default delta_prune = 1e-3 <= 1 - adaptive_fraction, so total discarded mass is at most about 2e-3 per particle per iteration, recomputed every iteration under the current model.
7. Gating. Disabled under do_firstiter_cc and CC modes, because the non-negative-sum structure does not hold for the CC score. Works for any nr_classes, including K=1, where it prunes orientations and translations.

## Required refactor (beyond the current code shape)
- Radius-sorted pixel layout per particle (one permutation shared by Fimg, Minvsigma2 and CTF arrays) so each shell prefix is a contiguous range.
- Two-stage diff2 kernels. Stage 1 computes LB_k1 for all coarse samples, at a cost of roughly (k1/k_coarse)^2 of a full evaluation. A device reduction then computes U, S_lower and the budgeted prune. Stage 2 finishes the surviving samples over the remaining pixel range and adds to LB, so nothing is recomputed.
- getAllSquaredDifferences pass 0 must accept a per-particle sparse candidate list, reusing the Mcoarse_significant sparse path that pass 1 already has.
- convertAllSquaredDifferencesToWeights treats pruned samples as exact zeros and propagates the per-particle certificate.

## Framework audit (revised design)
- Check 1: every weight reaching wsum_model is computed fresh under the current model.
- Check 2: discarded mass <= delta_prune * S, proven from the non-negativity of per-pixel terms.
- Check 3: every surviving sample of every particle is compared over the same coarse shell set, with the same delta for all particles.
- Residual bias matches adaptive_fraction: at most delta per particle per iteration, logged, and recomputed each iteration.

## Gold-Standard Guardrail
Uses only the particle's own halfset references and that halfset's pdf_class, pdf_direction and sigma2_offset. No cross-half information.

## Extension: Prior-Aware Pruning of Sparse Directions (absorbs the former #18 proposal)

> The former [[T3-Direction-Dependent-Sampling-and-Box-Size]] (finding #18) proposed a per-direction hard shell cutoff. A second review (EM/MAP framework audit) found this invalidated the framework — it made diff2 compare different hidden values of the same particle under different pixel sets, collapsing posteriors onto sparse directions via a feedback loop through `pdf_direction`'s own accumulation. It is replaced below by folding `pdf_direction` into the SAME certified bound used above, rather than a separate per-direction cutoff mechanism.

### Bottleneck & Root Cause (the #18-specific part)

RELION's SNR model (tau2_class, data_vs_prior_class, sigma2_noise) is radially isotropic. Many coarse-pass directions have low historical density in `mymodel.pdf_direction[iclass](idir)`, which is accumulated at `8728` and applied as a soft Bayesian prior in the E-step at `7230-7236`. Yet each of these directions still pays the full coarse-size diff2 for every particle.

### Why the original #18 mechanism was withdrawn
- A per-direction shell cutoff makes diff2 for different hidden values of the same particle sum over different pixel sets, so one posterior compares likelihoods from different models (check 3 at the hidden-variable level). Omitting the excluded shells lowers diff2 at sparse directions by thousands of units, collapsing the posterior onto them. Filling them with |X|^2 deterministically suppresses the true match at sparse directions, and the accumulation at `8728` turns that into a feedback loop that changes the model's fixed point.
- The 0.2x / 0.8x-of-median buckets are an unbounded heuristic (check 2). Pass-0 errors carry into pass 1 through Mcoarse_significant. The prior is counted twice (it is already applied at `7230-7236`).
- Anisotropic resolution, if wanted, belongs in the model (directional SSNR or tau2) and must be used consistently in E and M. That is out of scope for a compute optimisation.

### Proposed Optimization Strategy (#18-specific)
1. No per-direction shell cutoff. Every sample that survives to a full evaluation uses the identical coarse shell set.
2. Use #4 Strategy A' with pdf_direction in the bound: U(z) = pdf_class * pdf_direction(idir) * pdf_psi/offset terms * exp(-(LB_k1(z) - d_ref)), where LB_k1 is the shell-prefix lower bound, which is rigorous because every per-pixel term is non-negative. Apply the budgeted prune: sum over pruned samples of U <= delta_prune * S_lower.
3. Sparse directions are pruned after the cheap stage-1 prefix only when their bound fits the budget for this particle. A particle that genuinely matches a sparse direction has a small LB there, so it survives and gets a full evaluation. The data decides; the prior only tightens an already provable bound.
4. Optional multi-stage prefixes (k1 < k2 < k_coarse), using the same prefix schedule for all directions and particles.
5. Dispatch kernels by survival lists, not by density buckets.
6. Monitoring: per iteration, the pruned-mass certificate per particle and the per-direction prune rate against pdf_direction. By construction the bias in pdf_direction is at most delta_prune per particle per iteration, so no unbounded feedback loop is possible.

### Required refactor (#18-specific)
The same as #4 A': radius-sorted per-particle pixel layout, two-stage diff2 kernels (prefix lower bound, budgeted prune, completion of survivors), and sparse candidate lists in pass 0. This note should be merged into #4 as its pdf_direction-aware bound term.

### Framework audit (#18-specific)
- Check 1: fresh weights.
- Check 2: discarded mass <= delta_prune * S, provable.
- Check 3: the likelihood definition is identical for every hidden value and every particle; the prior enters only through its exact multiplicative role.

### Gold-Standard Guardrail (#18-specific)
pdf_direction, pdf_class and the references are all per halfset, so the mechanism is symmetric and uses no cross-half information.

## Follow-up (added after a dedicated per-particle sampling-gate review pass)
See [[T3-Need-Based-Sampling-Gate-Branch-and-Bound]], which generalises this note's single-checkpoint, pass-0-only bound to a multi-block mechanism spanning both passes.

## Related Notes
- [[00-MOC-RELION-CUDA-Optimization]]
- [[T3-Per-Particle-Adaptive-Budget-and-Convergence]] — shares the certified-bound-pruning mechanism's infrastructure (radius-sorted pixel layout, two-stage diff2 kernels)
- [[T3-Per-Particle-CTF-Envelope-Fourier-Cutoff]] — orthogonal: a per-particle forward-model term (fixed from metadata), not a pruning mechanism
