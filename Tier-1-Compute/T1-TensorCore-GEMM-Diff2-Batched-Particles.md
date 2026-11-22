---
tags: [relion, cuda, optimization, tier-1, tensor-core, fp16, batching]
status: proposed
impact: very-high
risk: medium
files: [src/acc/cuda/cuda_kernels/diff2.cuh, src/acc/cuda/cuda_kernels/wavg.cuh, src/acc/acc_ml_optimiser_impl.h, src/acc/acc_helper_functions_impl.h, src/acc/cuda/cuda_ml_optimiser.cu, src/ml_optimiser.cpp]
---
# T1: Tensor-Core GEMM Reformulation of diff2/wavg with Particle Batching and a Per-Iteration Precision Schedule

> [!warning] Revision round 6 (2026-11-21)
> - **Margin correction.** The deterministic bound `2u·Σ|Y||P|` is ~√N times the RMS error (≈1.5–16 nats, not 0.02–0.07). It omits the FP32-accumulation term and is invalid under 3M complex multiplication.
>   - Use **4M** products.
>   - Pick the margin policy (statistical `k·σ_tile` or deterministic) from experiment **M-P**.
>   - Audit the discarded mass at L2.
>   
>   FP16 for the coarse pass remains sound.
> - **Test-GPU constraints** (Ada sm_89, 8 GB): use `mma.sync`/cuBLASLt, not wgmma/TMA. The precomputed library fits only for orders 2–3; local orders use on-the-fly tiles.
> - Implementation is split into work packages A1–A7 in [[06-Revised-Roadmap-and-Work-Packages]].


> **This note supersedes the Tensor-Core verdict in [[T1-Mixed-Precision-Feasibility]].** That note said *"Tensor Cores: not applicable — diff2 is a scatter-reduce, not a GEMM"* and *"FP16 is NOT safe"*. Both conclusions came from analysing the kernel in its **current algebraic form**. Expand the square, whiten the data, and put the CTF on the particle side instead of dividing by it, and the dominant term becomes a dense complex GEMM. With FP32 accumulation, the FP16 error is then far below the posterior's sensitivity, at least for the coarse pass. Status: static analysis only. Nothing was built or measured.

## 1. What the code does today (verified)

- **Coarse pass** `cuda_kernel_diff2_coarse` (`src/acc/cuda/cuda_kernels/diff2.cuh:23`). Each block owns `eulers_per_block` orientations (16 for REF3D, `cuda_settings.h:96`). Each thread owns one translation (`tid % translation_num`, `diff2.cuh:58-60`). The kernel loops over pixels and:
  1. projects the reference on the fly via `tex3D` trilinear lookup (`diff2.cuh:98-128`);
  2. phase-shifts the particle on the fly with `sincosf` (`translatePixel`, `cuda_device_utils.cuh:110`);
  3. accumulates `(ref - shifted)^2 * corr` in FP32 (`diff2.cuh:176-181`);
  4. finishes with global atomics (`diff2.cuh:186-188`).
  
  Structurally this is already a tiled `[orientations × pixels] · [pixels × translations]` product, but it runs on CUDA cores.
- **Fine pass** `cuda_kernel_diff2_fine` (`diff2.cuh:192`). One block per (orientation, ≤`chunk_sz`=7 translations) job, with a sparse job list from `collect2jobs`.
- **wavg** (`wavg.cuh:13`). One block per significant orientation. For each pixel it loops over all translations (`wavg.cuh:124`), applies weights, and atomically adds 3 per-pixel sums (`wavg.cuh:147-149`).
- **One particle at a time per host thread** (`cuda_ml_optimiser.cu:274-295`, call at `:284`). There is no cross-particle batching in any kernel. `--pool` only pools images in CPU RAM.
- **GPU-specific ill-conditioning.** On the host, the particle is **divided by the CTF** (`acc_ml_optimiser_impl.h:1252-1268`: `pixel_correction /= ctf`), and `corr_img = Minvsigma2 · ctf² · scale²` (`acc_helper_functions_impl.h:164-196`). Near CTF zeros, `X/ctf` has huge dynamic range that is cancelled later by a tiny weight. **This is why FP16 looks hopeless in the current formulation, and it must change before any precision reduction.**

## 2. The reformulation

For particle *b*, translation *t*, orientation *o*, with whitening weight `w_k = 1/σ²_k`, CTF `c_bk`, and shift phase `s_tk`:

```
diff2(b,t,o) = ½ Σ_k w_k |c_bk P_ok − s_tk X_bk|²
             = ½‖X_b‖²_w                         (constant per particle → drops out of the posterior)
             + ½ Σ_k (w_k c_bk²) |P_ok|²         (= A[b,o]: real GEMM  [B × N]·[N × O])
             − Re Σ_k (w_k c_bk s_tk X_bk) · conj(P_ok)   (= C[(b,t),o]: complex GEMM [B·T × N]·[N × O])
```

- `Y[(b,t),k] = w_k c_bk s_tk X_bk` is the whitened, CTF-weighted, shifted particle. It is built **once per particle per iteration** (T×N complex values). No division by the CTF is needed, so the matrix is well-conditioned: whitened entries are ~N(0,1)-scale.
- `P[k,o]` is the reference projection. In global searches all particles share the same orientation set (`ml_optimiser.cpp`, prior mode NOPRIOR), so **one projection tile serves B particles**. Today every particle re-projects every orientation.
- `A[b,o]` is cheap: it has no T dimension. It can be computed in FP32 or even approximated by radial-shell sums when `c_bk` is non-astigmatic.
- A complex GEMM maps to 3 real GEMMs (3M method) or 4 real GEMMs on tensor cores. FP32 accumulation is native to `mma.sync`/`wgmma`.

**wavg is also a GEMM.** The weighted image per orientation is `Σ_t w(o,t) · s_tk X_k = X_k · Ŵ_o(k)`, where `Ŵ_o(k) = Σ_t w(o,t) e^{-i k·t}`. That is a GEMM `[O × T] · [T × N]` with the phase matrix, or equivalently a tiny NUFFT of the weight distribution. Either way, the per-pixel translation loop with 3 atomics/pixel/orientation is replaced by a dense product plus one reduction.

## 3. Precision analysis (why FP16 inputs + FP32 accumulate is safe here)

The posterior only uses diff2 **differences** between hidden states, in log-likelihood units (`exp(-(diff2 - min))`, cutoff at 88 in float, `ml_optimiser.cpp` `convertAllSquaredDifferencesToWeights`). Rounding the inputs of the cross term to precision *u* gives an error with standard deviation ≈ `u·√2·√E_s`, where `E_s = Σ_k w_k c²|P|²` is the particle's whitened signal energy. Accumulation is FP32, so there is no running-sum drift.

| whitened signal energy E_s | FP16 (u=2⁻¹¹) | BF16 (u=2⁻⁸) | FP8-E4M3 (u=2⁻⁴) |
|---|---|---|---|
| 100 | 0.007 | 0.055 | 0.88 |
| 1 000 | 0.022 | 0.18 | 2.8 |
| 10 000 | 0.069 | 0.55 | 8.8 |

(log-likelihood units; computed by `_cost_model.py` (vault root).)

- **FP16 / TF32**: errors are 1–2 orders of magnitude below the ~1-unit posterior sensitivity. Safe for the coarse pass at every resolution, and plausibly for the fine pass in early and mid iterations.
- **BF16**: acceptable for coarse **ranking** only, with a widened margin.
- **FP8**: unusable for likelihoods, except possibly a pre-screen guarded by a certified margin (see below).
- The old note's three objections in turn:
  - **Phase accuracy:** phases are still computed in FP32 when `Y` is built; only the stored product is rounded, and that error is counted above.
  - **Catastrophic cancellation:** removed by dropping the constant `‖X‖²` and never forming `ref − shifted`.
  - **Accumulation overflow:** tensor cores accumulate in FP32.
- **Certifiability.** A deterministic per-entry bound `|δC| ≤ 2u Σ_k |Y_k||P_k|` is available from the same GEMM run on absolute values, at tiny extra cost if done per tile. The coarse-pass significance threshold (`adaptive_fraction`, default 0.999, `ml_optimiser.cpp:1002`) can be inflated by this bound. That makes FP16 coarse selection provably no worse than FP32 selection, which fits the vault's certification principle in [[T3-Certified-Partial-Shell-Bound-Pruning]].
- **Exact-precision fallback.** For the fine pass in late iterations, use split-FP16 (Ozaki-style `X = X_hi + X_lo`, 3 GEMMs: `hi·hi + hi·lo + lo·hi`) or 3×TF32. This recovers ≈FP32 accuracy at about 1/3 of tensor-core peak, which is still several times the FP32 CUDA-core peak.

## 4. Problem sizes (cost model, not measurement)

Box 360 px, 1.05 Å/px, 300 Å particle, C1, defaults (coarse-size rule `ml_optimiser.cpp:5775-5797`; local searches from HEALPix order 4, `ml_optimiser.cpp:738`):

| phase | coarse box | current box | coarse O | T | coarse N (complex px) | coarse GMAC/particle | fine GMAC/particle (100 / 1000 significant) |
|---|---|---|---|---|---|---|---|
| order 2 global | 24 | 70 | 4 608 | 81 | 226 | 0.08 | 0.01 / 0.06 |
| order 3 global | 48 | 114 | 36 864 | 81 | 904 | **2.70** | 0.02 / 0.16 |
| order 4 local | 94 | 172 | ~1 500 | 37 | 3 469 | 0.19 | 0.04 / 0.37 |
| order 5 local | 186 | 236 | ~1 500 | 37 | 13 585 | 0.77 | 0.07 / 0.70 |
| final (full box) | 186 | 360 | ~1 500 | 37 | 13 585 | 0.77 | 0.16 / 1.63 |

- Global-search coarse passes dominate. This applies above all to **3D classification**, which runs a global search every iteration × K classes, and to the order-3 iterations of auto-refine. These are GEMMs with K-dimension ~10²–10³ and M = B·T ≈ 81·B. To feed tensor cores well, B ≥ 8–32 particles per launch.
- **A precomputed FP16 projection library** removes texture projection from the coarse pass entirely: order 2 ≈ 4 MB per class, order 3 ≈ 133 MB per class, order 4 ≈ 4.1 GB per class (fits on 80–192 GB GPUs for a few classes). The pass then becomes a pure cuBLASLt/CUTLASS GEMM followed by a fused min/exp/top-k epilogue.
- **Local searches** (order ≥ 4) give each particle a different orientation subset (`selectOrientationsWithNonZeroPriorProbability`). Batch particles **sorted by prior direction**, use the union of their caps as the shared O dimension (a modest wasted-work factor), and generate projection tiles on the fly into shared memory, consumed in-kernel by `mma`.
- **Fine pass.** The current jobs have only ≤7 translations (`D2F_CHUNK_REF3D`, `cuda_settings.h:108`), which is too thin for MMA tiles. Regroup significant samples into (orientation-block × all oversampled translations × particles-with-the-same-block) tiles. Expected tensor-core utilisation is lower than in the coarse pass.

## 5. Batching architecture

- Replace `accDoExpectationOneParticle` per particle with `accDoExpectationParticleBatch(B)`: build `Y` for B particles, then run one coarse GEMM, one epilogue (min-diff2 / exp / sort / adaptive_fraction threshold), one fine tiled MMA, and one wavg GEMM + BP for the batch.
- This also amortises the ~20–25 launches, ~15–20 memcpys and ~15–20 stream syncs per particle (inventory: subagent report, `acc_ml_optimiser_impl.h` call sites) across B particles. See [[T1-Kernel-Specialization-JIT-Fusion]].
- Host threads keep doing metadata, while one stream per batch replaces per-thread per-class streams.
- MPI distribution (`ml_optimiser_mpi.cpp`) is unchanged. Followers request `JOB_NIMG` ≥ B (`--pool` already exists as a knob).

## 6. Per-iteration precision schedule

| iteration regime | coarse pass | fine pass | wavg/BP |
|---|---|---|---|
| initial / order 2–3 global, low res | FP16 GEMM + certified margin (BF16 acceptable) | FP16 | FP16 inputs, FP32 accumulate |
| local order 4–5, mid res | FP16 + certified margin | split-FP16 or 3×TF32 (≈FP32) | FP32 accumulate |
| final iteration(s), `do_use_all_data` at full box | FP16 + certified margin | FP32 (current kernels) or 3×TF32 | FP32 |

Switch on the existing schedule signals (`healpix_order`, `current_size`, `has_converged`/final iteration) so that the last iteration is bit-comparable in spirit to today's.

## 7. Expected impact

- Coarse pass: tensor-core FP16 dense peak is ~15× the FP32 CUDA-core peak on H100/B200, there is projection amortisation over B, and the per-particle launch/sync overhead disappears. Assuming the current coarse kernel reaches 20–40% of FP32 peak (to be confirmed with Nsight Compute), a **10–30× speedup of the coarse diff2 stage** is plausible. That stage dominates 3D classification and global auto-refine iterations.
- Fine pass: **3–6×** with ≈FP32-accuracy emulation, and more in early iterations when FP16 is used.
- wavg: **2–4×** combined with the warp-reduction fix in [[T1-Backprojector-Atomic-Scatter]].

## 8. Risks and validation

- The CC-score mode (`do_firstiter_cc`, `do_always_cc`; `diff2.cuh:340,463`) needs a separate normalisation path, which is simple: the cross term over sqrt(A).
- 2D classification and DATA3D (subtomogram) variants follow the same algebra with different N and O dimensions.
- Validation:
  1. Per-particle diff2 differences between the FP32 kernel and the new path stay below the certified bound on a real dataset (EMPIAR-10204 / 10338).
  2. The significant-sample sets are identical.
  3. Final gold-standard FSC, B-factor and rotational/translational accuracy match within run-to-run noise.

## Related
[[T1-Kernel-Specialization-JIT-Fusion]] · [[T1-Particle-Compression-Subspace-and-Quantization]] · [[03-Speedup-Synthesis-10x]] · [[T1-Diff2-Kernel-Memory-Layout]] · [[T1-Mixed-Precision-Feasibility]] · [[00-MOC-RELION-CUDA-Optimization]]
