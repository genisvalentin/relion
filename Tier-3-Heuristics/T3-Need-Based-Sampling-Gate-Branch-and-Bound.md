---
tags: [relion, cuda, optimization, tier-3]
status: proposed (new; answers the "per-particle behavioral sampling gate" ask; generalises and subsumes T3-Certified-Partial-Shell-Bound-Pruning's pass-0-only mechanism to both passes and all shell blocks)
impact: high
risk: medium-high
files: [src/ml_optimiser.cpp, src/ml_optimiser.h, src/acc/acc_ml_optimiser_impl.h, src/acc/cuda/cuda_kernels/diff2.cuh]
---
---
tags: [relion, cuda, optimization, tier-3]
status: proposed (new; generalises and subsumes T3 Certified Partial-Shell Bound Pruning)
---
# T3: Need-Based Per-Particle Sampling Gate as Certified Shell- and Level-Progressive Branch-and-Bound

> [!warning] Revision round 6 (2026-11-21)
> **Benchmark deterministic vs high-probability bounds first: [[T3-BnB-Deterministic-vs-Probabilistic-Bounds]] (M1-BB, then E1-proto/E1).** Revise and measure before building. Build only inside the #24 GEMM with shell-blocked K. Expected 0–15 % of the coarse pass at G2/G3, ≈0 at L4/L5. Work package E1. Details: `_review/T3-review.md`.


## Ask
Only particles that need it should reach finer sampling and higher Fourier shells. The decision must come from the particle's own evidence, not from the static, metadata-derived k_lim(i) of the Coherence-Envelope note.

## Why the existing mechanisms do not answer it
- Per-Particle Coherence-Envelope Cutoff: a fixed model term derived from metadata. It is intentionally blind to the particle's evidence.
- Certified Partial-Shell Bound Pruning (T3): pass 0 only, one checkpoint k1, and the shells it has not evaluated are lower-bounded by 0. It decides whether a sample is evaluated at one level. It does not decide how far survivors are refined or how many shells they see.

## What a behavioural gate is allowed to be
G1. Model unchanged. A gate that changes a particle's grid or truncates its shells as a model is a data-dependent prior or forward model, which fails check 2 (same failure as the withdrawn Tier-2 sigma narrowing). Every particle's posterior stays over RELION's global grid G_t (coarse plus oversampled). Every retained hidden value is scored over all shells up to K_max(i) = min(current_size, k_lim(i)).
G2. A cell that carries mass cannot be held at a coarser grid. For a child z' of centre c: d(z') − d(c) = −Re⟨R_c, ΔP⟩_W + ½‖ΔP‖²_W, where R_c = X − CTF·P_c and ΔP = CTF·(P_z' − P_c). The best deterministic bound is |d(z') − d(c)| ≤ √(2d(c))·Λ + ½Λ² with Λ ≥ ‖ΔP‖_W. At a significant c, 2d(c) ≈ N_pix (the whitened residual is noise), while Λ² ≈ Σ_k N_k·SSNR_k·min((2π·k·δ·r_p/L)², 2) ≫ 1/N_pix for any particle with signal. The bound is far too loose. Cauchy–Schwarz is tight for an adversarial residual. The argument that the residual is uncorrelated noise holds only under the model and only with some probability, and it fails for exactly the misfit or junk particles a gate would target. The same applies to a behavioural shell ceiling for the whole particle: dropping shells k > K for all poses shifts relative log-weights by up to Σ_{k>K} 2·a_k·B_k ≫ 1. Rejected.
G3. What can be certified: that a given hidden value carries negligible mass, before it gets more shells or is refined further. The gate therefore works at (particle, hidden value, shell block) granularity. Each particle's sampling depth and shell depth follow from its data. If a particle's evidence concentrates early, only a handful of its hidden values reach high shells and pass-1 refinement. If its evidence is diffuse, many do, because the exact posterior requires it.

## Mechanism
1. Shell blocks 0 < K_0 < K_1 < … < K_m = K_max(i). Default m = 4 with equal pixel counts per block. Pixels use the radius-sorted layout from T3. Shells above K_max are constant across poses (RELION's highres Xi2 path) and cancel exactly.
2. Per-particle constants, computed once per iteration at O(N_pix): a_k = ‖X_k‖_W, and c_k(i) = max_{p∈shell k} W_p·CTF_i(p)².
3. Reference constants per iteration, computed after the M-step and shared by all particles: E_k(c,d) = max over in-plane ψ on the grid of ‖P_{c,d,ψ,k}‖², for every class c and direction d (coarse directions, plus fine directions for pass 1). Hidden values are discrete grid points, so the maximum over the grid is exact and needs no continuity argument. Translations are unit-modulus phase factors and leave |P| unchanged. B_k(i,c,d) = √(c_k(i)·E_k(c,d)) ≥ ‖CTF_i·P_z,k‖_W for every z with class c and direction d.
4. Lower bound after block j, with the unevaluated shells filled in: LB_j(z) = Σ_{k≤K_j} d_k(z) [exact] + Σ_{K_j<k≤K_max} ½·((a_k − B_k)_+)² + const. Proof: the reverse triangle inequality per shell gives ‖X_k − CTF·P_z,k‖_W ≥ |a_k − ‖CTF·P_z,k‖_W| ≥ (a_k − B_k)_+. LB_j ≥ T3's LB_k1, and is strictly tighter because T3 uses 0 for these shells. LB_m(z) = d(z).
5. Seeding: evaluate a small seed set in full first. Use R1's best stored samples if available, otherwise the n_seed best samples by LB_0 (default 8). (An earlier draft proposed seeding from a null "zero-signal" hidden value; that component was withdrawn — see [[T3-Freezing-and-Giving-Up-Null-Component]] — because giving a fixed-reference hidden value special M-step treatment crosses the E-step/M-step boundary. Seeding here uses only ordinary, fully-evaluated signal hidden values.) d_ref = the smallest seed diff2. S_lower = the sum of the seed weights on the d_ref scale.
6. Budgeted pruning at every block boundary in pass 0 and pass 1. U(z) = pdf_class·pdf_orientation·pdf_offset·pdf_direction·exp(−(LB_j(z) − d_ref)). Prune the largest prefix of samples sorted by increasing U with Σ U ≤ δ_{p,j}·S_lower, using exact cumulative selection (T3 Strategy B, no full sort). S_lower is updated as samples complete. It only grows, so earlier decisions stay valid. Σ_{p,j} δ_{p,j} = δ_prune (default 1e-3, split equally).
7. Guarantee. For the pruned set P: Σ_P w ≤ Σ_P U ≤ Σ_{p,j} δ_{p,j}·S_lower,j ≤ δ_prune·Z, because S_lower ≤ Σ_survivors w ≤ Z (the true total). Survivors are evaluated up to K_max, giving exact weights under the same likelihood (check 2), computed fresh (check 1). The renormalised posterior is within TV distance δ_prune of the exact one, so every bounded M-step statistic F is within 2·δ_prune·sup|F| (check 3). Pass-1 children are generated only for pass-0 survivors that RELION's own adaptive_fraction marks significant. That coarse-cell rule is RELION's existing baseline, not a new approximation.
8. Levels. Extra coarser orders, R1 history and per-particle depth statistics may only set the evaluation order (seed choice, best-first scheduling of blocks), never exclude samples (G2).
9. Per-particle certificate in metadata: mass_retained_lower_bound = 1 − Σ_P U / S_lower. The histogram of shell depths reached and the fine-sample count are the observable per-particle sampling.
10. Disabled in CC-score modes. Composition: total discarded ≤ δ_prune (+ δ_reuse on the R1 path) (+ RELION's 1 − adaptive_fraction of computed mass).

## Expected effect
A pruned sample costs about (pixels up to its pruning block) / N_pix. Pruning at block j needs the low-shell mismatch of wrong poses (≈ ½Σ_{k≤K_j} N_k·SSNR_k·(1 − correlation)) to exceed the slack left by the unevaluated shells (≈ Σ_{k>K_j} a_k·B_k ~ Σ N_k·√SSNR_k) plus log(N_samples/δ). It works best for particles with good low-resolution SNR and gives nothing for very low-SNR particles, which then get a full exact search. That is the safe failure mode. Gains are data-dependent and must be measured on benchmark datasets.

## Required refactor
- Radius-sorted layout (T3). Block-tiled diff2 kernels that keep each surviving sample's partial sum in device memory. Stream compaction of survivors between blocks. U and exact cumulative-mass selection computed on the device.
- The pass 0 and pass 1 calls in getAllSquaredDifferences are replaced by one generic sparse (sample, block) evaluator.
- A reference pass after the M-step computes E_k(c,d): reference-only cost, shared by all particles, a few MB.
- Variable work per particle: a persistent-thread work queue over (particle, block) tasks within a GPU batch, with stage-synchronous batches to keep warps coherent.
- Metadata: certificate and depth histogram, gathered over MPI.
- The current fixed two-pass structure and the loop over every pixel per orientation are replaced, not worked around.

## Gold-Standard Guardrail
- Every per-iteration quantity this mechanism uses (`a_k`, `c_k(i)`, and the reference constants `E_k(c,d)` computed once per iteration after the M-step) is derived exclusively from that iteration's own halfset's model and that halfset's own particles — the reference constants are shared only among particles of the SAME halfset's reconstruction, mirroring how the reference itself is already halfset-scoped under `--split_random_halves`.
- The gate changes nothing about WHICH hidden values exist or HOW they are scored (G1: "every particle's posterior stays over RELION's global grid... every retained hidden value is scored over all shells up to K_max(i)") — it only changes which hidden values get a full evaluation before a provably-bounded prune, with the bound logged per particle (`mass_retained_lower_bound`). This is symmetric across halfsets by construction: the same `delta_prune` budget and the same bound-construction rule (G2/G3) apply regardless of halfset membership.
- No particle's shell depth or sampling depth is ever determined by a STATIC per-halfset rule that could differ between halves — it is determined per iteration from that particle's OWN fresh evidence, recomputed every iteration (check 1), so there is no mechanism by which one halfset's particles could systematically reach different sampling depths than the other's for reasons other than their own genuinely different data.

## Follow-up (added after a per-particle HEALPix order review pass)
See [[T3-Per-Particle-Healpix-Order-Gradient-Certified-Stop]] Part B: a gradient-certified refinement of this note's own G2 bound, recovering most (not all) of G2's lost orders of magnitude by computing the exact first-order cross term instead of bounding it. Gated behind profiling — do not build without first confirming wide-posterior coarse-cell evaluation is a real bottleneck.

## Follow-up (added after a cohort-behavior review pass)
See [[T3-Defocus-Cohort-Seeding-and-Prior]], whose Part A confirms cohort-informed seed choice needs no new certificate (it only affects efficiency within this note's existing eps-envelope), and whose Part C extends this note's own G2 finding to show no deterministic cross-particle bound exists for certified pruning, at any cohort size.

## Related Notes
- [[00-MOC-RELION-CUDA-Optimization]]
- [[T3-Certified-Partial-Shell-Bound-Pruning]] — this note generalises that note's single-checkpoint, pass-0-only bound to a multi-block, both-passes mechanism; shares the exact cumulative-mass selection (Strategy B) and the budgeted-pruning structure
- [[T3-Per-Particle-CTF-Envelope-Fourier-Cutoff]] — orthogonal and composable: that note fixes a STATIC per-particle box-size ceiling `K_max(i)` from metadata before the E-step even starts; this note then decides, per iteration and per hidden value, how much of that already-fixed shell range actually gets evaluated
- [[T3-Per-Particle-Adaptive-Budget-and-Convergence]] — R1's stored support `S_i` can seed this note's block-0 seed set, and this note's block-tiled evaluator is what makes a "frozen" particle's restricted re-evaluation cheap
- [[T3-Freezing-and-Giving-Up-Null-Component]] — "giving up" on a particle is this engine (and R1) reaching their natural limit, not a separate mechanism; that note's earlier null-hidden-value seed proposal is withdrawn
