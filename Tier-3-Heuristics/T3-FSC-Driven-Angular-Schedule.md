---
tags: [relion, cuda, optimization, tier-3]
status: proposed
impact: high
risk: medium
files: [src/ml_optimiser.cpp, src/ml_optimiser.h]
---

# T3: FSC/SNR Plateau-Driven Angular Step-Down Schedule

> [!warning] Revision round 6 (2026-11-21)
> **Revise and merge into WP-SCHED (D2), gated on M3.** The double-step never fires under defaults, and the root-cause statement contradicts the fix. Details: `_review/T3-review.md`.


## Bottleneck & Root Cause (with exact file:line references)

RELION's auto-refinement advances the healpix grid based on static compile-time counters: `MAX_NR_ITER_WO_RESOL_GAIN = 1` (`src/ml_optimiser.h:92`) and `MAX_NR_ITER_WO_LARGE_HIDDEN_VARIABLE_CHANGES = 1` (`src/ml_optimiser.h:93`). Reaching either triggers `updateAngularSampling()` (`src/ml_optimiser.cpp:3579`). The resolution-gain check (`src/ml_optimiser.cpp:5678-5695`) increments `nr_iter_wo_resol_gain` on a bare comparison `newres <= mymodel.current_resolution + 0.0001` — no smoothing, no slope analysis, no FSC-shape awareness.

Angular step-down condition (`src/ml_optimiser.cpp:9792-9810`):
```cpp
bool do_proceed_resolution =
    (auto_resolution_based_angles && myresol_angstep < old_rottilt_step &&
     sampling.healpix_order + 1 != autosampling_hporder_local_searches);
do_proceed_resolution = (do_proceed_resolution ||
    nr_iter_wo_resol_gain >= MAX_NR_ITER_WO_RESOL_GAIN);
const bool do_proceed_hidden_variables =
    (auto_ignore_angle_changes ||
     nr_iter_wo_large_hidden_variable_changes >= MAX_NR_ITER_WO_LARGE_HIDDEN_VARIABLE_CHANGES);
if (do_proceed_resolution && do_proceed_hidden_variables ...)
{
    new_hp_order = sampling.healpix_order + 1;  // line 9893
    sampling.setOrientations(new_hp_order, ...); // line 9900
    nr_iter_wo_resol_gain = 0;                   // line 9937
```
**Root cause**: `MAX_NR_ITER_WO_RESOL_GAIN = 1` cannot distinguish a genuine SNR plateau from a noisy one-iteration stall caused by model bias.

## Current Code Pattern

```cpp
// src/ml_optimiser.h:92-94
#define MAX_NR_ITER_WO_RESOL_GAIN                  1
#define MAX_NR_ITER_WO_LARGE_HIDDEN_VARIABLE_CHANGES 1
#define MAX_NR_ITER_WO_RESOL_GAIN_GRAD             4
```
```cpp
// src/ml_optimiser.cpp:5678-5695 — raw comparison in updateCurrentResolution
if (newres <= mymodel.current_resolution + 0.0001)
    nr_iter_wo_resol_gain_sum_bodies++;
else
    nr_iter_wo_resol_gain = 0;
if (nr_iter_wo_resol_gain_sum_bodies == mymodel.nr_bodies)
    nr_iter_wo_resol_gain++;
```
```cpp
// src/ml_optimiser.cpp:10155-10160 — checkConvergence (called at line 3333 per iter)
bool em_converged =
    nr_iter_wo_resol_gain >= MAX_NR_ITER_WO_RESOL_GAIN &&
    (auto_ignore_angle_changes || nr_iter_wo_large_hidden_variable_changes >=
     MAX_NR_ITER_WO_LARGE_HIDDEN_VARIABLE_CHANGES);
```

## Proposed Optimization Strategy (with concrete C++/CUDA pseudocode or patch diff)

Replace the binary 1-iteration stall gate with an FSC-slope plateau detector using a rolling window over `mymodel.current_resolution`.

New members (`src/ml_optimiser.h`):
```cpp
std::vector<RFLOAT> resol_history;
int   resol_history_window   = 3;      // --fsc_plateau_window N
RFLOAT fsc_plateau_slope_thr = 0.0005; // d(1/A)/iter; --fsc_plateau_slope
bool   fsc_plateau_detected  = false;
```
Append to `updateCurrentResolution` after line 5695:
```cpp
resol_history.push_back(mymodel.current_resolution);
if ((int)resol_history.size() > resol_history_window)
    resol_history.erase(resol_history.begin());
fsc_plateau_detected = false;
if ((int)resol_history.size() == resol_history_window)
{
    RFLOAT mx = 0., my = 0.;
    for (int i = 0; i < resol_history_window; i++) { mx += i; my += resol_history[i]; }
    mx /= resol_history_window; my /= resol_history_window;
    RFLOAT num = 0., den = 0.;
    for (int i = 0; i < resol_history_window; i++) {
        num += (i - mx) * (resol_history[i] - my);
        den += (i - mx) * (i - mx);
    }
    RFLOAT slope = (den > 1e-12) ? num / den : 0.;
    fsc_plateau_detected = (slope < fsc_plateau_slope_thr);
}
```
Patch at `src/ml_optimiser.cpp:9804`:
```diff
-do_proceed_resolution = (do_proceed_resolution ||
-    nr_iter_wo_resol_gain >= MAX_NR_ITER_WO_RESOL_GAIN);
+do_proceed_resolution = (do_proceed_resolution ||
+    nr_iter_wo_resol_gain >= MAX_NR_ITER_WO_RESOL_GAIN ||
+    fsc_plateau_detected);
```
Optional double-step when plateau is genuine and far from local-search threshold:
```cpp
int hp_increment = 1;
if (fsc_plateau_detected && nr_iter_wo_resol_gain == 0 &&
    sampling.healpix_order + 2 < autosampling_hporder_local_searches - 1)
    hp_increment = 2;
new_hp_order = sampling.healpix_order + hp_increment;
```

**Shared-interface note (added after a second, higher-rigor review pass):** this note's `fsc_plateau_detected` flag is now exposed as a single owned predicate, `MlOptimiser::isReferencePlateau()`, consumed by [[T3-Per-Particle-Adaptive-Budget-and-Convergence]]'s Part B (per-particle pose-freeze gate). `isReferencePlateau()` returns `fsc_plateau_detected` when this schedule is enabled, and falls back to the existing `nr_iter_wo_resol_gain >= min_resol_plateau_iters` (`src/ml_optimiser.cpp:5678-5695`) when it is not — so there is exactly one plateau definition in the codebase, not two that can silently disagree. The rolling-window least-squares slope computation here and the per-particle trajectory-slope test in the Adaptive-Budget note also share one stateless `leastSquaresSlope()` helper rather than duplicating the regression math at two different window sizes (3 here, 5 per particle there).

## Gold-Standard Guardrail

**EM/MAP framework audit (opus-5.5 deep-reasoning pass, explicitly asked to check whether this proposal invalidates RELION's Bayesian ML framework): CONFIRMED SOUND, no revision needed.** This proposal changes only the schedule for WHEN the hidden-variable quadrature grid (healpix order) is refined — it never changes HOW any posterior is computed or used. Every iteration still runs a full, fresh E-step under the current model on the current grid, and `storeWeightedSums` only ever sees that iteration's freshly-computed weights; a step-down only takes effect starting the NEXT iteration's E-step. The slope-detector itself is a heuristic (as is RELION's own existing `MAX_NR_ITER_WO_RESOL_GAIN=1` static counter it replaces) — but it decides an ANNEALING SCHEDULE, not which posterior mass gets discarded; the coarse grid's full support is still evaluated every iteration, and `adaptive_fraction` still provides its own separate, unchanged bound on the fine-pass truncation. A too-early plateau detection costs extra compute (finer grid sooner than strictly needed), never correctness. `isReferencePlateau()` (the shared predicate this note exports to [[T3-Per-Particle-Adaptive-Budget-and-Convergence]]) may only be used as an ATTEMPT heuristic there (deciding which particles try a cheaper path), never as the actual correctness guarantee for skipping E-step work — see that note's revised design.

**Correction flagged by the same audit (documentation fix, not a framework issue — UNVERIFIED, re-check against the repo before relying on this wording):** point 1 below previously claimed `mymodel.current_resolution` is computed "exclusively from one halfset's `wsum_model`." In gold-standard auto-refine, the resolution used for scheduling is more likely derived from the HALF-MAP FSC — an explicit comparison BETWEEN the two independently-reconstructed halfmaps, which is the entire point of gold-standard refinement — and the resulting `current_resolution` scalar is shared by both halves by design, not computed from only one half's weighted sums in isolation. This does not weaken the guardrail (the shared scalar is still symmetric — both halves read the identical, consensus value, so no cross-half LEAKAGE occurs), but the WORDING of point 1 should be corrected and the claim re-verified directly against `src/ml_optimiser.cpp:5633-5660`'s phase-randomised-correlation path before being relied on elsewhere in this vault.

1. `mymodel.current_resolution` fed into `resol_history` is computed from `mymodel.data_vs_prior_class[]`, populated exclusively from one halfset's `wsum_model`. In `do_split_random_halves` mode each MPI rank covers only `my_halfset`; the two halfsets' `wsum_model` are MPI-reduced AFTER the E-step, so `resol_history` accumulates the consensus average — never a cross-halfset correlation.
2. The halfset guard at `src/ml_optimiser.cpp:5885-5892` fires before any E-step computation; the plateau detector reads only post-reduce values and introduces no new cross-halfset pathway.
3. `fsc_plateau_slope_thr` is a fixed CLI scalar — it cannot encode cross-halfset signal.
4. When `do_split_random_halves && do_auto_refine`, the existing FSC curve uses phase-randomised correlation (`src/ml_optimiser.cpp:5633-5660`); the plateau detector runs on the same resolution series and inherits the same gold-standard guarantees.
5. Blush (`do_blush`, `src/ml_optimiser.cpp:596`) runs post-reconstruction and never calls `updateCurrentResolution`; the plateau detector is unaffected.

## Validation & Numerical Stability Risks

| Risk | Severity | Mitigation |
|---|---|---|
| Plateau false-positive if history buffer too short | Medium | Require `resol_history.size() == window` before activating |
| Double-step produces unstable orientation grid | Medium | Only when `hp_order + 2 < autosampling_hporder_local_searches - 1` |
| `fsc_plateau_slope_thr` too tight -> same as current | Low | Expose via `--fsc_plateau_slope`; default 0.0005 |
| Interacts with gradient `MAX_NR_ITER_WO_RESOL_GAIN_GRAD = 4` | Low | Gate plateau detector on `!do_grad` |
| `resol_history` not persisted in continuation jobs | Low | Serialize alongside `nr_iter_wo_resol_gain` in OPTIMISER STAR |

## Follow-up (added after a dedicated per-particle convergence review pass)
See [[T3-Contribution-Weighted-Convergence]], whose S2 (exact per-shell FSC-change bound) is a more rigorous alternative to this note's least-squares slope heuristic; this note's `isReferencePlateau()` interface remains valid and untouched.

## Related Notes
- [[00-MOC-RELION-CUDA-Optimization]]
- [[T2-VDAM-Gradient-Descent-Ideas-for-Auto-Refine]]
- [[T3-Per-Particle-Adaptive-Budget-and-Convergence]] — consumes `isReferencePlateau()` and `leastSquaresSlope()` defined here (shared interface, not a note merge: this note governs dataset-wide schedule timing, the other governs per-particle search)
