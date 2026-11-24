---
tags: [relion, finding]
code: F24
status: OPEN
wp: [A1, A2, A3, A4, A5, A6, A7]
---
# F24 — Tensor-core GEMM form of diff2/wavg with particle batching

## Summary
Expanding the squared difference, whitening and putting the CTF on the particle side turns the dominant diff2 term into a dense complex GEMM shared by a batch of particles, and wavg into a GEMM as well. FP16 inputs with FP32 accumulation are candidates for the coarse pass; enable them only if experiment M2 validates the significance margin; the deterministic margin is ≈√N times the RMS error, and only the 4M complex product is allowed. After K1 the per-particle coarse kernel is at its FMA/shared-memory floor, so further gains need batching and tensor cores. Implementation is cluster A (A1–A7), on Ada via `mma.sync`/cuBLASLt.

## Evidence
Code at afdd816:
- Coarse kernel `cuda_kernel_diff2_coarse` (`diff2.cuh:23`): tex3D projection on the fly (`98-128`), `sincosf` phase shift (`cuda_device_utils.cuh:110`), FP32 accumulate (`178-180`), global atomics (`188`). Fine kernel `diff2.cuh:192` with ≤7 translations per job (`D2F_CHUNK_REF3D`, `cuda_settings.h:108`).
- One particle per host thread (`cuda_ml_optimiser.cu:284`); no cross-particle batching.
- The GPU path divides the particle by the CTF (`acc_ml_optimiser_impl.h:1252-1268`, `/= ctf` at `1260`) and uses `corr_img = Minvsigma2·ctf²·scale²` (`acc_helper_functions_impl.h:164-196`). X/ctf near CTF zeros has a huge dynamic range; this must go before any precision reduction.

Measured context:
- L3 kernel share before K1/K2: `diff2_coarse` 45 %, BP 25 %, wavg 13 %, memcpy 11 %, `diff2_fine` 6 %.
- Real problem sizes at G3 (beta-gal, box 256): 36 864 orientations, 21 translations, 1860 pixels per coarse image.
- After K1 (register-tiled coarse kernel), G3 reaches 34 % of FP32 peak and is FMA/shared-memory bound. ncu at base clock: SM 58.6 %, L1/TEX 44.9 %, L2 22.6 %, DRAM 0.5 %.
- K3 (FP16 projection library, no margin) flipped 1 of 1000 particles by ≈180° in a global order-3 search; FP32 library: kernel 1.13×, no end-to-end gain. See [[SRC-F26-Particle-Compression|F26-Particle-Compression]].

## Proposed change / implementation
Reformulation for particle b, translation t, orientation o (w_k = 1/σ²_k, CTF c_bk, phase s_tk):

```
diff2(b,t,o) = ½‖X_b‖²_w                         (per particle; cancels in the posterior)
             + ½ Σ_k w_k c_bk² |P_ok|²            (A[b,o]: real GEMM [B×N]·[N×O])
             − Re Σ_k (w_k c_bk s_tk X_bk)·conj(P_ok)   (C[(b,t),o]: complex GEMM [B·T×N]·[N×O])
```
- Y = w·c·s·X is built once per particle per iteration, well conditioned (no division by the CTF). In global searches one projection tile can serve B particles only when their reference, ordered Euler grid, projector geometry and transforms match. `opt/int2:src/acc/acc_ml_optimiser_impl.h:1063–1153` builds particle-specific plans when needed, including anisotropic magnification, scale, body and tomography transforms. Equal extents alone do not make a projection library shareable.
- wavg: Σ_t w(o,t)·s_tk·X_k = X_k·Ŵ_o(k) — a GEMM [O×T]·[T×N] with the phase matrix.

Precision:
- RMS rounding error of the cross term ≈ u·√2·√E_s (FP16 u = 2⁻¹¹); the certified per-entry bound is (2u + u² + γ_K)·Σ_k|Y_k||P_k| ≤ (…)·‖Y_b‖‖P_b‖, ≈1.6·√N times the RMS (model: ≈1.5–3 nats at order-3 coarse, ≈8–16 nats at order-5 local). γ_K ≈ 2K·u₃₂ if tensor-core accumulation truncates; shell blocking keeps K small.
- 4M complex products only: the 3M method adds input-rounding error in the (a+b)(c+d) sums, and no bound for it has been derived. The norm term A must be exact (no radial-shell approximation) or carry its own margin.
- Margin policy from M2: statistical k·σ_tile or the deterministic bound. Inflating the threshold by ~2× the deterministic margin at local orders would multiply fine-pass samples, so the cheaper policy that preserves the significant set wins. Audit discarded mass at L2.
- Schedule: FP16 + margin for coarse passes; split-FP16 or 3×TF32 (≈FP32) for the fine pass; FP32 kernels in the final iteration.

### Hardware and active-shape design

- **Architecture-native code; device-specific tuning.** Start with Ada `sm_89` and a portable FP32 fallback. Benchmark cuBLASLt for packed GEMMs and native `mma.sync` where projection/epilogue fusion merits a custom kernel. Use the same FP32 numerical reference and do not select lower precision based on GPU capability alone. Tile, packing, batch size, split-K and workspace are tuning choices based on device resources and actual GEMM dimensions. Library heuristic selection/reuse is not a reason to compile RELION again. Test other SM targets before promoting their tuned paths; do not require a new dependency for the first slice.
- **Restrict compute shapes, not scientific shapes.** Bucket packed K, batch and output tiles per hardware, using zero-filled pixel tails and masking out padded hypotheses. A1–A7 use exactly the input box, Fourier cutoffs, and samples chosen by baseline RELION; no extraction changes or rounding of the active window. Keep the generic path when padding costs more than it saves.
- **Shape is stage-specific.** Derive physical Fourier extent and valid K from the actual pass/optics group, not the extraction box or iteration number. O and T, `B·T`, layout and tails affect GEMM selection independently. Keep geometry/runtime fallback available in the first implementation; no requirement to template all combinations. Revisit dispatch after RELION updates active windows. The same shape may return; reuse code/plan, not stale reference or phase data. [[SRC-F25-Specialization-Fusion-Graphs|F25-Specialization-Fusion-Graphs]] defines the AOT-first policy and its evidence.
- **Global library vs streamed tiles is a capacity-and-reuse decision.** Budget from actual packed O × K × bytes per complex entry plus norm storage, alignment, projector, workspace, accumulators, backprojector and other live allocations (including other followers on the same GPU). Measure library construction and reuse over each valid reference/grid generation. Do not assume an angular order alone decides whether a library fits or pays. Local/non-shared grids and over-budget global cases use on-the-fly/streamed tiles or the generic path. Ada uses the supported `mma.sync`/cuBLASLt path; Hopper/Blackwell instructions are not part of the Ada implementation.

Work packages (each behind a flag, sequential, one owner):
- **A1** CTF on the particle side and expanded-square diff2 in the existing kernels (FP32), retaining the original path for same-input comparison. Define shape/precision dispatch metadata, without code generation.
- **A2** batched driver `accDoExpectationParticleBatch(B)` with a GPU-resident whitened FT cache (from Q6, [[SRC-F16-Particle-FT-Cache|F16-Particle-FT-Cache]]); needs Q5/Q5b; instrument actual workloads and memory headroom.
- **A3** global coarse GEMM over an FP16 projection library, fused epilogue (min, exp, histogram-select with the M2 margin), radius-sorted shell-blocked K.
- **A4** local coarse with on-the-fly tiles; batches sorted by prior pose (union-of-caps O dimension).
- **A5** fine pass as MMA tiles, split precision, per-iteration precision schedule.
- **A6** wavg GEMM fused with backprojection; orientation-binned BP if M5 says go ([[SRC-F29-Orientation-Binned-Backprojection|F29-Orientation-Binned-Backprojection]]).
- **A7** measured hot-shape AOT variants, optional amortized JIT experiment, and independently gated CUDA Graphs ([[SRC-F25-Specialization-Fusion-Graphs|F25-Specialization-Fusion-Graphs]]).

## A1 coarse tracer outcome

`wp/A1-fp32` (`89060e49`, based on `opt/int2`) adds opt-in `RELION_A1_FP32=1` for supported CUDA FP32 non-CC 2D-particle/3D-reference coarse calls. It preserves the strict host CTF cutoff and absolute score offsets. It passed in-process same-input comparison with K1 direct, and both G3/L5 L2 gates, but was slower; retain it as an opt-in numerical reference only. The comparison is live, not integrated offline L1. No promotion for untested zero-oversampling, near-tie/multi-class, or wider mode coverage. See [[SRC-03-Results|03-Results]] and I23 in [[SRC-04-Backlog|04-Backlog]].

## Expected impact
Model estimates (unmeasured targets): coarse 8–25× global and 5–15× local, fine 3–6×, wavg 2–4×. The test GPU's tensor:FP32 ratio is lower than datacenter GPUs, so report % of measured peak alongside speedups. On the beta-gal benchmark the particle loop is 78 s of 137 s, so end-to-end gains are bounded by the fixed per-iteration overhead ([[SRC-F27-GPU-M-Step|F27-GPU-M-Step]]).

## Gate / tests
- A1: first establish FP32 equivalence on L1 and L2, including CTF-zero, tiny/signed CTF, scale branches and absolute score offsets where used downstream; the initial L1 replay is a legacy-template fixture, so extend/qualify it against the integrated coarse path before claiming same-path equivalence; the algebraic gate is independent of MMA/JIT. A3+ compare against generic/FP32 using each supported hardware and representative stage shapes, including tails and fallback. Include packing, library build, workspace, plan selection and cold-start costs in comparisons; judge M2 on downstream significance decisions, not just pointwise error.
- **M2** (precision margins, M0 harness): reformulated diff2 in FP16/BF16/TF32 vs FP64 on 300 particles at G2/G3/L4/L5; error vs the √E_s prediction; deterministic/RMS ratio; Jaccard and discarded mass with margins k·σ_tile (k = 0, 2, 4, 6) vs the deterministic bound; extra fine samples. **Go:** a margin with Jaccard ≥ 0.999, discarded-mass increase ≤ 1e-4 and ≤ 20 % extra fine samples.
- Per WP: L1 ms/particle and deviation vs FP32 on captured inputs; L2 per-stage timers, poses, pmax, significant sets within the pad-1 thresholds; L3 acceptance rule at milestones.

## Links
[[SRC-02-Roadmap|02-Roadmap]] · [[SRC-03-Results|03-Results]] · [[SRC-F25-Specialization-Fusion-Graphs|F25-Specialization-Fusion-Graphs]] · [[SRC-F26-Particle-Compression|F26-Particle-Compression]] · [[SRC-F16-Particle-FT-Cache|F16-Particle-FT-Cache]] · [[SRC-F08-Stream-Syncs|F08-Stream-Syncs]] · [[SRC-F20-Branch-and-Bound|F20-Branch-and-Bound]] · [[SRC-F29-Orientation-Binned-Backprojection|F29-Orientation-Binned-Backprojection]] · [[SRC-F01-BP-Wavg-Atomics|F01-BP-Wavg-Atomics]]
