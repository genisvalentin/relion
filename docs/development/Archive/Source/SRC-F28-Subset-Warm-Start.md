---
tags: [relion, finding]
code: F28
status: PARKED
wp: [D1]
---
# F28 — Subset warm-start for auto-refine

## Summary
Run the global (order 2–3) phase of auto-refine on a particle subset, because the low-resolution information it uses saturates long before all particles are aligned, and bring in all particles before local searches start. Implemented as D1 and measured on the 4501-particle benchmark: without a full-data catch-up pass quality collapses (masked FSC 0.143 3.17 Å vs 3.01 Å); with a catch-up at the last exhaustive order it passes but is slower (455 s vs 376 s). RELION's hidden-variable convergence statistic breaks with random subsets. Parked; re-test only on datasets of ≥50k particles.

## Evidence
Code at afdd816:
- `--fast_subsets` (`ml_optimiser.cpp:918`) is iteration-number-based classic-EM subsetting (`updateSubsetSize()`, `9989-10006`: 1500 particles/class up to iteration 5, 3× up to 10, max(3×, 30 %) up to 15); it is forbidden with `--auto_refine` (`2509-2510`).
- Subset draw `randomiseParticlesOrder(random_seed+iter, do_split_random_halves, subset_size)` respects half-sets (`ml_optimiser.cpp:3386`; MPI `ml_optimiser_mpi.cpp:3921`).
- Local searches centre on the previous pose (`ml_optimiser.cpp:5983, 6000-6036`); the convergence statistic uses per-particle pose changes since the previous iteration. A particle absent from recent subsets has neither.
- The coarse box depends on the angular step, not the reference resolution (`5782-5787`), so late joiners' global search stays cheap.

Measured (L3, pad 1, D1 branch `--auto_subset_frac`; acceptance rule in [[SRC-03-Results|03-Results]]):

| run | variant | wall s | masked 0.143 / 0.5 (Å) | mean FSC | verdict |
|---|---|---|---|---|---|
| reference | 0.5° + `--auto_resol_angles` | 376 | 3.017 / 3.486 | 0.4998 | pass |
| D1c | + 30 % subsets | 481 | 3.034 / 3.490 | 0.5006 | slower: global phase stalls (31 iterations) |
| D1d | + 30 %, ignore hidden-variable criterion in subset phase | 436 | 3.020 / 3.544 | 0.4790 | fail |
| D1e | + 15 %, same | 387 | 3.169 / 3.740 | 0.4217 | fail |
| D1f | + 30 %, all particles at the last exhaustive order (catch-up) | 455 | 3.008 / 3.487 | 0.5010 | pass, slower |

- With random subsets the hidden-variable change statistic compares a particle with a pose from many iterations ago and never settles, so the global phase stalls for 12–20 iterations.
- Particles never or rarely posed under a good reference enter local searches with bad poses unless a full-data global pass is run first.
- With a 1000-particle-per-half-set floor, the subset is already 44 % of this dataset; subsets save only the order-2 iterations (≈30 s).

## Proposed change / implementation
D1 (implemented, off by default): state-based subset schedule reaching 100 % before local searches; mandatory full-data catch-up at the last exhaustive (global) order under the current reference, keeping the union of high-mass cells (an uncertified heuristic, like RELION's adaptive oversampling; it only sets prior centres); convergence statistics over particles aligned in both iterations, or the weighted statistic of [[SRC-F05-Schedule-and-Convergence|F05-Schedule-and-Convergence]]; subsets stratified by optics group and micrograph. Merged F13c: optionally choose the first subset by CTF figure of merit, defocus or ice thickness, after checking that its angular distribution is not biased.

## Expected impact
Model estimate for large datasets: global phase ≈58 % of E-step work on the original kernels → E-step ×1.3–2 at 5–20 % subsets; less after F24/F26-C3 shrink the global phase. Measured on 4501 particles: no gain (−17 % with the catch-up).

## Gate / tests
- L3 on a dataset of ≥50k particles: acceptance rule, iterations per stage, wall time vs the same flags without subsets.
- L2-style check: global phase on a 10–20 % subset, catch-up on the held-out particles; report catch-up time per newcomer, newcomer pose error vs reference poses, and the fraction of newcomers whose true pose lies in the retained cell union (≥99.5 %).

## Links
[[SRC-02-Roadmap|02-Roadmap]] · [[SRC-03-Results|03-Results]] · [[SRC-F05-Schedule-and-Convergence|F05-Schedule-and-Convergence]] · [[SRC-F13-VDAM-Ideas|F13-VDAM-Ideas]] · [[SRC-F20-Branch-and-Bound|F20-Branch-and-Bound]] · [[SRC-F24-TensorCore-GEMM-Batching|F24-TensorCore-GEMM-Batching]]
