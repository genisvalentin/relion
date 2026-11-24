---
tags: [relion, finding]
code: F26
status: GATED
wp: [B1, B2, B3, Q6, A2]
---
# F26 — Particle compression: support box, subspace, polar ψ-FFT, quantised cache

## Summary
For the posterior only likelihood differences between hidden states matter, so noise that is discarded consistently does not matter as long as the reference energy is kept. Four compression routes follow: F26-C1 a real-space support ("Shannon") box (B2), F26-C2 a reference PCA subspace for the coarse pass (B3, gated on M3), F26-C3 polar ψ-FFT for global searches (B1, gated on M4), and F26-C4 a quantised GPU-resident whitened particle cache (Q6 → A2). The fine pass and the M-step stay uncompressed. Measured warning: an FP16 projection library without margins flipped 1 of 1000 particles by ≈180°, so reduced-precision reference storage needs certified or statistical margins.

## Evidence
Code at afdd816:
- C0, already in RELION: the coarse pass works on a Fourier window sized by the angular step, `coarse_resolution = (ang/360)·π·D/1.2` (`ml_optimiser.cpp:5775-5797`; window at `acc_ml_optimiser_impl.h:1249`). Model at box 256: coarse radius 30 px at order 2, 59 px at order 3.
- Particles are soft-masked to the particle diameter, outside filled with noise (or zeros with `--zero_mask`) (`ml_optimiser.cpp:6312-6391`); box L is typically 1.5–2.5 × D.
- Local-search candidates lie in a ±3σ cap (`selectOrientationsWithNonZeroPriorProbability`, `ml_optimiser.cpp:6000-6036`, call `6023`).
- Precedent for I/O-only reduced precision: `--float16` stacks (`preprocessing.cpp:57`; upcast in `image.h` `castPage2T`, `:582`, read path `:712-716`).

Error model: with Y = Y_∥ + Y_⊥ for a subspace U, cross(o) = ⟨Y_∥, P_o∥⟩ + ⟨Y_⊥, P_o⊥⟩. The error per hidden state behaves like N(0, ‖P_o⊥‖²_w), set by the reference energy outside U, not by noise. The deterministic bound ‖Y_⊥‖·‖P_o⊥‖ grows like √(N−r) and certifies nothing.

Certification status: C1 and C3 certify only with respect to their own declared coarse objective (C3: positive quadrature weights make rings = shells, so shell-block bounds of [[SRC-F20-Branch-and-Bound|F20-Branch-and-Bound]] still apply). C2 scores are not a sum of non-negative terms, admit no lower bound, and must not feed F20 pruning.

Measured: K3 projection library at G3 — FP32 bit-identical, kernel 3.40 → 3.00 ms, no end-to-end gain (136.9 vs 137.0 s); FP16 2.70 ms but 1/1000 particles flipped by ≈180°. Parked for global-search-heavy jobs.

## Proposed change / implementation
- **F26-C1 → B2 (no gate beyond A2):** per iteration crop the masked particle in real space to D′ = D + 2·delocalisation(current resolution) + mask edge, generate references on the same Fourier sampling, re-estimate or rescale σ²(k) on the cropped grid; the M-step stays on the full box. Delocalisation model shared with [[SRC-F06-CTF-Envelope-Cutoff|F06-CTF-Envelope-Cutoff]].
- **F26-C2 → B3 (gate M3):** per iteration a rank-r basis of the whitened coarse projection library, preferably local bases per direction cap; score in r dimensions; r chosen so max_o ‖P_o⊥‖²_w ≤ ε; widen the threshold accordingly.
- **F26-C3 → B1 (gate M4):** resample Y and P on polar rings; for each angular frequency m a GEMM over (particle·translation) × directions × radius, then one inverse FFT over m gives all ψ. CTF and whitening stay particle-side; astigmatism lives in Y. Coarse pass only.
- **F26-C4 → Q6, A2:** cache each particle's whitened, CTF-independent FT cropped to current_size in INT8 with per-shell scale, or FP16, GPU-resident; added noise variance Δ²/12 (INT8 ±6σ: 1.8e-4, 6-bit ±5σ: 2e-3, 4-bit ±4σ: 2.1e-2); FP32 from the original stacks in the final iteration. Memory (model): ≈23 KB per particle at current box 172 → 1M particles ≈ 23 GB. Subsumes multi-resolution stacks (closed F15).

## Expected impact
Model estimates: C1 1.5–3× on every per-pixel cost early/mid, ≈1–1.5× late; C2 2–5× coarse FLOPs if r(ε) is small, ≈1× if the library is full-rank; C3 up to ÷n_ψ in FLOPs (n_ψ = 24/48/96 at orders 2/3/4) → realistic 5–20× on global coarse passes, 3–5× local; C4 5–10× on preparation and I/O. All compose with the GEMM form ([[SRC-F24-TensorCore-GEMM-Batching|F24-TensorCore-GEMM-Batching]]). On the beta-gal benchmark global iterations are few, so C3 matters mainly for 3D classification.

## Gate / tests
- **M3 (subspace rank):** singular spectrum of whitened coarse projection libraries (global and per local cap, orders 4–5) from job019 maps; r(ε) for ε = 0.05/0.1/0.3. Go: r/N ≤ 0.3 at L4/L5.
- **M4 (polar ψ):** polar resampling of particles and projections; ψ-FFT scores vs Cartesian; coarse significant-set agreement and pose agreement at G2/G3. Go: recall ≥ 0.999 with a ≤1.5× larger significant set.
- Builds: L1 ms/particle and deviation; L2 per-stage timers and poses/pmax/significant sets in the relevant regimes; C1 exactness check (cropped sum = full sum when mask and CTF·P support ⊆ D′); L3 acceptance rule.

## Links
[[SRC-02-Roadmap|02-Roadmap]] · [[SRC-03-Results|03-Results]] · [[SRC-F24-TensorCore-GEMM-Batching|F24-TensorCore-GEMM-Batching]] · [[SRC-F16-Particle-FT-Cache|F16-Particle-FT-Cache]] · [[SRC-F20-Branch-and-Bound|F20-Branch-and-Bound]] · [[SRC-F06-CTF-Envelope-Cutoff|F06-CTF-Envelope-Cutoff]]
