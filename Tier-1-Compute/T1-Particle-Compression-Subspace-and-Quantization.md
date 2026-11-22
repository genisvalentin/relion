---
tags: [relion, cuda, optimization, tier-1, compression, pca, quantization, steerable]
status: proposed
impact: high
risk: medium
files: [src/ml_optimiser.cpp, src/acc/acc_ml_optimiser_impl.h, src/healpix_sampling.cpp, src/image.h, src/preprocessing.cpp]
---
# T1: Compressing Particle Images — What Is Already Done, What Is Exact, What Is Approximate

> [!warning] Revision round 6 (2026-11-21)
> - C2 is gated on M-C2 and C3 on M-C3.
> - C4 is built with #16/Q6 inside A2.
> - C1 is work package B2.
> - Certification caveat: C1 and C3 certify only relative to their own declared objective, and C2 admits no lower bound.


> Answers the user idea *"compress particle images: noise compresses badly, real features are preserved, so we compute fewer numbers with a small precision penalty; use it per-iteration."* Static analysis plus a cost model (`_cost_model.py` (vault root)). Nothing has been measured.

## 0. Reframing the intuition precisely

For the E-step, what matters is the **likelihood difference between hidden states**. Split the whitened, CTF-weighted particle `Y` into a component inside a subspace `U` and a component orthogonal to it: `Y = Y_∥ + Y_⊥`. Then:

```
cross(o) = <Y, P_o> = <Y_∥, P_o∥> + <Y_⊥, P_o⊥>
```

- If every reference projection lies in `U` (`P_o⊥ = 0`), the compressed computation is **exact**: `‖Y_⊥‖²` is the same for all hidden states and cancels in the posterior.
- If not, the error per hidden state is `<Y_⊥, P_o⊥>`. Because `Y_⊥` is dominated by whitened noise (≈ unit variance per component), this error behaves like **N(0, ‖P_o⊥‖²_w)**. Its size depends on how much *whitened signal energy of the reference* falls outside `U`, **not on the noise**. That is the precise version of "noise compresses badly but features are preserved": the noise you throw away doesn't matter, as long as the basis retains the reference energy.
- The deterministic (worst-case) bound is `‖Y_⊥‖·‖P_o⊥‖`. It scales with `√(N−r)` because of the noise, so it is too loose to certify anything. This is the same `√N` obstacle that killed G2 in [[T3-Need-Based-Sampling-Gate-Branch-and-Bound]]. **Therefore compressed scoring must stay in the coarse pass**, or be guarded statistically rather than certified, and the fine pass must be exact. That keeps the EM framework invariant: the posteriors reaching the M-step are computed on uncompressed data.

## C0 — Already in RELION: Fourier cropping of the coarse pass (baseline)

The coarse pass is already computed on a Fourier-windowed image whose size follows the angular step: `coarse_res = (ang/360)·π·D / 1.2` (3D) (`ml_optimiser.cpp:5775-5797`; windowing at `acc_ml_optimiser_impl.h:1246-1249`). Example (360 px box, 300 Å particle): coarse box 24 px at order 2, 48 at order 3, 94 at order 4, 186 at order 5. That is 0.4–27% of the full-box pixels. **Most of the "drop the noisy high frequencies" gain is already realised in the coarse pass.** Further compression must exploit other structure.

## C1 — Real-space support ("Shannon-number" box), exact up to the mask — RECOMMENDED

- **Idea.** Particles are soft-masked to `particle_diameter`, and the outside is filled with noise by default or with zeros under `--zero_mask` (`ml_optimiser.cpp:6312-6391`). The box `L` is typically 1.5–2.5 × D, so the Fourier grid oversamples the masked signal by `L/D'` per dimension. Here `D' = D + 2·(CTF delocalisation at the current resolution) + mask edge`. The number of degrees of freedom (Shannon number) is ∝ `(D'/L)²·N`.
- **Method.** Per iteration, crop the masked particle in real space to `D'` (or resample its FT at spacing `1/D'`). Generate references on the same coarser Fourier sampling: the projector already samples a padded 3D FT at arbitrary points, and the reference is masked in real space anyway.
- **Exactness.** By Parseval, if both the masked particle and `CTF·P` vanish outside `D'`, the sum over the cropped grid equals the full sum. What is lost is (i) delocalised signal beyond `D'` and (ii) the fill noise, which carries no information. Choose `D'` from the current resolution so that delocalisation `λ·Δf·k` is covered. It grows late in refinement, so the gain shrinks there: per-iteration control.
- **Gain.** `(L/D')²` on **every** per-pixel cost: both passes, wavg, BP, FFT, H2D. Typical 1.5–3× in early and mid iterations, and ~1–1.5× in final high-resolution iterations with large defocus.
- **Caveats.**
  - The noise spectrum `σ²(k)` is estimated per Fourier shell. On the cropped grid it must be re-estimated or rescaled (shell areas change by `(D'/L)²`).
  - The M-step must still backproject consistently. Either backproject the uncropped image (E-step-only use, safest) or rescale. Keeping the M-step on full data follows the vault's "freeze/compress only in the E-step" rule.
  - Interacts with [[T3-Per-Particle-CTF-Envelope-Fourier-Cutoff]]: the same per-particle forward-model discipline applies.

## C2 — Reference-adaptive subspace (PCA / eigen-images) for the coarse pass — PROMISING, MUST BE MEASURED

- **Idea.** Each iteration, compute a rank-r basis `U` (randomised SVD) of the **whitened** projection library at coarse size. Project each particle once (`U^H Y`, cost r·N per translation) and score in r dimensions: cost `B·T·O·r` instead of `B·T·O·N`.
- **Error control.** Choose r per iteration so that `max_o ‖P_o⊥‖²_w ≤ ε` (e.g. ε=0.1 → error std ≈0.3 log units). Then widen `adaptive_fraction` slightly so that coarse ranking errors cannot drop real mass. The fine pass stays exact.
- **Where it helps most.**
  - **Local searches.** A particle's candidate projections lie within a ±3σ cap (`selectOrientationsWithNonZeroPriorProbability`, `ml_optimiser.cpp:6000-6036`). Projections of nearby orientations are highly correlated, so **local** bases (per direction cap) should have much lower rank than a global one.
  - Large coarse boxes (orders 4–5: N = 3.5k–13.6k).
- **Unknown.** The singular-value decay of whitened projection sets for real maps. **This is the single most important experiment for the compression track.** Take a refined map, generate the order-4/5 coarse library, whiten with a real `σ²`, compute the spectrum, and report r(ε). It needs a few hours with NumPy/CuPy and no RELION changes.
- **Plausible gain:** 2–5× on coarse-pass FLOPs at mid and late iterations. It composes multiplicatively with the tensor-core GEMM, since the compressed problem is still a GEMM: `[B·T × r]·[r × O]`.

## C3 — Steerable / polar-Fourier in-plane rotation via FFT — HIGH VALUE FOR GLOBAL SEARCHES

- **Idea.** Different ψ for the same projection direction are rotations of one central slice. Resample `Y` and `P_dir` on polar Fourier rings (r, θ). Then `cross(ψ) = Σ_r Σ_m Y_{r,m} conj(P_{r,m}) e^{imψ}`. For each angular frequency m this is a complex GEMM over (particle·translation) × directions × radial index. One inverse FFT over m then gives **all ψ at once**.
- **Cost.** O_dir·N instead of O_dir·n_ψ·N, i.e. **÷ n_ψ (24 at order 2, 48 at order 3, 96 at order 4)**, plus a small FFT term. This is the classic SPIDER/SPARX polar multi-reference trick (and the core of steerable-PCA/Fourier–Bessel methods). The CTF and whitening stay particle-side and are not ψ-dependent, so they fit naturally. Astigmatism is fine because it lives in `Y`, not in `P`.
- **Approximation.** Cartesian→polar interpolation error. Acceptable for the coarse pass; keep the fine pass Cartesian.
- **Gain.** The order-3 global coarse pass (2.7 GMAC/particle in the cost model, the largest single term) drops by up to ~40× in FLOPs (n_ψ = 48, less FFT and interpolation overhead), on top of tensor-core gains. Biggest win for **3D classification** (global search every iteration × K classes) and initial global auto-refine iterations. For local searches the ψ window is small (~13 samples), so the gain is ~3–5×.

## C4 — Lossy storage quantization of whitened particles (I/O + GPU residency) — RECOMMENDED

- **Key fact: noise *tolerates* lossy quantization.** For whitened data (unit noise variance), uniform quantization with step Δ adds variance Δ²/12:

| format | clip | added noise variance | SNR loss |
|---|---|---|---|
| INT8 | ±6σ | 1.8e-4 | 0.02% |
| 6-bit | ±5σ | 2.0e-3 | 0.2% |
| 4-bit | ±4σ | 2.1e-2 | 2% |

- **Proposal.** Cache each particle's whitened, CTF-independent Fourier transform, cropped to `current_size` (or to the C1 support grid), in INT8 with per-shell scale (or FP16). This extends [[T1-Precomputed-Fourier-Particle-Stacks]] (#16), which already argued for not recomputing FFTs every iteration: they are recomputed today in `getFourierTransformsAndCtfs`.
- **Memory.** At current box 172: ~11.6k complex/particle × 2 B ≈ 23 KB, so 1M particles ≈ 23 GB. The dataset can live **entirely in GPU HBM** (80–192 GB) for most of a refinement, which eliminates disk I/O, CPU FFT, CPU CTF build and per-particle H2D (~0.5–1 MB per particle per pass today). Rebuild the cache only when `current_size` grows past the cached size, or keep a full-size INT8 copy in host RAM.
- **Per-iteration.** 4–6-bit for early, low-resolution iterations; INT8 or FP16 mid-run; FP32 re-read from the original stacks for the final iteration, preserving the existing `--float16` semantics.
- Existing precedent: `--float16` particle storage (MRC mode 12) is an I/O-only format (`preprocessing.cpp:57`, upcast at `image.h` `castPage2T`). This proposal is the same principle applied to the whitened Fourier representation, plus GPU residency.

## C5 — Multi-resolution stacks
Already covered by [[T1-Multi-Resolution-Particle-Stack-IO]] (#15). C4 subsumes most of its I/O benefit once GPU residency is in place.

## Per-iteration compression policy (proposed)

| regime | C1 support box | C2 subspace | C3 polar ψ-FFT | C4 storage |
|---|---|---|---|---|
| initial global (order 2–3), low res | on (D'≈D) | off (N already tiny) | **on** | 4–6-bit, GPU-resident |
| local order 4, mid res | on | **on, local bases** | on (small ψ window) | INT8 |
| local order 5+, high res | on, D' growing with delocalisation | on, ε tightened | optional | INT8 / FP16 |
| final iteration (`do_use_all_data`) | off (full box) | off | off | FP32 from original stacks |

The fine pass is always uncompressed and Cartesian, except for C1 with exact support. The M-step always uses the uncompressed data.

## Related
[[T1-TensorCore-GEMM-Diff2-Batched-Particles]] · [[T1-Precomputed-Fourier-Particle-Stacks]] · [[T1-Multi-Resolution-Particle-Stack-IO]] · [[T3-Per-Particle-CTF-Envelope-Fourier-Cutoff]] · [[03-Speedup-Synthesis-10x]] · [[00-MOC-RELION-CUDA-Optimization]]
