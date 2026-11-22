---
tags: [relion, optimization, tier-3, branch-and-bound, benchmark]
status: proposed
impact: potentially-high (data-dependent)
risk: medium
files: [src/acc/cuda/cuda_kernels/diff2.cuh, src/acc/acc_ml_optimiser_impl.h, src/ml_optimiser.cpp]
---
# T3: Branch-and-Bound — Deterministic vs High-Probability Bounds (benchmark design)

> Extends [[T3-Need-Based-Sampling-Gate-Branch-and-Bound]] (#20). The user decided (2026-11-21) to **benchmark both bound types** rather than pick one a priori. This note defines the two bounds, the shared pruning rule, and the L0 → L2 → L3 benchmark that decides between them. Nothing has been measured yet.

## 1. Why the bound type decides everything
With shells evaluated low-to-high frequency (radius-sorted pixels, shell blocks), the unevaluated shells R contribute to diff2 the term

`d_R(θ) − d_R(θ*) = ½(‖A_θR‖² − ‖A_θ*R‖²) − Re⟨Y_R, Δ_R⟩`, with `Δ_R = A_θR − A_θ*R` and `A_θ = c·P_θ` (whitened, CTF on the particle side).

Everything hinges on how tightly `Re⟨Y_R, Δ_R⟩` can be bounded:

| bound | cross-term bound | slack scales as | validity |
|---|---|---|---|
| **D (deterministic)** | `‖Y_R‖·‖Δ_R‖` (Cauchy–Schwarz / reverse triangle) | `√N_R` (noise norm; N_R = unevaluated pixels) | always |
| **P (high-probability)** | `(1+η)·M_R·‖Δ_R‖ + k·‖Δ_R‖/√2`, with `M_R = max_θ' ‖A_θ'R‖` over the grid (+ interpolation slack) and `k = √(2 ln(N_θ·N_blocks/ε))` | `√E_R + k` (remaining signal energy; k ≈ 6–9) | with probability ≥ 1−ε, **under RELION's own Gaussian white-noise likelihood**; η covers scale and model error |

P is valid because, after whitening, Y = A_true + n with n ~ CN(0, I) (the model RELION already scores with). The signal part is bounded by the reference itself; the noise part is Gaussian with std ∝ ‖Δ_R‖. With low-to-high marching, `n_R` is independent of every decision taken on the evaluated shells.

**Pruning condition** (both bounds, identical otherwise): prune hidden value θ at block b when `LB_b(θ) − UB(d_min) > τ`, with the budget rule of #20 so that the total discarded mass ≤ δ (default δ = 1e-3, the same order as `adaptive_fraction`'s residual). Prediction: P prunes once the evaluated-shell signal energy exceeds roughly `2·E_R + τ + k·√E_R` (≈ 30–50 nats plus twice the remaining energy). D needs the `√N_R` noise slack covered as well, so it rarely prunes before the last block.

## 2. Benchmark stage 1 — L0 (experiment M1-BB; replaces M1 in [[06-Revised-Roadmap-and-Work-Packages]])

**Inputs**
- Harness H0 (with its mandatory self-check).
- 300 particles from `Extract/job018`, stratified by defocus tercile and by an SNR proxy (job019 `rlnMaxValueProbDistribution` / log-likelihood).
- Regimes G2, G3, L4, L5. Optionally Class3D K=4 at G3 (class pruning).
- Reference: the job019 half-map of the particle's own half-set.
- Truth poses: job019 `run_data.star`.

**Computation per particle and regime**
1. **Exact baseline.** FP64 diff2 for every coarse hidden value, and for the fine children of the coarse-significant cells. Record the exact posterior.
2. **Shell order.** Radius-sorted pixels, equal-cost blocks with m ∈ {2, 4, 8}. Also a 2-level pose hierarchy: score order-(n−1) parents at low resolution first, then children.
3. **Bound variants**, all with the same pruning rule and δ:
   - **D0**: zero-fill (control; expected vacuous).
   - **D1**: deterministic, using `‖Y_R‖`.
   - **D2**: deterministic with exact per-(particle, orientation) `‖A_θR‖`.
   - **P1**: probabilistic, global union bound, ε ∈ {1e-3, 1e-6, 1e-9}, η ∈ {0, 0.1, 0.25}.
   - **P2**: probabilistic, per-tile union bound (smaller N_θ).
4. **Noise-model check.** This is the load-bearing check for P. From truth poses compute residuals `r = Y − s·A(θ_true)`. Then measure:
   - the distribution of `Re⟨r_R, Δ_R⟩ / (‖Δ_R‖/√2)` over random (θ, θ*) pairs;
   - tail frequencies at 3, 4, 5, 6σ vs Gaussian;
   - per-shell whiteness (ratio of the empirical variance to RELION's σ² estimate);
   - the empirical η, i.e. the ratio of ‖signal_R‖ to `M_R`.

**Metrics to report (per regime, stratum, variant)**
- **Work saved:** the fraction of (pixel × hidden-value) work avoided in the coarse pass and in the fine pass separately, plus survivors per block. Convert to a projected stage speedup with the per-block cost model.
- **Safety:** distribution of the true discarded mass per particle. Count **violations**, i.e. particles where the true discarded mass exceeds δ. Deterministic variants must have **0**. Probabilistic variants are tested at ε = 1e-3, where violations are observable: the measured rate must be ≤ ε with 95 % confidence. At ε = 1e-6 they are validated indirectly through the noise-model tail check.
- **Downstream effect:** max-posterior pose change vs the exact run, Δpmax, significant-set Jaccard, and pose error vs truth (pruning must not make it worse).
- **Decisive distribution:** prune rate vs per-particle whitened signal energy `E_s`, together with the measured `E_s` distribution of the beta-galactosidase particles.

**Decision rules**
- **Build anything (E1):** the best *admissible* variant saves ≥ 25 % of coarse work at G2/G3, or ≥ 20 % of fine-pass work at L4/L5.
- **P is admissible** if:
  - the violation rate at ε = 1e-3 is ≤ 1e-3 (95 % CI);
  - the empirical noise tails are no heavier than Gaussian up to 5σ, after the η margin;
  - every downstream metric is within `thresholds.json`.
- **Prefer P over D** only if, beyond admissibility, it saves ≥ 1.5× more work than the best D variant in at least one regime. Otherwise use D: the same speed for a stronger guarantee.
- If no variant reaches the build threshold, park #20 and record the measured numbers.

**Effort:** 3 agent-days on top of H0 (it replaces M1's 2 days).

## 3. Benchmark stage 2 — real timing on GPU (L1/L2)
Two implementation routes. Both expose `--bnb {off,det,prob} --bnb_eps <ε> --bnb_eta <η> --bnb_blocks <m>`. Only the bound formula differs between `det` and `prob`; the code path is shared.

- **E1-proto (optional, 5–7 agent-days; gives real numbers early, independent of cluster A).** On the **existing** coarse/fine kernels:
  - add a radius-sorted pixel permutation, applied once to `Fimg_`/`corr_img` and passed as an index table so the kernel derives (x, y) from it;
  - launch the coarse kernel per shell block over the surviving (orientation, translation) list;
  - compact survivors between blocks with a fused threshold kernel.
- **E1 (final, 12–18 agent-days).** Inside the A3/A4 GEMM, with K tiled by shell blocks and per-tile survivor compaction.

**L1:** coarse and fine stage ms/particle for `off`/`det`/`prob` on captured G2/G3/L4/L5 inputs. Report the survivor fraction per block and the overhead of the extra launches and compaction.

**L2:** per-stage timers and E-step time, using the same fixtures, seed and grid perturbation. Add a **paired exact audit**: the `off` run on identical inputs gives each particle's true discarded mass under `det` and `prob`. Pose and pmax agreement must stay within `thresholds.json`.

**L3 (milestone):** full auto-refine with `det` and with `prob`, 2 seeds each, vs baseline. Report wall time, final resolution (within 0.05 Å of baseline), and angular accuracy vs job019.

**Report** (in addition to the standard template in [[05-Test-Environment-Plan]]): a side-by-side table of bound type × regime giving work saved, measured stage speedup, end-to-end E-step speedup, audited discarded mass (max and 99.9th percentile), violation count, and pose deviation.

## 4. Interactions
- **#24 FP16.** The bound arithmetic must include the FP16 rounding margin chosen by M-P. Partial sums and the bound terms are kept in FP32.
- **#28 subsets.** A better reference raises evaluated-shell energy and therefore prune rates, so measure G3 with the job019 map vs the Class3D/job016 map to quantify this.
- **Framework.** P changes rule (3) "provable bound" into "bound holding with probability ≥ 1−ε under the model's own likelihood". This is a deliberate, user-approved departure to be benchmarked, not a default. The audited run must show it is empirically indistinguishable.

## Related
[[T3-Need-Based-Sampling-Gate-Branch-and-Bound]] · [[04-Revision-Round-6]] · [[06-Revised-Roadmap-and-Work-Packages]] · [[05-Test-Environment-Plan]] · [[T1-TensorCore-GEMM-Diff2-Batched-Particles]]
