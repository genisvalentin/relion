---
tags: [relion, optimization, tier-2, subsets, auto-refine, branch-and-bound, warm-start]
status: proposed
impact: high
risk: medium
files: [src/ml_optimiser.cpp, src/ml_optimiser_mpi.cpp, src/healpix_sampling.cpp, src/exp_model.cpp]
---
# T2: Subset Warm-Start — Refine on a Particle Subset First, Then Bring In the Rest

> [!warning] Revision round 6 (2026-11-21)
> - The newcomer catch-up (descent across HEALPix orders) is **not certified**: it is not #20's shell-block branch-and-bound, and G2 shows per-cell holds cannot be certified. Treat it as a coarse-to-fine heuristic, like RELION's own adaptive oversampling. It is protected by retaining the union of high-mass cells, the local-search window, and ≥2 full-data iterations.
> - **#28 does not depend on #20.** It can be built on today's kernels (work package D1).
> - Where §3a says newcomers join "at order 4", read: "all particles join before local searches start".
> - Validation spec: [[06-Revised-Roadmap-and-Work-Packages]] D1.


> User strategy: *"use particle subsets in the first iterations, let the reference improve, then bring in more particles. This could greatly benefit branch-and-bound, but could penalise us if we are forced to use bigger boxes and higher precision for the global searches."*
> Static analysis plus a cost model (`_subset_model.py`, vault root). Nothing built or measured.

## 1. What already exists (verified)

- **`--fast_subsets`** (`ml_optimiser.cpp:918`) is classic-EM subsetting (cisTEM-style). `updateSubsetSize()` (`ml_optimiser.cpp:9987-10013`) uses 1500 particles/class for iterations ≤5, 3× that for ≤10, max(3×, 30%) for ≤15, then all particles. **It is explicitly forbidden with `--auto_refine`** (`ml_optimiser.cpp:2509-2510`), and its schedule is keyed on the iteration *number*, not on the state of the refinement.
- **VDAM (`--grad`) subsets** grow `subset_size = grad_ini_subset_size·2^auto_subset_size_order` inside auto-refine (`ml_optimiser.cpp:10014-10017`). This is already analysed in [[T2-VDAM-Gradient-Descent-Ideas-for-Auto-Refine]] (#13b). The proposal here is the **classic-EM** version, which avoids VDAM's approximate gradient reconstruction.
- **Subset draw.** `mydata.randomiseParticlesOrder(random_seed+iter, do_split_random_halves, subset_size)` (`ml_optimiser.cpp:3386`) already respects half-sets, so gold-standard independence is preserved.
- **Why auto-refine forbids it (inferred, not documented in source):** auto-refine's machinery assumes every particle was aligned in the previous iteration.
  - Local searches centre a per-particle prior on last iteration's pose (`selectOrientationsWithNonZeroPriorProbability`, `ml_optimiser.cpp:6000-6036`).
  - Convergence uses the *change* in hidden variables between iterations.
  
  A particle that was not in last iteration's subset has neither a prior centre nor a meaningful "change". That is the real engineering obstacle, and it is solvable (see §4).

## 2. Why the idea is sound: the global phase only needs low-resolution information

- The global phase (HEALPix orders 2–3) works at a coarse box of 24–48 px and a current box of 70–114 px. In the cost model (360 px, 1.05 Å, 300 Å particle) that is ~13–33 Å coarse resolution and ~8–15 Å current resolution (`ml_optimiser.cpp:5775-5797`).
- **Reconstruction resolution grows only logarithmically with particle count** (Rosenthal–Henderson: `1/d² = (2/B)·ln N + c`). From the model, for a dataset that reaches 3.0 Å with 1M particles:
  - 50k-particle subset (5%) → ~4.4 Å (B=100) or ~3.8 Å (B=150);
  - 10k-particle subset (1%) → ~7.3 Å (B=100) or ~4.5 Å (B=150).
- Either way, the subset reference is **far better than the ~8–15 Å the global phase can even use**. Running the global iterations on all particles mostly re-aligns many particles against a reference those extra particles cannot improve within the information band in use.
- **Gain (cost model, auto-refine schedule 4×order-2 global, 4×order-3 global, 3×order-4 local, 4×order-5 local, 1 final):** the global phase is ~58% of E-step work on today's kernels.

| scenario | subset 5% | subset 10% | subset 20% |
|---|---|---|---|
| today's kernels: E-step gain | ×2.2 | ×2.0 | ×1.8 |
| after the tensor-core GEMM (A) and polar ψ-FFT (C3) speedups: E-step gain | ×1.6 | ×1.55 | ×1.5 |

  The gains **overlap** with A and C3: those speedups already shrink the global phase, to ~40% of the remaining E-step. Subsets are therefore a ~1.5× algorithmic factor on top of the compute work, not a multiplicative 2×. For **3D classification** (global search every iteration) the existing `--fast_subsets` already captures most of this. The value of this note is extending it correctly to auto-refine.

## 3. The user's two concerns, examined

### 3a. "Forced to use bigger boxes for the global searches" — mostly no
- RELION's **coarse box is set by the angular step, not by the reference resolution**: `coarse_res = (ang/360)·π·D/1.2` (`ml_optimiser.cpp:5782-5787`). A late-joining particle's global search at order 2 runs on a 24 px coarse box even if the reference is at 3.5 Å. The high-resolution content of the reference is simply not used at that level.
- **What *does* get bigger:** to exploit the good reference, newcomers must descend through orders 2→3→4→5. Each level's box grows (24→48→94→186 px), but **only the cells that survived the previous level** are evaluated. This is a hierarchical search, which RELION lacks: its adaptive oversampling is a single coarse→fine step (`adaptive_oversampling=1`). The descent is exactly the multi-level certified branch-and-bound of [[T3-Need-Based-Sampling-Gate-Branch-and-Bound]] (#20).
- **Fine pass:** `current_size` is global per iteration, so a newcomer joining at order 4 has its fine pass at that iteration's current box (e.g. 172 px). With a sharp posterior, though, it has few significant samples. The model assumes 100 vs 300–1000 for an early-iteration particle.
- **Net catch-up cost per newcomer (model):**
  - order-2 full coarse: 0.08 GMAC
  - order-3 coarse on the surviving 5% of orientations: 0.135 GMAC
  - one sharp fine/wavg pass at 114 px: ~0.1 GMAC
  - **total ≈ 0.3 GMAC once**, versus **~11 GMAC** spent per particle across 8 full-data global iterations today.
  
  The penalty is real but ~30–40× smaller than the saving. The 5% survival rate is an assumption; it is the most sensitive parameter.

### 3b. "Forced to use higher precision" — no; a better reference makes low precision *safer*
- From [[T1-TensorCore-GEMM-Diff2-Batched-Particles]], the FP16 cross-term error is ≈ `u·√2·√E_s`, where `E_s` is the particle's whitened signal energy against the reference. The log-likelihood gap that separates the true pose from wrong ones grows ∝ `E_s`. So **the relative error falls as `1/√E_s`** as the reference improves. A better reference both widens the certified-pruning margin and makes FP16 ranking more robust.
- The catch-up global levels run on small boxes (24–48 px, small `E_s`), well inside the FP16-safe region. Only the late fine pass needs split precision or FP32, the same as for every other particle.

### 3c. Where branch-and-bound gains
- Certified pruning (#4/18, #20) discards a hidden value only when a lower bound on its diff2 exceeds the current best by a margin. With a reference that is good out to more shells, partial-shell lower bounds grow faster, so **more cells are eliminated at shallower levels**.
- Newcomers have no history, so certified support reuse (R1, [[T3-Per-Particle-Adaptive-Budget-and-Convergence]]) cannot help them in their first iteration. #20 is the mechanism that pays off. From their second iteration they behave like everyone else.
- Cohort seeding (#22A, [[T3-Defocus-Cohort-Seeding-and-Prior]]) can propose initial cells for a newcomer's descent from already-aligned particles with similar defocus. This only orders the search, so no certificate changes.

## 4. Framework compliance and the required changes

**Framework (vault rules from round 3/5):**
- Each subset iteration is a fresh EM step on the subset.
- No hidden value is scored differently from any other.
- The M-step change is **metadata/random, not behaviour-dependent**: who is in the subset is decided before the E-step.
- The reported result is the fixed point of **full-data** EM, guaranteed by requiring ≥2 full-data iterations, with convergence judged only on full data, before `has_converged`. Subsets therefore only change the *path* to the fixed point, like an initialization. This matches the "freezing is E-step only" correction: excluded particles are not frozen; they simply have not been introduced yet.

**Required code changes:**
1. **Schedule by state, not iteration count.** Allow subsetting under `--auto_refine` in `updateSubsetSize()` (remove the `ml_optimiser.cpp:2509` guard for a new mode). Grow the subset (e.g. 5%→20%→100%) when the FSC-plateau detector ([[T3-FSC-Driven-Angular-Schedule]], #5) reports that the reference is no longer improving at the current size. Always reach 100% **before** the first local-search order (`autosampling_hporder_local_searches`, default 4, `ml_optimiser.cpp:738`), so the expensive local phase never repeats.
2. **Per-particle "has pose" flag.** Particles without a current-iteration-1 pose get the **catch-up descent**: an E-step-only pre-pass under the current reference, orders 2→3 via #20 certified B&B. It keeps *all* cells with non-negligible mass (union of caps), not just the best one, which avoids locking into a wrong minimum. Its only output is the prior centre(s) for the regular local search; its posteriors never reach the M-step.
3. **Convergence statistics** (`updateOverallChangesInHiddenVariables`): average pose/offset changes only over particles aligned in both iterations, or switch to the κ-weighted / FSC-certificate statistics of [[T3-Contribution-Weighted-Convergence]] (#21), which do not need per-particle history.
4. **Stratify the subset** by optics group and micrograph group, so `sigma2_noise`, scale correction and per-group statistics are not estimated from a handful of particles.
5. **MPI:** a 50k-particle subset over many followers is still ~thousands of particles per rank, so load balance is fine. Very small subsets hit the issue noted in #13b, so keep subsets ≥ ~2k particles per follower.

**Optional "smart" subsets.** Choose the first subset by CTF figure of merit (`rlnCtfMaxResolution`), lower defocus, or thinner ice, to get the best reference per particle aligned. This is legitimate because the end state is full-data EM. Caveat: if selection correlates with view (e.g. ice thickness with preferred orientation), the early reference becomes anisotropic. Check the subset's angular distribution before growing it.

## 5. Risks

| risk | severity | mitigation |
|---|---|---|
| Rare conformations/views under-represented in the subset reference → newcomers of that state misaligned at catch-up | Medium (heterogeneous data) | Catch-up keeps all cells with significant mass; ≥2 full-data global-capable iterations available as fallback; don't shrink below ~1–2k particles/class (same floor as `--fast_subsets`) |
| Catch-up survival fraction worse than assumed (diffuse posteriors at low SNR) | Medium | #20's safe failure mode: diffuse particles get a full search; the gain degrades gracefully toward today's cost, never below it |
| Fixed per-iteration costs (M-step, MPI allreduce, setup) not reduced by subsets | Medium | GPU M-step (#27), fewer gridding iterations early (#13a); subset iterations are E-step-light, so these dominate them |
| Convergence/sampling logic confused by newcomers | High if not addressed | Change #3 above; never declare convergence during a subset phase |

## 6. Verdict
**Feasible and worthwhile:** ~2× E-step on today's kernels, ~1.5× on top of the tensor-core/polar work. That supplies most of the "algorithmic ×1.5" in [[03-Speedup-Synthesis-10x]]. The feared penalties are small:
- Boxes grow only along a pruned hierarchical descent, not for the whole global search.
- Precision requirements *relax* as the reference improves.

The main cost is engineering in the auto-refine control logic (per-particle pose flag, catch-up pre-pass, convergence statistics), and the main dependency is the multi-level certified B&B (#20). Without #20, the catch-up must fall back to a full order-3 global search per newcomer (~2.7 GMAC), which still beats today's ~11 GMAC but halves the benefit.

## Related
[[T2-VDAM-Gradient-Descent-Ideas-for-Auto-Refine]] · [[T3-Need-Based-Sampling-Gate-Branch-and-Bound]] · [[T3-FSC-Driven-Angular-Schedule]] · [[T3-Contribution-Weighted-Convergence]] · [[T1-TensorCore-GEMM-Diff2-Batched-Particles]] · [[03-Speedup-Synthesis-10x]] · [[00-MOC-RELION-CUDA-Optimization]]
