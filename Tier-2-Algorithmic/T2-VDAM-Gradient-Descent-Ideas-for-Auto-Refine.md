---
tags: [relion, cuda, optimization, tier-2]
status: proposed
impact: high
risk: high
files: [src/ml_optimiser.cpp, src/ml_optimiser.h, src/ml_optimiser_mpi.cpp, src/backprojector.cpp, src/backprojector.h, src/ml_model.h]
---

# T2: What RELION's VDAM (Gradient-Descent) Path Already Does, and What Is Worth Borrowing for Auto-Refine

> [!warning] Revision round 6 (2026-11-21)
> Three citation errors are corrected in `_review/T2-review.md` §13:
> - the quoted `updateSubsetSize()` branch is the non-auto-refine branch; auto-refine uses `grad_ini_subset_size·2^auto_subset_size_order`;
> - the quoted default subset sizes are from the 2D branch;
> - the `grad_ini/fin_resol` CLI default is -1.
>
> 13a is now a fallback to #27. 13b is an optional spike (X1). 13c is merged into #28.


> Investigated directly (no delegation) in response to: "Is there anything worth exploring in that [SGD/VDAM] search path for 3D refinements?" All citations verified against `3dem/relion` @ `afdd81670886e26362bd9d6d006f3e06ab481765`, cross-checked against RELION 5.0 official documentation (relion.readthedocs.io).

## What VDAM actually is, confirmed in code

RELION's `--grad` mode (`gradient_refine`, `src/ml_optimiser.cpp:842`) is "Variable-metric Gradient Descent with Adaptive Moments" (VDAM, officially introduced in RELION 4.0, documented at relion.readthedocs.io/Whats-new.html). It replaces, for the classes/iterations it runs, **three** of the standard EM algorithm's expensive steps with cheaper approximations:

**1. Mini-batch E-step instead of full-dataset E-step, on a growing schedule.**
`MlOptimiser::updateSubsetSize()` (`src/ml_optimiser.cpp:9988` on) sets a per-iteration `subset_size`:
```cpp
// src/ml_optimiser.cpp:10020-10031 (do_grad && do_auto_refine branch)
if (iter < grad_ini_iter) {
    subset_size = grad_ini_subset_size;
} else if (iter < grad_ini_iter + grad_inbetween_iter) {
    subset_size = grad_ini_subset_size +
                  ROUND((RFLOAT(iter - grad_ini_iter) / RFLOAT(grad_inbetween_iter)) *
                        (grad_fin_subset_size - grad_ini_subset_size));
} else {
    subset_size = grad_fin_subset_size;
}
```
`grad_ini_subset_size`/`grad_fin_subset_size` (`src/ml_optimiser.cpp:868-869`) default to dataset-size-scaled values (`src/ml_optimiser.cpp:2546-2582`, e.g. `XMIPP_MAX(XMIPP_MIN(dataset_size*0.005, 10000), 200)` initial, growing toward `XMIPP_MAX(XMIPP_MIN(dataset_size*0.05, 100000), 1000)` final). Particles entering each mini-batch are chosen by `mydata.randomiseParticlesOrder(random_seed+iter, do_split_random_halves, subset_size)` (`src/ml_optimiser_mpi.cpp:3921`) — **uniform random**, no quality/confidence weighting.

**2. A growing resolution limit, independent of the mini-batch schedule.**
`grad_ini_resol` -> `grad_fin_resol` (`src/ml_optimiser.cpp:866-867`, defaults 35 A -> 15 A, `src/ml_optimiser.cpp:1231-1234`) caps the Fourier shells used, analogous to [[T3-Per-Particle-Adaptive-Budget-and-Convergence]] but applied dataset-wide on an iteration-count schedule rather than per-particle on a CTF-based one.

**3. A single-pass, momentum-smoothed reconstruction update instead of iterative gridding correction.**
Standard EM's `maximization()` calls `BackProjector::reconstruct(..., gridding_nr_iter, ...)` with `gridding_nr_iter = 10` (default, `src/ml_optimiser.cpp:574, 1306`) — ten full real/Fourier-space round-trip FFT correction passes over the (padded) volume, **per class, every iteration**. This is a real, previously-unaudited M-step cost that none of the Tier 1/2 CUDA/MPI findings in this vault cover (they focus on the E-step). VDAM instead calls:
```cpp
// src/ml_optimiser.cpp:5029
gradient_refine ? 0 : gridding_nr_iter,   // VDAM: skip gridding correction entirely
```
and separately, for `do_grad` classes, `BackProjector::reconstructGrad()` (`src/backprojector.cpp:1998`) does one closed-form Wiener-style update per Fourier voxel:
```cpp
// src/backprojector.cpp — the entire "reconstruction" in gradient mode:
Complex Fgrad = fsc * A3D_ELEM(data, k, i, j) - (1. - fsc) / tau2_fudge * A3D_ELEM(PPref.data, k, i, j);
A3D_ELEM(PPref.data, k, i, j) += grad_stepsize * Fgrad;
```
with `fsc` either the real per-halfset FSC (`use_fsc=true`, when genuine gold-standard halves exist) or a pseudo-estimate (see Gold-Standard section below). Before this, `MlOptimiser::maximization()` applies genuine Adam-style adaptive moment estimation per Fourier voxel (`src/ml_optimiser.cpp:5403-5430`):
```cpp
wsum_model.BPref[iclass].reweightGrad();
wsum_model.BPref[iclass].getFristMoment(mymodel.Igrad1[iclass]);   // 1st moment (momentum)
wsum_model.BPref[iclass].getSecondMoment(mymodel.Igrad2[iclass], dummy); // 2nd moment (variance)
wsum_model.BPref[iclass].applyMomenta(mymodel.Igrad1[iclass], dummy, mymodel.Igrad2[iclass]);
```
`mymodel.Igrad1`/`Igrad2` (`src/ml_model.h:105-106`) persist across iterations — this is a genuine per-Fourier-voxel adaptive learning-rate scheme, directly analogous to Adam, applied to the reconstruction update rather than to any neural-network-style parameter.

## Confirmed: VDAM already has code-level plumbing to combine with real gold-standard auto-refine — but this is NOT the documented/recommended workflow

Two separate findings, both verified directly:

**A. The combination is implemented.** `updateSubsetSize()`'s `if (do_grad) { if (do_auto_refine) {...} else {...} }` branch (`src/ml_optimiser.cpp:10017-10031`) exists specifically to run VDAM-style mini-batches *inside* an auto-refine job, with `auto_subset_size_order` incremented every time the healpix order advances (`src/ml_optimiser_mpi.cpp:3741-3743`, "Increase subset size with orientational sampling") — i.e. mini-batch size already grows in lockstep with the existing dataset-wide angular-sampling schedule audited in [[T3-FSC-Driven-Angular-Schedule]].

**B. Genuine gold-standard independence is preserved when combined with real half-splitting.** `grad_pseudo_halfsets = gradient_refine && !do_split_random_halves` (`src/ml_optimiser.cpp:1786`) — the "pseudo halfset" trick (used to manufacture an FSC-like signal for gradient-step weighting when no real gold-standard split exists, e.g. plain ab-initio/classification) is **explicitly disabled** the moment `do_split_random_halves` is true. In that case `reconstructGrad()`'s `use_fsc=true` branch consumes the real per-halfset `fsc_spectrum` instead of a pseudo-estimate — so a genuine `--grad --auto_refine --split_random_halves` run uses real, independently-estimated half-set FSCs to weight its gradient steps, not a shortcut that could leak cross-halfset information.

**But official RELION 5.0 documentation scopes VDAM explicitly to initial-model generation and 2D/3D classification, not auto-refine**: "The VDAM algorithm replaces the previously implemented SAGD algorithm for initial model generation, and makes 2D and 3D classification faster, especially for large data sets" (relion.readthedocs.io/Whats-new.html). The GUI's own tooltip states: "It is however slower for data sets with only a few thousand particles... It runs much faster than the standard EM-algorithm for large data sets" — framed entirely around classification/ab-initio use cases. Critically, the documentation also warns: **"Remember that the gradient-driven algorithm does not scale well with MPI"** (tutorial recommends `--j 8` threads, 1 MPI process).

**Root cause of the MPI-scaling caveat, verified in code — not a hard algorithmic wall.** `my_nr_particles = (subset_size > 0) ? subset_size : mydata.numberOfParticles()` (`src/ml_optimiser_mpi.cpp:1348`) is the quantity distributed across MPI followers. VDAM's mini-batches are deliberately small (hundreds to low thousands, per the GUI tooltip), so spreading a 1,000-particle mini-batch across, say, 32 MPI ranks leaves ~30 particles/rank while fixed per-iteration overhead (`MPI_Barrier`, `combineAllWeightedSums`'s `MPI_Allreduce`, per-iteration model-write I/O — all audited in [[01-Architecture-and-Call-Graph]] and [[T2-Async-MPI-Allreduce-Overlap]]) does not shrink with batch size. **This is a batch-size-to-rank-count ratio problem, not a fundamental limitation of the algorithm itself.** For a large-scale, GPU/MPI-cluster auto-refine job where `grad_fin_subset_size` could legitimately grow into the tens-to-hundreds-of-thousands (matching the existing `--fast_subsets` EM-mode precedent's `0.3 * mydata.numberOfParticles()` ceiling, `src/ml_optimiser.cpp:9995`), the ratio may be far more favorable — but this needs empirical validation at the scale this audit's Tier 1/2 CUDA/MPI work targets, not an assumption either way.

## A directly relevant, independently-blocked precedent: `--fast_subsets`

`do_fast_subsets` (`src/ml_optimiser.cpp:918`) is a **separate, classic-EM** (not gradient-descent) feature: "Use faster optimisation by using subsets of the data in the first 15 iterations" — i.e. exactly the growing-subset idea, applied to standard maximum-likelihood EM rather than VDAM. Its subset-size schedule (`src/ml_optimiser.cpp:9990-10000`) grows from `min_parts_per_class * nr_classes` to `0.3 * mydata.numberOfParticles()` over the first 15 iterations, then reverts to the full dataset. Critically:
```cpp
// src/ml_optimiser.cpp:2505-2512
if (do_fast_subsets)
{
    if (nr_iter < 20)
        REPORT_ERROR("ERROR: when using --fast_subsets you have to perform at least 20 iterations!");
    if (do_auto_refine)
        REPORT_ERROR("ERROR: you cannot use --fast_subsets together with --auto_refine.");
    if (gradient_refine)
        REPORT_ERROR("ERROR: you cannot use --fast_subsets together with --grad.");
}
```
RELION's own developers built growing-subset classic EM and then **explicitly forbade it for auto-refine**. No comment in the source explains why, but the mechanism strongly suggests the reason: auto-refine's own convergence detection (`updateOverallChangesInHiddenVariables()`, `current_changes_optimal_orientations`, audited in [[T3-Per-Particle-Adaptive-Budget-and-Convergence]]) and its angular-sampling step-down schedule (`nr_iter_wo_resol_gain`, [[T3-FSC-Driven-Angular-Schedule]]) both assume the per-iteration likelihood/weight signal comes from a **stable, full (or at least consistently-sized) population** — introducing subset-to-subset particle-count variance into those statistics would make the "has this plateaued" decision noisier, right when auto-refine's gold-standard resolution claim depends on that decision being reliable.

## Proposed exploration, scoped by risk

**(a) Low-risk, high-value, Tier-2, additive — borrow the single-pass reconstruction idea, not the whole algorithm.**
Classic EM's `gridding_nr_iter = 10` full gridding-correction passes per class per iteration is expensive and, in VDAM, is already proven replaceable by a single O(1) closed-form update for every iteration of the run. For **standard EM auto-refine**, once a particle/class population has stabilized (exactly the signal already tracked in [[T3-Per-Particle-Adaptive-Budget-and-Convergence]]'s `current_changes_optimal_orientations`/`nr_iter_wo_large_hidden_variable_changes`), the per-iteration model update from `wsum_model.BPref[iclass]` is small — re-deriving the gridding correction from scratch with 10 full FFT passes is likely substantial overkill for an incremental refinement of an already-good map. Concretely: once `nr_iter_wo_large_hidden_variable_changes >= 1` (i.e. the dataset-wide schedule's own stability signal first fires), reduce `gridding_nr_iter` for that class from 10 toward a small number (e.g. 2-3) rather than 0 — a middle ground between full EM gridding correction and VDAM's complete replacement, preserving the unbiased-MAP-estimator property EM needs for the final gold-standard FSC while cutting the most expensive, least-necessary-at-convergence part of the M-step. This requires no change to the E-step, no change to how particles are weighted or searched, and no change to gold-standard independence — it only changes how many FFT round-trips re-derive the same (small) update.

**(b) Medium-risk, needs at-scale MPI/GPU validation — use VDAM's growing-subset+growing-resolution warm-start genuinely inside a single gold-standard auto-refine job.**
The code already supports `--grad --auto_refine --split_random_halves` with correct half-set independence (verified above). Rather than today's typical two-job workflow (separate ab-initio job, then a separate full auto-refine job), explore running the **early, far-from-convergence** auto-refine iterations in VDAM mode (growing mini-batch + growing resolution + cheap single-pass reconstruction) under the existing audited GPU/MPI path, then transitioning to classic EM for the final iterations exactly as `grad_em_iters` already does for ab-initio. **This must first be benchmarked at the multi-node, large-`grad_fin_subset_size` regime this audit otherwise targets** — the official "does not scale well with MPI" caveat is grounded in a real, verified ratio problem (small batch / many ranks), not confirmed to be a hard wall at the batch sizes and rank counts relevant here. Treat this as a benchmarking spike, not a committed design, until that's measured.

**(c) Synergy with the per-particle tiering work already in this vault — make subset composition smart, not random.**
If (b) is pursued (or if `--fast_subsets`-style EM subsetting is ever reconsidered for auto-refine), today's `mydata.randomiseParticlesOrder(...)` picks mini-batch membership uniformly at random every iteration, with zero awareness of which particles are already confidently converged vs. still unstable. The per-particle confidence/PMAX/drift tracking designed in [[T3-Per-Particle-Adaptive-Budget-and-Convergence]] and [[T3-Per-Particle-Adaptive-Budget-and-Convergence]] is a natural importance-sampling signal for subset composition: oversample still-unstable or not-recently-seen particles (they need more mini-batch exposure to converge), undersample particles that have been stably confident for many iterations (they contribute little new information to a fresh mini-batch's gradient estimate). This directly reuses the `ParticleConvergenceState`/`ParticleQualityState` machinery proposed in those notes — no new per-particle tracking infrastructure needed, only a different (ranked rather than uniform) sampling rule inside the existing `randomiseParticlesOrder`-equivalent subset-selection call.

## Gold-Standard Guardrail

1. **(a) has no gold-standard exposure at all** — it only changes the number of FFT passes used to derive the same deterministic gridding-corrected reconstruction from the same (unchanged) `wsum_model.BPref[iclass].data/weight`; it does not touch which particles contribute, how they are weighted, or the per-halfset split. Reducing (never eliminating) `gridding_nr_iter` for already-stable classes carries only a numerical-precision risk (smaller correction, not a different estimator), not a half-set-independence risk.
2. **(b) must verify `grad_pseudo_halfsets` evaluates false** whenever `do_split_random_halves` is true for the combined run (already guaranteed by the existing `src/ml_optimiser.cpp:1786` logic) — this is the single load-bearing condition that keeps VDAM's gradient-step weighting honest about using real, independently-estimated per-halfset FSCs rather than a pseudo-estimate that could blend information across halves.
3. **(b) must retain a genuine, sufficiently long classic-EM tail** (the existing `grad_em_iters` mechanism) before any resolution is reported — VDAM's `reconstructGrad` is an approximate, momentum-regularized estimator, appropriate for fast exploration but not validated as a substitute for the unbiased MAP estimate classic EM's full gridding-corrected `reconstruct()` provides for a final, publishable gold-standard FSC. This mirrors the existing, already-battle-tested design pattern RELION uses for ab-initio (`do_grad = !(has_converged || iter > nr_iter - grad_em_iters) && ...`, `src/ml_optimiser.cpp:3339-3341`) — reuse it unchanged rather than inventing a new transition rule.
4. **(c)'s importance-sampling rule must be symmetric across halfsets** (apply the same confidence-based sampling probability formula regardless of which halfset a particle belongs to), identical in spirit to Guardrail #4 in [[T3-Per-Particle-Adaptive-Budget-and-Convergence]].

## Validation & Numerical Stability Risks

| Risk | Severity | Mitigation |
|---|---|---|
| (a) Reduced `gridding_nr_iter` for "stable" classes under-corrects gridding artifacts at high resolution | Medium | Only reduce (e.g. 10->3), never fully eliminate, for classic EM; gate on the existing dataset-wide stability signal, not a per-class heuristic; validate against full-`gridding_nr_iter` baseline FSC |
| (b) MPI scaling at small subset/rank ratios regresses wall-clock despite lower FLOP count | High | Mandatory benchmarking spike before any implementation commitment; measure at the rank counts and `grad_fin_subset_size` values relevant to this audit's target clusters |
| (b) VDAM's implicit regularization (tau2_fudge interplay in `reconstructGrad`) changes convergence trajectory vs. pure classic EM in ways that interact unexpectedly with the existing FSC-plateau detector ([[T3-FSC-Driven-Angular-Schedule]]) | Medium | Validate `current_changes_optimal_orientations`/plateau-detector behavior specifically during the VDAM-warm-start phase, not just at the final EM tail |
| (c) Importance-sampled mini-batches reduce gradient-estimate diversity if confidence scores are stale or miscalibrated | Low | Reuse the same hysteresis/recheck-period safeguards already specified in [[T3-Per-Particle-Adaptive-Budget-and-Convergence]] |
| Validation protocol | — | (a): bit-closer-than-exact FSC match on a standard test dataset, varying only `gridding_nr_iter` schedule. (b)/(c): full before/after FSC (0.143) and wall-clock comparison on 2+ MPI/GPU node counts, explicitly reporting the subset-size-to-rank-count ratio tested, given the documented MPI caveat |

## Related Notes

- [[00-MOC-RELION-CUDA-Optimization]]
- [[01-Architecture-and-Call-Graph]]
- [[T2-Async-MPI-Allreduce-Overlap]]
- [[T3-FSC-Driven-Angular-Schedule]]
- [[T3-Per-Particle-Adaptive-Budget-and-Convergence]]
- [[T1-Multi-Resolution-Particle-Stack-IO]]
