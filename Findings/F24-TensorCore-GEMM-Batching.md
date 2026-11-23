---
tags: [relion, finding]
code: F24
status: OPEN
wp: [A1, A2, A3, A4, A5, A6, A7]
---
# F24 — Tensor-core GEMM form of diff2/wavg with particle batching

## Summary
Expanding the squared difference, whitening and putting the CTF on the particle side turns the dominant diff2 term into a dense complex GEMM shared by a batch of particles, and wavg into a GEMM as well. FP16 inputs with FP32 accumulation are safe for the coarse pass if the significance threshold carries a margin chosen by experiment M2; the deterministic margin is ≈√N times the RMS error, and only the 4M complex product is allowed. After K1 the per-particle coarse kernel is at its FMA/shared-memory floor, so further gains need batching and tensor cores. Implementation is cluster A (A1–A7), on Ada via `mma.sync`/cuBLASLt.

## Evidence
Code at afdd816:
- Coarse kernel `cuda_kernel_diff2_coarse` (`diff2.cuh:23`): tex3D projection on the fly (`98-128`), `sincosf` phase shift (`cuda_device_utils.cuh:110`), FP32 accumulate (`178-180`), global atomics (`188`). Fine kernel `diff2.cuh:192` with ≤7 translations per job (`D2F_CHUNK_REF3D`, `cuda_settings.h:108`).
- One particle per host thread (`cuda_ml_optimiser.cu:284`); no cross-particle batching.
- The GPU path divides the particle by the CTF (`acc_ml_optimiser_impl.h:1252-1268`, `/= ctf` at `1260`) and uses `corr_img = Minvsigma2·ctf²·scale²` (`acc_helper_functions_impl.h:164-196`). X/ctf near CTF zeros has a huge dynamic range; this must go before any precision reduction.

Measured context:
- L3 kernel share before K1/K2: `diff2_coarse` 45 %, BP 25 %, wavg 13 %, memcpy 11 %, `diff2_fine` 6 %.
- Real problem sizes at G3 (beta-gal, box 256): 36 864 orientations, 21 translations, 1860 pixels per coarse image.
- After K1 (register-tiled coarse kernel), G3 reaches 34 % of FP32 peak and is FMA/shared-memory bound. ncu at base clock: SM 58.6 %, L1/TEX 44.9 %, L2 22.6 %, DRAM 0.5 %.
- K3 (FP16 projection library, no margin) flipped 1 of 1000 particles by ≈180° in a global order-3 search; FP32 library: kernel 1.13×, no end-to-end gain. See [[F26-Particle-Compression]].

## Proposed change / implementation
Reformulation for particle b, translation t, orientation o (w_k = 1/σ²_k, CTF c_bk, phase s_tk):

```
diff2(b,t,o) = ½‖X_b‖²_w                         (per particle; cancels in the posterior)
             + ½ Σ_k w_k c_bk² |P_ok|²            (A[b,o]: real GEMM [B×N]·[N×O])
             − Re Σ_k (w_k c_bk s_tk X_bk)·conj(P_ok)   (C[(b,t),o]: complex GEMM [B·T×N]·[N×O])
```
- Y = w·c·s·X is built once per particle per iteration, well conditioned (no division by the CTF). In global searches one projection tile serves all B particles.
- wavg: Σ_t w(o,t)·s_tk·X_k = X_k·Ŵ_o(k) — a GEMM [O×T]·[T×N] with the phase matrix.

Precision:
- RMS rounding error of the cross term ≈ u·√2·√E_s (FP16 u = 2⁻¹¹); the certified per-entry bound is (2u + u² + γ_K)·Σ_k|Y_k||P_k| ≤ (…)·‖Y_b‖‖P_b‖, ≈1.6·√N times the RMS (model: ≈1.5–3 nats at order-3 coarse, ≈8–16 nats at order-5 local). γ_K ≈ 2K·u₃₂ if tensor-core accumulation truncates; shell blocking keeps K small.
- 4M complex products only: the 3M method adds input-rounding error in the (a+b)(c+d) sums, and no bound for it has been derived. The norm term A must be exact (no radial-shell approximation) or carry its own margin.
- Margin policy from M2: statistical k·σ_tile or the deterministic bound. Inflating the threshold by ~2× the deterministic margin at local orders would multiply fine-pass samples, so the cheaper policy that preserves the significant set wins. Audit discarded mass at L2.
- Schedule: FP16 + margin for coarse passes; split-FP16 or 3×TF32 (≈FP32) for the fine pass; FP32 kernels in the final iteration.

Hardware portability: query compute capability and memory budget at run time, and select a tested kernel family per architecture (e.g. Ada sm_89 `mma.sync`/cuBLASLt; other architectures require their own supported MMA path and validation). Specialization keys should include device architecture, box/image shape, precision, batch/tile dimensions, and mode. See [[F25-Specialization-Fusion-Graphs]]. Avoid assuming one tuned tile or precision policy is optimal on all systems.

Ada (sm_89, 8 GB) constraints: `mma.sync`/cuBLASLt/CUTLASS sm_80–89, no wgmma/TMA/clusters. A precomputed FP16 projection library fits only for orders 2–3 (model at box 360: ≈4 MB and ≈133 MB per class); local orders need on-the-fly projection tiles in shared memory.

Work packages (each behind a flag, sequential, one owner):
- **A1** CTF on the particle side and expanded-square diff2 in the existing kernels (FP32).
- **A2** batched driver `accDoExpectationParticleBatch(B)` with a GPU-resident whitened FT cache (from Q6, [[F16-Particle-FT-Cache]]); needs Q5/Q5b.
- **A3** global coarse GEMM over an FP16 projection library, fused epilogue (min, exp, histogram-select with the M2 margin), radius-sorted shell-blocked K.
- **A4** local coarse with on-the-fly tiles; batches sorted by prior pose (union-of-caps O dimension).
- **A5** fine pass as MMA tiles, split precision, per-iteration precision schedule.
- **A6** wavg GEMM fused with backprojection; orientation-binned BP if M5 says go ([[F29-Orientation-Binned-Backprojection]]).
- **A7** shape-specialised variants and CUDA Graphs ([[F25-Specialization-Fusion-Graphs]]).

## Expected impact
Model estimates (unmeasured targets): coarse 8–25× global and 5–15× local, fine 3–6×, wavg 2–4×. The test GPU's tensor:FP32 ratio is lower than datacenter GPUs, so report % of measured peak alongside speedups. On the beta-gal benchmark the particle loop is 78 s of 137 s, so end-to-end gains are bounded by the fixed per-iteration overhead ([[F27-GPU-M-Step]]).

## Gate / tests
- **M2** (precision margins, M0 harness): reformulated diff2 in FP16/BF16/TF32 vs FP64 on 300 particles at G2/G3/L4/L5; error vs the √E_s prediction; deterministic/RMS ratio; Jaccard and discarded mass with margins k·σ_tile (k = 0, 2, 4, 6) vs the deterministic bound; extra fine samples. **Go:** a margin with Jaccard ≥ 0.999, discarded-mass increase ≤ 1e-4 and ≤ 20 % extra fine samples.
- Per WP: L1 ms/particle and deviation vs FP32 on captured inputs; L2 per-stage timers, poses, pmax, significant sets within the pad-1 thresholds; L3 acceptance rule at milestones.

## Links
[[02-Roadmap]] · [[03-Results]] · [[F25-Specialization-Fusion-Graphs]] · [[F26-Particle-Compression]] · [[F16-Particle-FT-Cache]] · [[F08-Stream-Syncs]] · [[F20-Branch-and-Bound]] · [[F29-Orientation-Binned-Backprojection]] · [[F01-BP-Wavg-Atomics]]
