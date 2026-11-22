---
tags: [relion, cuda, optimization, tier-3]
status: proposed (new; mixed verdict on the user's "pose+defocus cohort" hypothesis — part A/B sound, part C rejected with explicit numbers)
impact: low-medium (A: modest, mainly iteration-1/post-step-down; B: capped by measured mutual information, likely small)
risk: low (A, B as scoped) / n/a (C, rejected)
files: [src/ml_optimiser.cpp, src/ml_optimiser.h, src/ml_model.h, src/healpix_sampling.cpp]
---
# T3: Defocus-Cohort Seeding and a Reduced Defocus-Conditional Prior (Pose Dropped From the Cohort Key)

> [!warning] Revision round 6 (2026-11-21)
> **Archived.** A → #20; B dropped (model change); C kept as a rejected record. Details: `_review/T3-review.md`.


> Responds to the hypothesis: "particles with similar pose and defocus show similar behaviour during refinement; this could steer searches and speed up the process." Rigorously evaluated across three framings. The core correction to the hypothesis: **pose cannot be part of a legitimate cohort key** — see Part C and the Part B derivation below for why. Only defocus (and other pre-E-step metadata, e.g. optics group) survives.

## Part A — Cohort-informed seeding (sound, no new certificate needed)

**Claim validated.** For the branch-and-bound engine and R1, let `K` be the hidden-value set actually summed over this iteration, `s_i(k)` the per-candidate score under the current model, `Z_i = Σ_{k∈K} e^{-s_i(k)}`. For any reference point `r` chosen from the already-evaluated set `E`, `Z_i ≥ e^{-s_i(r)}`, so the discarded mass on the pruned set `P` satisfies `p_i(P) ≤ Σ_{k∈P} e^{-(L_i(k)-s_i(r))} =: B(r,P)`. **This inequality holds for every possible way `r` was chosen** — including a cohort-informed guess, or even an adversarial one. How `r` was picked never enters the validity argument, only the tightness of `B`.

**Correction to the naive "seed choice changes nothing" framing:** seed choice DOES change which candidates end up certified-prunable (a tighter `s_i(r)` makes every pruning test easier). What's actually invariant is that **any two seedings' resulting truncated posteriors agree to within `2ε`** of the true posterior and of each other — seeds change efficiency inside an unchanged `ε`-envelope, not correctness.

**Required preconditions (violate any of these and the argument breaks):**
1. The seed must be snapped to the actual grid `K` — on-grid, at the current healpix/oversampling level, inside the local-search prior window if active. A cohort-mean *continuous* pose is not a term of `Z_i`; using one directly would invalidate `Z_i ≥ e^{-s_i(r)}`.
2. `s_i(r)` must be computed *exactly*, under the same prior and per-particle terms as every other candidate — never a cohort-predicted surrogate score (that would be a new, unproven certificate).
3. Cohort data may reorder work; it may never set or loosen the per-particle `ε`.
4. Cohort tables must be frozen at E-step start, built from the SAME halfset only. In-iteration-updated tables would make the pruned set depend on MPI/thread scheduling (breaks reproducibility); cross-halfset tables would leak influence (bounded by `ε` total variation per particle, but nonzero) — within-halfset frozen tables keep that leak exactly zero.

**Expected value:** bounded above by `work(default seed) − work(oracle seed)`. Instrument `s_i(r_default) − min_K s_i` before building anything — R1's existing own-previous-pose seed is likely already close to optimal for most particles in later iterations. Realistic gain window: iteration 1, immediately after a healpix-order step-up, and particles whose own previous pose was unreliable.

## Part B — Defocus-conditional prior, reduced form (sound, conditional on measurement)

**Why "pose" must be dropped from the cohort key entirely.** Two cases, both fail:
- If the pose-bucket comes from the particle's OWN previous-iteration pose: `p(φ | b, bucket(φ_prev))` is the particle's own history used as a prior — this is exactly the double-counting failure mode that already killed an earlier per-particle sigma-narrowing draft.
- If the pose-bucket is the hidden variable's OWN coarse cell: `p(φ | b, bucket(φ))` adds nothing beyond `p(φ | b)` at finer resolution — it collapses into the same quantity.

Only covariates fixed from metadata *before* the E-step survive as legitimate cohort keys: **defocus bucket, optics group, possibly micrograph**.

**Design (if the gate below is satisfied):**
- Replace `pdf_class[c]` with `pi_cls[h][b][c]` and `pdf_direction[c](d)` with `pi_dir[h][b][c](d)`, where `h` = halfset, `b` = `defocusBucket(part)` (reusing the existing quantizer from `[[T3-Per-Particle-CTF-Envelope-Fourier-Cutoff]]`).
- M-step: split the existing weighted-sum accumulators by `b`: `W_hb[c](d) = Σ_{i ∈ h, bucket(i)=b} Σ_{ψ,t} w_i(c,d,ψ,t)`.
- **Shrink toward the existing global estimate** (handles sparse buckets): `pi_dir[h][b][c](d) = (W_hb[c](d) + κ·pdf_direction[h][c](d)) / (W_hb[c] + κ)`, same pattern for `pi_cls`. Apply a floor `pi ≥ pi_min > 0` and renormalize — never a hard gate.
- E-step: **substitute** (never multiply) `pi_dir[h][b(i)][c](d)` for `pdf_direction[c](d)`, and **only in the `NOPRIOR` / global-search branch**. Multiplying would double-count via the law of total probability (`pdf_direction` is already the marginal `Σ_b p(b)·p(d|b)`).
- **Must not touch local search.** RELION's local-search branch already uses `directions_prior * psi_prior`, a Gaussian centered on the particle's own previous pose — which already absorbed the population prior. Applying this cohort prior there too would re-apply the same prior information every iteration, compounding to an effective exponent of roughly `n` after `n` iterations. This is a specific, serious bug this evaluation caught, not a hypothetical.

**Mandatory gate before building:** measure `I(direction; defocus_bucket) = Σ_b p(b)·KL(p(·|b) ‖ p(·))` on existing `run_data.star` posteriors from a real dataset. This mutual information is the hard ceiling on the average compute gain (it enters the branch-and-bound score as `-log π`, raising the lower bound for implausible directions only in proportion to how informative the prior actually is). A physical mechanism exists (e.g. ice thickness correlating with both defocus and preferred orientation), but it is expected to be small — do not build this without first measuring it.

## Part C — A cohort-tightened DETERMINISTIC bound for certified pruning: REJECTED

**No useful deterministic cohort-tightened bound exists.** Three arguments:

1. **The worst case is trivial.** Particles are conditionally independent given the model. Any cohort statistic (e.g. a concentration region `R`) is a function of other particles and the model only — not of particle `i`'s own data. For any fixed `R` short of the whole grid, one can construct `X_i` (place the true signal at some `k' ∉ R` and scale it up) such that `p_i(K∖R) → 1`. **The cohort carries zero worst-case information about a specific particle.**

2. **The tightest possible cross-particle inequality is quantitatively vacuous.** Even between two particles with *identical* CTF and noise, certifying any pruning via the reverse triangle inequality requires roughly **4.8N** of signal mismatch (N = number of whitened Fourier components) — but real cryo-EM per-pixel SNR only provides roughly **0.02N to 0.2N**. Short by a factor of **25 to 250**. Averaging over a cohort of `n` particles doesn't fix this (the bound only improves to `N(1+1/n)`, still far short), and an aligned cohort average just reduces to the reference itself. **Not one candidate could ever be certified-pruned this way, at any cohort size.**

3. **The statistical (non-deterministic) alternative is a worse version of the already-rejected flat-posterior idea.** A conformal/order-statistic calibration gives only a MARGINAL guarantee (true on average over the cohort, not worst-case) — on the failure event, missed mass is unbounded (up to 1), which is strictly worse than the flat-posterior mechanism's finite (if 1000x-too-loose) certified bound. Worse still: **cohort membership here is keyed on pose — the quantity being estimated — so membership is selected on the outcome**, a basic conditioning-on-the-outcome error. Failures concentrate on rare views and minority conformations; pruning them specifically starves their `pdf_direction`, shrinking the cohort region further — a self-reinforcing preferred-orientation feedback loop, the same failure mode already flagged for the withdrawn direction-dependent-cutoff idea, but now self-inflicted through the cohort mechanism itself.

**The only legitimate route from cohort information to tighter certified pruning is Part B**: a fresh, metadata-keyed prior entering the existing per-particle branch-and-bound score on that particle's own data — never a direct cross-particle bound.

## Gold-Standard Guardrail
- Part A: cohort seed tables are built from within-halfset data only, frozen at E-step start; seed choice affects only which candidates get evaluated first, never which weights reach the M-step or what the certified `ε` is.
- Part B: `pi_cls`/`pi_dir` are estimated per halfset from that halfset's own particles only, exactly mirroring the existing `pdf_class`/`pdf_direction` halfset scoping. The prior is a declared, disclosed model extension (exact EM on an extended model), not an approximation requiring a discard-mass bound — but it must still be measured for `I(direction; defocus_bucket)` before being trusted to help.
- Part C: rejected; no guardrail needed, as nothing is proposed for implementation.

## Related Notes
- [[00-MOC-RELION-CUDA-Optimization]]
- [[T3-Per-Particle-CTF-Envelope-Fourier-Cutoff]] — owns `defocusBucket()`, reused here as the cohort key
- [[T3-Per-Particle-Adaptive-Budget-and-Convergence]] — owns R1, whose own-previous-pose seed is the baseline Part A must beat
- [[T3-Need-Based-Sampling-Gate-Branch-and-Bound]] — owns the certified branch-and-bound score `s_i(k)` that Part A seeds and Part B's prior feeds into; also owns the G2 finding (a closely related "hold at coarser grid" rejection) that Part C's argument extends
- [[T3-Direction-Dependent-Sampling-and-Box-Size]] — the earlier withdrawn mechanism whose preferred-orientation feedback-loop failure mode Part C shows recurs, self-inflicted, in the cohort-statistical framing
- [[T3-Freezing-and-Giving-Up-Null-Component]] — owns the flat-posterior rejection that Part C's statistical alternative is shown to be strictly worse than
