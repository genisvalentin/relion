---
tags: [relion, finding]
code: F20
status: GATED
wp: [E0, E1]
---
# F20 — Shell-block branch-and-bound on diff2

## Summary
Evaluate diff2 over radius-sorted shell blocks; after each block, prune hidden values whose lower bound proves that their summed posterior mass is below a budget δ, and finish only the survivors. With a deterministic bound the slack of the unevaluated shells grows like √N (noise), so the model predicts pruning only at the last block, only in global searches and only for high-SNR particles (0–15 % of coarse work). A high-probability bound under RELION's own Gaussian likelihood has slack ∝ √E_R + k and could prune far more. By user decision both bound types are benchmarked in M1, then prototyped on the current kernels (E0) and, if worthwhile, built inside the batched GEMM (E1). This finding absorbs F04/F18 (single-checkpoint, zero-fill bound; nearly vacuous) and part A of F22 (seed ordering).

## Evidence
Code at afdd816:
- diff2(z) = ½·highres_Xi2 + Σ_p ½·Minvsigma2_p·|X_p − CTF_p·P_z,p|² (`ml_optimiser.cpp:7456-7462`; GPU `diff2.cuh:308`, `acc_ml_optimiser_impl.h:1287-1295`). Two-pass loop: `4557-4617`.
- Weights: `pdf_orientation · pdf_offset · exp(−Δdiff2)` (`8016-8023`), no `pdf_class` factor. `pdf_orientation` is `pdf_direction` (global) or `directions_prior·psi_prior` (local), mean-normalised (`7924-7942`; GPU `1960-1975`); Σ_d pdf_direction[c](d) = pdf_class[c] (`5226-5231`).
- adaptive_fraction selection: CPU sort at `8159` (walk `8131-8186`); GPU radix sort + scan at `acc_ml_optimiser_impl.h:2269-2270` (pass 0) and `2497-2498` (pass 1). The class gate (`ml_optimiser.cpp:7186`) runs before that class's diff2.
- Grid perturbation is applied in `expectationSetup` (`4014`). storeWeightedSums processes only pass-1 significant samples (`acc_ml_optimiser_impl.h:2539, 2784, 3410`), so B&B cannot reduce wavg/BP work.

Bound (blocks 0 < K_0 < … < K_m; unevaluated shells R):
- d_R(θ) − d_R(θ*) = ½(‖A_θR‖² − ‖A_θ*R‖²) − Re⟨Y_R, Δ_R⟩ with A_θ = c·P_θ (whitened, CTF on the particle side), Δ_R = A_θR − A_θ*R.
- **D (deterministic):** |Re⟨Y_R, Δ_R⟩| ≤ ‖Y_R‖·‖Δ_R‖, or per shell LB = ½(a_k − B_k)²₊ with a_k = ‖X_k‖_W and B_k = √(c_k·E_k) ≥ ‖CTF·P_z,k‖_W. Slack ∝ √N_R. Always valid.
- **P (high-probability):** (1+η)·M_R·‖Δ_R‖ + k·‖Δ_R‖/√2, M_R = max over the grid of ‖A_θ′R‖, k = √(2 ln(N_θ·N_blocks/ε)) ≈ 6–9. Valid with probability ≥ 1−ε under RELION's white Gaussian noise model; η covers scale and model error.
- Prune rule: U(z) = pdf_orientation·pdf_offset·exp(−(LB_j(z) − d_ref)) (exactly the arrays of the weight code); prune the largest set with Σ U ≤ δ_j·S_lower, Σ_j δ_j = δ = 1e-3, S_lower from fully evaluated seeds. The resulting posterior is within TV distance δ of **baseline RELION's** coarse-truncated posterior (adaptive_fraction bounds mass only under the coarse objective).
- Limits: holding a mass-carrying cell at a coarser grid or truncating a whole particle's shells cannot be certified (deterministic slack ≈ √(2d)·Λ with 2d ≈ N_pix); only "this hidden value carries negligible mass" can. Disabled in CC modes.

Model (T3 review §1.1; beta-gal box 256, 200 Å particle, 4 equal-pixel blocks; discrimination minus slack, pruning needs ≳ +20 nats):

| coarse radius | per-particle SSNR s0 | after block 1 | after block 2 | after block 3 |
|---|---|---|---|---|
| 30 px (order 2) | 1 | −1267 | −531 | −26 |
| 30 px (order 2) | 3 | −1632 | −261 | +638 |
| 59 px (order 3) | 1 | −3137 | −1281 | +152 |
| 59 px (order 3) | 3 | −3802 | −897 | +1442 |

Measured with the M0 NumPy harness (after posterior calibration): whitened signal energy at the true pose median 202 nats; best-vs-median log-likelihood gap 168–171 nats in a global order-2 search; poses 98 % within one sampling step; median pmax 0.353 vs 0.436 for job019. The per-particle rank correlation of harness posteriors with RELION is still open ([[SRC-04-Backlog|04-Backlog]] I07), so M0 is fit for distribution-level statistics only; per-particle claims need the GPU path (E0).

## Proposed change / implementation
- **E0** (5–7 agent-days, current kernels): radius-sorted pixel permutation applied once to `Fimg`/`corr_img`, per-block launches over the surviving (orientation, translation) list, fused threshold + compaction between blocks; flags `--bnb {off,det,prob} --bnb_eps --bnb_eta --bnb_blocks`.
- **E1** (12–18 agent-days, inside A3/A4): K ordered by shell radius with equal-pixel shell-aligned blocks; per block restore ½‖X_b‖²_w and the exact norm term A_b (the GEMM score alone can be negative), subtract the FP16 margin per block and clamp at 0; one tile = one particle's translations × an orientation tile, with budget δ_j·S_lower/N_tiles; seed tiles first (previous pose); ragged GEMM for survivors.
- Reference constants: c_k(i) = max_p W_p·CTF_i(p)² must include scale_correction²; E_k(c,d) must be computed on this iteration's perturbed grid (after `resetRandomlyPerturbedSampling`), tens of MB per class at fine orders. Every sample still pays block 0.

## Expected impact
Model estimates: D 0–15 % of coarse diff2 at G2/G3, ≈0 at L4/L5, 0–5 % of E-step; P unmeasured, potentially several × on global coarse passes plus fine-child pruning. On the beta-gal benchmark only ≈2 of 16 iterations are order-3 global, so the end-to-end ceiling is small; 3D classification (global search every iteration) is the main target.

## Gate / tests
- **M1** (≈3 agent-days on M0): 300 particles stratified by defocus and SNR proxy; regimes G2, G3, L4, L5 (optionally Class3D K=4 at G3); job019 half-map of the particle's own half-set; exact FP64 baseline. Variants D0 (zero fill, control), D1 (‖Y_R‖), D2 (exact ‖A_θR‖), P1 (global union bound, ε ∈ {1e-3, 1e-6, 1e-9}, η ∈ {0, 0.1, 0.25}), P2 (per-tile union bound); m ∈ {2, 4, 8}. Noise-model check on true-pose residuals: tails at 3–6σ vs Gaussian, per-shell whiteness, empirical η.
- Metrics: coarse and fine work saved, survivors per block; true discarded mass per particle and violations (D: must be 0; P at ε = 1e-3: rate ≤ ε with 95 % confidence); pose change, Δpmax, significant-set Jaccard; prune rate vs E_s.
- **Go:** an admissible variant saves ≥25 % of coarse work at G2/G3 or ≥20 % of fine work at L4/L5. Prefer P only if it saves ≥1.5× more than the best D. Otherwise park F20 with the numbers.
- E0/E1: L1 stage timers off/det/prob with survivors per block; L2 paired exact audit (flag-off run on identical inputs and perturbation) and pose/pmax within thresholds; L3 det and prob, 2 seeds each, acceptance rule.

## Links
[[SRC-02-Roadmap|02-Roadmap]] · [[SRC-03-Results|03-Results]] · [[SRC-04-Backlog|04-Backlog]] · [[SRC-F24-TensorCore-GEMM-Batching|F24-TensorCore-GEMM-Batching]] · [[SRC-F25-Specialization-Fusion-Graphs|F25-Specialization-Fusion-Graphs]] · [[SRC-F26-Particle-Compression|F26-Particle-Compression]] · [[SRC-F06-CTF-Envelope-Cutoff|F06-CTF-Envelope-Cutoff]] · [[SRC-F11-Adaptive-Budget-Certified-Reuse|F11-Adaptive-Budget-Certified-Reuse]] · [[SRC-F28-Subset-Warm-Start|F28-Subset-Warm-Start]]
