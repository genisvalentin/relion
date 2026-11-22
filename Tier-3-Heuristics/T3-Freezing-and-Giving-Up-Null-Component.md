---
tags: [relion, cuda, optimization, tier-3]
status: revised (round 5). Part 2 rewritten after the user correction "freezing/giving up is only for the E-step, not the M-step". The null hidden value (the former proposal's symbol for a zero-signal hypothesis) is withdrawn. Part 1 is unchanged.
impact: medium (Part 1 via R1 + B). Part 2 adds no new mechanism.
risk: low (no code path beyond R1 and the B engine)
files: [src/ml_optimiser.cpp, src/ml_optimiser.h, src/acc/acc_ml_optimiser_impl.h]
---
# T3: Freezing and Giving Up Are Both E-Step Search-Cost Reductions Only (R1 + Branch-and-Bound at Their Limit)

> [!warning] Revision round 6 (2026-11-21)
> **Archived.** No mechanism; remove the in-run quarantine wording. Details: `_review/T3-review.md`.


## Scope rule (governs both parts)
Freezing and giving up may change only HOW CHEAPLY a particle's E-step posterior is computed. They may never change WHAT the M-step does with it. Every particle, frozen, given up or normal, is treated the same way:
- its posterior is over RELION's global grid G_t;
- every hidden value is scored with the same likelihood;
- the posterior is recomputed fresh this iteration;
- discarded mass is certified to be at most delta;
- storeWeightedSums runs the unchanged accumulation: wsum_model data and weight, wsum_sigma2_noise from X - CTF*P_z, sigma2_offset, scale/norm, pdf_class and pdf_direction, all normalised exactly as in RELION.
Every particle's total backprojected weight is sum_z w(z) = 1.

## Part 1 - Freezing converged particles: already answered by R1 (unchanged)
- R1 (Per-Particle Certified Support Reuse) is the compliant freeze. It does a fresh pass 0 on the stored support S_i under the current model. It then bounds every excluded sample using r*d_excl_i and the reverse-triangle drift bound D_t, and accepts only if the excluded mass is <= delta_reuse. Fresh posteriors go to storeWeightedSums. If the certificate fails, a full search runs in the same iteration.
- Combined with the B mechanism (Need-Based Sampling Gate), the restricted evaluation also prunes S_i block by block. A frozen particle costs about |S_i|*(K_0/K_max)^2 + n_survivors*N_pix + O(N_pix).
- Ruled out:
  - (i) Skipping the E-step and reusing the old posterior fails check 1. A certified-perturbation version is vacuous: |d_t(z) - d_tlast(z)| <= sqrt(2d)*D_t + (1/2)D_t^2 (+ noise-ratio term). At a significant sample sqrt(2d) ~= sqrt(N_pix), so bounding the TV distance by delta needs D_t <~ delta/sqrt(N_pix), which fails once the reference moves at all.
  - (ii) Leaving the particle out of wsum is a selection based on the particle's behaviour. Converged particles are the high-SNR ones, so removing them pulls the reconstruction and sigma2_noise toward the unconverged population.

## Part 2 - Giving up on particles: R1 + B at their limit; no new mechanism

### Why the withdrawn null-component design crossed the E-step/M-step boundary
1. The null hidden value could not be an ordinary hidden value. Its reference was fixed at 0, so storeWeightedSums had to treat its mass specially:
   - no backprojection;
   - |X_k|^2 instead of |X_k - CTF*P_z,k|^2 added to wsum_sigma2_noise;
   - no share in the offset, scale/norm and direction accumulators, whose denominators became sum_i(1 - r_null,i) instead of N.
   Any component with a fixed reference needs this, so the special-casing was structural, not an implementation detail.
2. The effect was soft removal driven by the particle's own fit. Particle i's total backprojected weight became 1 - r_null,i. For a given-up particle (r_null -> 1 - delta_null) that is removal from the reconstruction, the continuous form of the exclusion gates this vault withdrew.
   - Its unexplained image power was booked as noise. That raises sigma2_noise, lowers W for every particle in the next iteration, and so feeds back into every particle's likelihood.
   - Per-halfset signal mass also changed the effective particle count behind tau2/SSNR and the gold-standard FSC.
3. Checks 1-3 did not catch it because they audit how faithfully the E-step follows the current model. The null component changed the model itself: a new mixture component with a fixed reference and a learned prior. The E-step then computed that new model's posterior exactly, so the checks pass trivially. The boundary convention is a separate and stronger rule: a compute saving may not come from a change to the model or the M-step.
4. The saving and the M-step change could not be separated. Two certificates depended on the null component's mass being part of the normaliser Z: the within-iteration skip certificate, and the cross-iteration R1 certificate with S_i = {null}. Without the null component's M-step role, neither has any mass to compare against. The mechanism was a model change presented as an optimisation, and it is withdrawn as a whole.

### No-skip lemma: what giving up can mean under the unchanged model
Under the unchanged model, all posterior mass lies on signal hidden values: Z = sum over z in G_t of prior(z)*exp(-d(z)).
- A certified prune of a set P needs sum_P U <= delta*S_lower, with S_lower <= sum of fully-evaluated survivors' weights <= Z.
- So at least one signal sample must be fully evaluated, and the kept set must carry at least 1 - delta of Z.
- "Stop searching the references" is therefore never a certifiable E-step outcome on its own. A particle that reached storeWeightedSums with no signal support would be removed from reconstruction.
The cheapest valid E-step for any particle is: find a set carrying at least 1 - delta of the mass, and certify the rest. That is exactly the B branch-and-bound within an iteration and R1 across iterations. Giving up is the limit of those two mechanisms, not a separate mechanism.

### Design: giving up = R1 + B at their natural limit
1. Within an iteration: the B engine, unchanged.
   - Seeds come from R1's stored S_i (the particle's own last support) or from the n_seed best samples by LB_0. The null-component seed is removed.
   - Pruning happens at every shell block with sum U <= delta_{p,j}*S_lower.
   - A particle whose wrong poses separate at low shells is cut to a handful of full evaluations.
   - A particle whose low-shell evidence does not separate poses (junk or very low SNR) gets a near-full exact search. That is correct: its exact posterior under the model really depends on all shells. Per the B note's G2, an unevaluated shell can shift a pose's score by up to 2*a_k*B_k, so no deterministic certificate can do better. This is the safe failure mode.
2. Across iterations: R1, unchanged.
   - S_i is whatever adaptive_fraction support the last full search produced. There is no special null-component support type.
   - Every particle gets the same certificate: same delta_reuse, same drift bound D_t, same noise ratio r.
   - A hopeless particle passes R1 exactly when its own support is stable under the current reference drift, like any other particle. Otherwise it gets a full search in the same iteration.
3. Attempt scheduling, which affects cost only, never the guarantee. As R1 step 7 already allows, a heuristic may decide whether to ATTEMPT reuse. Example: skip the attempt for a particle whose certificate failed last iteration and whose |S_i| is large, because a failed attempt wastes |S_i| evaluations. The heuristic never decides acceptance, never changes delta and never changes what reaches storeWeightedSums. A skipped attempt just means a full B search.
4. Composition and guarantee: identical to the B note.
   - Discarded mass <= delta_prune (+ delta_reuse on the R1 path) (+ RELION's 1 - adaptive_fraction).
   - The renormalised posterior is within TV distance delta of the exact one, so every bounded M-step statistic F is within 2*delta*sup|F|.
   - The same bound holds for every particle.
5. Diagnostics only; the EM loop never reads them. Per particle, log:
   - the B certificate (mass_retained_lower_bound);
   - the shell-depth histogram;
   - the R1 pass/fail history;
   - Lambda_i = Xi2_i - min_z d(z), the best pose's log-likelihood gain over an empty image. It is free because Xi2 is already formed and the best survivor is always fully evaluated.
   These support curation decisions a human makes outside the run, for example removing junk before a re-run, or declaring an extra ordinary junk class in classification that the normal M-step updates like every other class. No in-run gate reads them.
6. Genuinely unstable particles (diffuse exact posterior) have no compliant E-step shortcut, because their mass really is spread. Their M-step cost (many significant samples in storeWeightedSums) is RELION's baseline and is not touched here. They stop delaying convergence through the kappa-weighting in the C note, which affects only checkConvergence() and updateAngularSampling(), never wsum_model.

### Considered and rejected
- Null hidden value (the previous design): rejected for the reasons above.
- Per-particle delta_i reallocation: a larger certified discard budget for "hopeless" particles, with sum_i delta_i <= N*delta_prune per halfset. The overall M-step error bound would be unchanged (sum_i 2*delta_i*sup|f|). It is still rejected because:
  - it breaks the R1/B check-3 rule that the same delta applies to every particle;
  - it makes per-particle M-step precision depend on the particle's behaviour;
  - it buys only log(delta_i/delta_prune) nats of pruning gap (about 4.6 nats from 1e-3 to 1e-1), which is negligible next to the sum 2*a_k*B_k slack that actually blocks pruning for junk.
- Behaviour-based shell skipping for a particle: already rejected in the B note (G2). A static per-particle ceiling derived only from metadata belongs to the CTF-Envelope note.
- Reusing a stale posterior, or dropping the particle from wsum: already ruled out in Part 1.

- **Multi-iteration "detect chronic flatness, then reuse a cheap posterior" for junk/noise (considered and rejected, deeper investigation):** the intuitive case for this (a flat posterior implies low MAP "pull," so a bounded, disclosed departure from exact MLE might be worth it) was investigated rigorously and rejected on its own terms, not just on framework-purity grounds.
  - The premise is false as stated: flatness does not imply low pull. A coherent, near-isotropic contaminant (ice, a bead, an aggregate) produces a flat orientation posterior yet contributes its FULL signal energy, because its backprojection is nearly constant across poses and so adds coherently rather than cancelling. `Lambda_i` only bounds the part of a particle's pull that is aligned with the CURRENT reference — never the orthogonal component, which is exactly the part that causes contamination damage.
  - A random-energy-model argument shows pure noise cannot actually stay flat for long: a noise-only posterior collapses onto a handful of poses within the first few iterations, once the reference's signal energy crosses roughly 20-30 nats (which real references cross almost immediately). So a particle that stays flat for MANY consecutive iterations is never genuine noise — it is either (a) a coherent blob-like contaminant (which DOES have real pull, contradicting the premise), or (b) a genuine, real, but currently under-represented viewing angle the reference has not yet learned. Cutting effort on case (b) specifically blocks the reference from ever acquiring that view — a self-reinforcing feedback trap that exact EM can escape and a frozen version cannot.
  - The certified worst-case bias for the multi-iteration reuse mechanism, using the same reverse-triangle drift bound R1 already relies on, comes out to roughly 1000x looser than the existing `delta_prune` budget, and does not improve for any re-validation cadence `M >= 2` (the structural blocker, a drift term scaling with `sqrt(Xi2)`, is the SAME wall that already makes R1 fall back to a full search for flat particles today — this proposal does not route around it, it just rediscovers it one level up).
  - The option is dominated by its own honest alternative: if an operator is willing to accept bias this large, explicitly zeroing the particle's weight (a declared quarantine, see below) has HALF the worst-case bound for MORE compute saved, with no stale-reference hysteresis risk.
  - **Legitimate alternative, offered instead (not yet designed in detail, future work if pursued):** explicit, disclosed quarantine — zero a particle's M-step weight outright when `Lambda_i` stays below a threshold with a stably high-entropy posterior for `K` iterations, log it plainly ("MAP computed on N minus |J| particles"), force a full re-check periodically (and on every `updateAngularSampling()` step) so genuine rare views get re-admitted once the reference catches up. This is exact MAP on a declared, smaller dataset, not an approximation with a hidden bias — fundamentally different from quietly reusing a stale/cheap posterior. A model-level alternative (a declared null class with its own prior) would make `Lambda_i` exactly the right diagnostic, but is a modeling choice, not a compute-saving mechanism, and saves no compute on its own.

## Required refactor
- Nothing beyond R1 and the B engine.
- Remove everything the previous version added:
  - the null component without a pose in hidden-value enumeration, exp_Mweight indexing and the significance/adaptive_fraction logic;
  - its prior and the prior's M-step update;
  - the wsum_sigma2_noise redirection;
  - the signal-mass normalisation of the offset/scale/norm/direction accumulators;
  - the r_null metadata column;
  - the B engine's seed path for a diff2 computed outside the projection kernels;
  - R1's null-component support type.
- Add: the Lambda_i diagnostic column and the R1 attempt-scheduling flag. Both are metadata only, gathered over MPI like the existing certificate.

## Gold-Standard Guardrail
- Part 1 and Part 2 inherit R1's and the B engine's guardrails unchanged. Stored supports, reference deltas, sigma2 histories and the reference constants E_k(c,d) are per halfset. Cohort data is merged only across ranks of the same halfset. Certificates are recomputed fresh every iteration under that halfset's own model. There is no cross-half pathway.
- No particle is ever removed from or down-weighted in the reconstruction. Freezing and giving up change only search cost and frequency, never whether or how storeWeightedSums backprojects the particle. Every particle's total accumulated weight is 1. No accumulator is redirected or renormalised by any per-particle quantity.
- The same delta_prune, delta_reuse and bound-construction rules apply to every particle in both halfsets. Attempt scheduling can change cost, never acceptance.
- Diagnostics (Lambda_i, certificates, depth histograms) are written for human review only. Any action on them is a curation decision outside the EM loop, never an automated in-run gate.

## Related Notes
- [[00-MOC-RELION-CUDA-Optimization]]
- [[T3-Per-Particle-Adaptive-Budget-and-Convergence]] — owns R1. Part 1 and Part 2 design item 2 are R1 unchanged.
- [[T3-Need-Based-Sampling-Gate-Branch-and-Bound]] — Part 2 design item 1 is that engine unchanged. Its seed list no longer includes a null component.
- [[T3-Contribution-Weighted-Convergence]] — kappa-weighting handles chronically unstable particles at the stopping-decision level only.
- [[T3-Certified-Partial-Shell-Bound-Pruning]] — shares the budgeted-pruning primitive (exact cumulative-mass selection, provable bound on discarded mass).
- [[T3-Per-Particle-CTF-Envelope-Fourier-Cutoff]] — the only compliant place for a static per-particle shell ceiling, derived from metadata and declared before the run.
