---
tags: [relion, cuda, optimization, synthesis, roadmap]
status: proposed
impact: very-high
risk: medium
files: []
---
# 03 — Synthesis: Feasibility of the Three User Strategies and a Path to 10×

> [!warning] Revision round 6 (2026-11-21)
> **Numbers superseded by [[06-Revised-Roadmap-and-Work-Packages]] §1.** The algorithmic ×1.5–2.5 factor is withdrawn because Tier 3 is unproven. The revised totals are 3.6–3.8× (conservative) to 9.7–11.5× (optimistic).


> Scope: the three user-requested strategies (kernel specialization/fusion, batching + FP16, particle compression), each with a per-iteration policy, combined with the vault's existing Tier-1/2/3 findings. **Nothing here was built or run.** Every speedup is a model estimate. The time breakdown below is an *assumption* to be replaced by an `nsys` + `ncu` profile of a reference run (EMPIAR-10204 auto-refine and a K=4 Class3D, on one H100/B200).

## 1. Verdict per strategy

| strategy | feasible? | where it pays | estimated stage speedup | effort | risk | note |
|---|---|---|---|---|---|---|
| **A. Batching + tensor-core GEMM (FP16 in / FP32 acc), per-iteration precision schedule** | **Yes.** Corrects the old "not a GEMM / FP16 unsafe" verdict | Coarse pass (dominant in Class3D and global auto-refine); wavg; fine pass via split-FP16/3×TF32 | coarse 10–30×, fine 3–6×, wavg 2–4× | High (new batched E-step driver + CUTLASS kernels) | Medium: certified error margin makes coarse selection provably safe | [[T1-TensorCore-GEMM-Diff2-Batched-Particles]] |
| **B. Kernel specialization / JIT / fusion / graphs / arch-native** | Yes, low risk | Launch- and sync-bound small boxes; significance epilogue; wavg+BP | weights/sync stage 3–5×; +15–30% on current kernels; enables A on Hopper (`sm_90a` wgmma) | Medium | Low | [[T1-Kernel-Specialization-JIT-Fusion]] |
| **C1. Real-space-support (Shannon) box** | Yes, exact up to the mask/delocalisation | All per-pixel E-step work | 1.5–3× early/mid, ~1–1.5× late | Medium (σ² re-estimation on cropped grid) | Low-Medium | [[T1-Particle-Compression-Subspace-and-Quantization]] |
| **C2. PCA / eigen-image subspace (coarse only)** | Plausible; **gated on one offline experiment** (singular spectrum of whitened projections) | Coarse pass at orders 4–5 | 2–5× (unmeasured) | Medium | Medium (statistical, not certifiable, guard: fine pass exact) | same |
| **C3. Polar/steerable ψ-FFT (coarse only)** | Yes | Global searches: Class3D, early auto-refine | up to ÷n_ψ (24–96) in FLOPs, realistic 5–20× | Medium-High | Low-Medium (coarse ranking only) | same |
| **C4. INT8/FP16 whitened Fourier cache, GPU-resident** | Yes (extends #16) | Removes per-iteration I/O, FFT, CTF build, H2D | CPU-prep/IO stage 5–10× | Medium | Low (0.02% SNR loss for INT8) | same |
| FP8/FP4 compute | **No** for likelihoods (error ≥1 log unit) | — | — | — | High | GEMM note §3 |

## 2. Recommended per-iteration operating modes

| regime | coarse pass | fine pass | storage | box |
|---|---|---|---|---|
| iterations at order 2–3 global / any Class3D iteration | polar ψ-FFT + FP16 tensor-core GEMM, batched B=16–64, certified margin | FP16 GEMM tiles | 4–6-bit or INT8, GPU-resident | Shannon box |
| local, order 4–5 | FP16 GEMM on local subspace (C2) or full coarse grid, prior-sorted batches | split-FP16 / 3×TF32 | INT8 | Shannon box with delocalisation margin |
| final iteration(s) | FP16 + certified margin | **FP32** (today's kernels or 3×TF32) | FP32 from original stacks | full box |

The mode is chosen once per iteration in `updateImageSizeAndResolutionPointers()` / `updateAngularSampling()`, which is also where the JIT/AOT variant set is selected.

## 3. Amdahl model toward 10×

**Assumed baseline E-step + M-step wall-time shares** (typical GPU auto-refine; to be replaced by profiling): coarse diff2 25%, fine diff2 25%, weights/sort/syncs 10%, wavg + BP 20%, CPU prep / FFT / I/O / H2D 10%, M-step + MPI 10%.

| stage | conservative | optimistic | which strategies |
|---|---|---|---|
| coarse diff2 | 10× | 30× | A + C3 + C1 (+C2) + B |
| fine diff2 | 3× | 6× | A (split precision) + B + C1 |
| weights / sync | 3× | 5× | B (fused epilogue, graphs) + batching |
| wavg + BP | 2× | 4× | A (wavg GEMM) + B (fusion) + #1 warp-reduce |
| CPU prep / I/O | 5× | 10× | C4 + #16 |
| M-step + MPI | 2× | 4× | GPU reconstruct (new: `BackProjector::reconstruct` is CPU-only, `backprojector.cpp:1382`, 10 gridding iters, `ml_optimiser.cpp:574`) + #13a + #3 async allreduce |
| **compute-only total** | **3.2×** | **6.5×** | |
| × algorithmic factor 1.5 (fewer iterations / pruned fine work: #5, #20, #21, #4/18) | 4.8× | 9.7× | |
| × algorithmic factor 2.5 | 8.0× | **16.1×** | |

(Computed by `_cost_model.py` (vault root).)

**Conclusions:**
1. **The three user strategies alone plausibly give ~3–6.5× end-to-end.** They are not enough for 10× on their own.
2. After they are applied, the **fine pass (~27% of new time) and wavg+BP (~32%) dominate**, plus the M-step (~16%). The 10× target therefore depends on reducing *how much* fine and wavg work exists. That means the vault's certified algorithmic items: #4/18 certified pruning, #20 branch-and-bound, #5/#21 fewer iterations. It also needs a **GPU M-step**, a new item: the CPU gridding reconstruction becomes a serial bottleneck once the E-step is 5× faster, especially at 400–600 px boxes.
3. **3D classification is the most favourable workload.** Its global search every iteration × K classes is dominated by the coarse pass, where A+C3 stack multiplicatively. A >10× gain there is plausible from the three user strategies alone. Auto-refine late iterations are the least favourable.

## 3b. Addendum: subset warm-start (strategy D)

[[T2-Subset-Warm-Start-Growing-Particle-Set]] is modelled as an E-step gain of ×1.5 on top of A+C3, or ×2 on today's kernels. On its own it supplies the "algorithmic ×1.5" row above. Stacked with the Tier-3 certified items (#20 is in any case required for cheap newcomer catch-up), the ×2.5 row becomes plausible.

## 4. Suggested build order (each step independently shippable and validatable)

1. **Profile first:** `nsys` timeline + `ncu` on diff2_coarse/fine, wavg and BP for one auto-refine and one Class3D. Replace the assumed shares above.
2. **Offline numerical spikes** (NumPy/CuPy, no RELION changes):
   - (a) FP16 vs FP32 diff2 differences on real particles in the reformulated algebra;
   - (b) the singular spectrum of whitened projection libraries (decides C2);
   - (c) polar-resampling ranking agreement (C3).
3. **B-lite:** arch-native builds (`sm_90a`/`sm_100a`), bucketed AOT shape variants, fused significance epilogue, CUDA Graphs. Low risk, immediate gain, and the prerequisite plumbing.
4. **C4 + #16:** GPU-resident INT8/FP16 whitened Fourier cache, which removes per-particle host work so that batching becomes possible.
5. **A:** batched E-step driver, coarse GEMM with FP16 projection library (global) or on-the-fly tiles (local), certified margin.
6. **C3** polar ψ-FFT for global searches; **C1** Shannon box.
7. **A (fine pass + wavg GEMM)** with split-precision schedule; fused wavg+BP.
8. **GPU M-step** (gridding reconstruction in cuFFT) + async allreduce (#3).
9. Tier-3 certified algorithmic items ([[02-Tier3-Design-Doc]]).

## 5. Validation protocol (applies to every step)
- Per-particle check: the significant-sample set and the max-posterior pose agree with the FP32 baseline; the diff2 differences stay within the certified bound.
- Gold-standard FSC curve, final resolution, B-factor, and angular/translational accuracy match within run-to-run variation (3 seeds) on two EMPIAR datasets: one large symmetric, one small asymmetric with high defocus spread.
- Class3D: class-assignment agreement (adjusted Rand index) vs baseline.
- The final iteration must run in the FP32 / uncompressed mode, so published maps are produced on the validated numerical path.

## Related
[[00-MOC-RELION-CUDA-Optimization]] · [[99-Implementation-Roadmap]] · [[T1-TensorCore-GEMM-Diff2-Batched-Particles]] · [[T1-Kernel-Specialization-JIT-Fusion]] · [[T1-Particle-Compression-Subspace-and-Quantization]]
