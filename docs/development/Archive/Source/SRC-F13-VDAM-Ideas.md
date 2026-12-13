---
tags: [relion, finding]
code: F13
status: OPEN
wp: [X1, T3]
---
# F13 — Ideas borrowed from VDAM for auto-refine

## Summary
RELION's VDAM mode (`--grad`) replaces three expensive EM steps: mini-batches instead of the full dataset, a growing resolution limit, and a single-pass momentum update instead of iterative gridding. Three ideas were derived for gold-standard auto-refine. **F13a** (fewer gridding iterations in the classic M-step) is moot under defaults: RELION 5 skips the iterative gridding preweighting unless `--dont_skip_gridding` is given; T3 remains only a fallback for such runs. **F13b** (VDAM warm-start inside one auto-refine job) is an optional flags-only spike, X1. **F13c** (confidence-weighted subsets) is merged into [[SRC-F28-Subset-Warm-Start|F28-Subset-Warm-Start]].

## Evidence
Code at afdd816:
- `skip_gridding = !--dont_skip_gridding` (`ml_optimiser.cpp:591, 1086`). `BackProjector::reconstruct` takes the direct path when `skip_gridding || max_iter_preweight <= 0` (`backprojector.cpp:1510`); the preweighting loop (`1615`) runs only otherwise. `gridding_nr_iter` defaults to 10 (`ml_optimiser.cpp:574, 1070, 1306`) and is passed at `3142` and `5029`.
- VDAM iterations call `reconstructGrad` (`ml_optimiser.cpp:5017`; `backprojector.cpp:1998`), with Adam-style moments (`ml_optimiser.cpp:5403-5430`; `Igrad1/Igrad2` in `ml_model.h:105-106`).
- `grad_pseudo_halfsets = gradient_refine && !do_split_random_halves` (`ml_optimiser.cpp:1786`): with real half-sets, `reconstructGrad` uses the real half-set FSC (`use_fsc`, `5017-5027`).
- Auto-refine subset schedule: `subset_size = grad_ini_subset_size·2^auto_subset_size_order`, capped at `grad_fin_subset_size` (`10013-10017`); the order increments with each HEALPix step (`ml_optimiser_mpi.cpp:3743`). Defaults for 3D/auto-refine: max(min(0.1·N, 100000), 200) initial and max(min(0.1·N, 100000), 1000) final (`ml_optimiser.cpp:2557-2581`).
- `grad_ini_resol`/`grad_fin_resol` default to −1 (auto) (`866-867`).
- EM-tail transition for ab-initio: `grad_em_iters` (`3339-3341`). `--fast_subsets` is forbidden with `--auto_refine` and `--grad` (`2505-2512`).
- MPI: the distributed count is the subset size (`ml_optimiser_mpi.cpp:1348`), so small mini-batches over many ranks leave few particles per rank while barriers, combine and I/O stay fixed. RELION's documentation scopes VDAM to initial models and classification and warns that it does not scale well with MPI.

Measured: the classic M-step at pad 1, box 256 takes ≈0.77 s per iteration on the CPU with defaults (see [[SRC-F27-GPU-M-Step|F27-GPU-M-Step]]).

## Proposed change / implementation
- **F13a / T3 (fallback only):** for runs with `--dont_skip_gridding`, use 2–3 preweighting iterations once `nr_iter_wo_large_hidden_variable_changes ≥ 1` and not converged; never 0.
- **F13b / X1 (spike):** run the early, far-from-converged iterations as `--grad --auto_refine --split_random_halves`, then a classic-EM tail via the existing `grad_em_iters` mechanism before any resolution is reported. Guardrails: `grad_pseudo_halfsets` must evaluate false; the classic-EM tail must be long enough to reach the full-data fixed point.

## Expected impact
- F13a: ≈0 under defaults (no preweighting iterations run). Model estimate 3–5× on the M-step only for `--dont_skip_gridding` runs.
- F13b: unmeasured. Unlikely to help on small datasets: the VDAM documentation says it is slower for a few thousand particles, and the analogous subset experiment ([[SRC-F28-Subset-Warm-Start|F28-Subset-Warm-Start]]) lost on 4501 particles.

## Gate / tests
- X1: L3 variants under the acceptance rule in [[SRC-03-Results|03-Results]]; report subset-to-rank ratio, iterations and wall time. Meaningful only on a dataset of ≥50k particles.
- T3: L2 M-step timer and per-shell FSC difference vs 10 iterations; L3 within the acceptance rule.

## Links
[[SRC-02-Roadmap|02-Roadmap]] · [[SRC-03-Results|03-Results]] · [[SRC-F27-GPU-M-Step|F27-GPU-M-Step]] · [[SRC-F28-Subset-Warm-Start|F28-Subset-Warm-Start]] · [[SRC-F05-Schedule-and-Convergence|F05-Schedule-and-Convergence]] · [[SRC-F03-MPI-Combine|F03-MPI-Combine]]
