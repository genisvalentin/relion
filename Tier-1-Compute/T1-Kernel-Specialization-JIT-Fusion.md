---
tags: [relion, cuda, optimization, tier-1, jit, nvrtc, kernel-fusion, cuda-graphs]
status: proposed
impact: medium-high
risk: low-medium
files: [src/acc/cuda/cuda_kernels/diff2.cuh, src/acc/cuda/cuda_kernels/wavg.cuh, src/acc/cuda/cuda_kernels/BP.cuh, src/acc/cuda/cuda_settings.h, src/acc/acc_projectorkernel_impl.h, src/acc/acc_projector_impl.h, src/acc/acc_ml_optimiser_impl.h, CMakeLists.txt, cmake/BuildTypes.cmake]
---
# T1: Kernel Specialization (Hardware and Box Size), JIT, and Multi-Kernel Fusion

> [!warning] Revision round 6 (2026-11-21)
> This is the enabling layer for #24:
> - S1 → A3, S2 → A6, S3/S4 → A7.
> - The S5 Hopper/Blackwell slice is untestable on the Ada test GPU; the Ada slice is work package Q1.


> Answers the user idea *"compile multiple CUDA kernels together, probably to match the specific hardware and box size"*. Static analysis only. Kernel inventory by the `cuda` subagent (deepseek-v4-pro), spot-checked.

## 1. Current state (verified)

- **Templates exist, but only for structural flags and tile sizes.** The template parameters are:
  - `diff2_coarse<REF3D, DATA3D, block_sz, eulers_per_block, prefetch_fraction>` (`diff2.cuh:23`)
  - `diff2_fine<REF3D, DATA3D, block_sz, chunk_sz>` (`diff2.cuh:192`)
  - `wavg<REFCTF, REF3D, DATA3D, block_sz>` (`wavg.cuh:13`)
  - `backproject3D<DATA3D, CTF_PREMULTIPLIED>` (`BP.cuh:174`)
  
  Tile sizes are `#define`s tuned years ago (`cuda_settings.h:92-141`, e.g. `D2C_BLOCK_SIZE_REF3D 128`, `D2C_EULERS_PER_BLOCK_REF3D 16`).
- **Every problem dimension is a runtime argument.** This covers `image_size`, `imgX/imgY/imgZ`, `maxR`, `mdlX/mdlXY/mdlInitY`, `padding_factor` (all inside the by-value `AccProjectorKernel`, `acc_projectorkernel_impl.h:15-31`), plus `translation_num`, `orientation_num` and `current_size`. The hot inner loops therefore do runtime `%`/`/` index math per pixel (`x = pixel % imgX; y = floorfracf(pixel, imgX)`, `diff2.cuh:73-82,156-166`; `wavg.cuh:59-66`) and use runtime trip counts.
- **No NVRTC, no CUDA Graphs, no persistent kernels** (grep over `src/` for `nvrtc|cudaGraph|StreamBeginCapture` is empty).
- **Arch flags.** The fallback is `CMAKE_CUDA_ARCHITECTURES 50` or `75` unless `CUDA_ARCH` is given (`CMakeLists.txt:188-202`). Release flags are `--default-stream per-thread` with **no** `-use_fast_math`/`-ftz`; those appear only in comments (`cmake/BuildTypes.cmake:106-131`). No `sm_90a`/`sm_100a` targets, so `wgmma`/TMA and Blackwell `tcgen05` are unreachable.
- **Launch granularity.** One particle produces ~20–25 kernel launches, ~15–20 memcpys, ~15–20 `cudaStreamSynchronize` calls and 2 cuFFTs at K=1, and launches/syncs scale with K classes. The convert-to-weights stage alone chains `getMaxOnDevice → exponentiate → filterGreaterZero → sort → scan → argmax → arrayOverThreshold`, with host round trips in between (`acc_ml_optimiser_impl.h:1893-2440`).
- **Textures** are on by default, with `cudaFilterModeLinear` (`acc_projector_impl.h:96`). Hardware trilinear filtering uses **9-bit fixed-point interpolation weights**. RELION therefore *already* tolerates ~2⁻⁸ relative interpolation-weight quantization inside every projection. This precedent matters for [[T1-TensorCore-GEMM-Diff2-Batched-Particles]].

## 2. Opportunities, ranked

### S1 — Fused "coarse-pass megakernel" plus significance epilogue (highest value)
Fuse these steps into one kernel per particle batch:
1. projection tile generation, or a read from the FP16 projection library;
2. the diff2 GEMM;
3. a per-particle running min;
4. exp / weight sum;
5. the adaptive_fraction threshold.

**Thresholding without a full sort.** Use a two-pass histogram select: bucket weights by `diff2 − min` in fixed log-spaced bins, then choose the bin cut where the cumulative mass reaches 0.999. This is exact up to bin granularity; add a conservative extra bin. It removes ~7 kernels, the sort, and ≥3 host syncs per particle per class. On CUTLASS 3.x this is a GEMM with a **custom epilogue visitor** (EVT), which is standard on Hopper/Blackwell.

Expected gain: the weights/sync stage drops from ~10% of E-step time to ~2–3%, and latency per particle collapses. This matters most at small boxes, where RELION is launch-bound.

### S2 — Fine pass + weights + wavg + backprojection fusion
wavg re-reads the same `Fimg`/CTF/weights/eulers that backprojection re-reads (`wavg.cuh:13`, `BP.cuh:174`). A fused kernel keeps the per-orientation weighted image in shared memory and scatters directly into the backprojector, using the warp-aggregated atomics of [[T1-Backprojector-Atomic-Scatter]]. It also removes the `wdiff2s` D2H and the class-stream syncs at `acc_ml_optimiser_impl.h:3441-3454`.

Expected gain: 10–20% of storeWeightedSums alone; 2–4× when combined with the GEMM form of wavg.

### S3 — Shape-specialized variants: JIT (NVRTC) or an AOT bucket table
- **What to bake in as `constexpr`:** `imgX`, `imgY`, `image_size` (padded to a multiple of the tile), `maxR`, `translation_num` (padded to an MMA-friendly multiple of 8/16), `padding_factor`, CTF/CC/REF3D mode, precision mode (FP16 / split-FP16 / FP32), and the target SM.
- **Effects:**
  - `%`/`/` become multiply-shift;
  - pixel and translation loops fully unroll;
  - projector offsets become immediates;
  - register allocation is sized exactly, which raises occupancy;
  - MMA tile shapes can be chosen per shape, the biggest effect once diff2 is a GEMM.
- **Feasibility:** `current_size` and `coarse_size` take only a handful of even values per run (they change once per iteration), so the number of distinct variants per run is ~10–30. Two delivery options:
  - **(a) NVRTC at iteration start** (~0.2–1 s compile per variant, cached on disk keyed by `(sm, shape, mode)` hash) — trivial against minutes per iteration.
  - **(b) AOT:** instantiate a bucketed table (pad sizes to multiples of 16 px) and pick the nearest bucket at run time, with no new runtime dependency.
  
  NVRTC is part of the CUDA toolkit, so it is not a third-party dependency. Option (b) is the conservative first step.
- **Expected gain:** 15–30% on the current CUDA-core kernels (index math and unrolling). With the tensor-core GEMM path, shape-specialised tiling is what keeps utilisation >50% across the very different shapes per iteration (K=226 at order 2 vs K=13 585 at order 5; see the cost table in the GEMM note).

### S4 — CUDA Graphs for the per-batch sequence
Once batching exists, the per-batch sequence is identical within an iteration. Capture it once per (iteration, shape) and replay it. This removes CPU launch overhead (~5 µs/launch × ~25 per particle today) and lets the driver overlap it. Expected gain: 5–15% wall-clock at small and medium boxes; it also frees host threads for I/O and CTF work. It is low risk, but requires the blocking `cudaStreamSynchronize` calls to become events ([[T1-Stream-Sync-Bottlenecks]]).

### S5 — Arch-native builds
- Build `sm_90a` (Hopper `wgmma`, TMA, thread-block clusters with distributed shared memory) and `sm_100a`/`sm_120` (Blackwell tensor cores; FP8/FP6/FP4 are not usable for likelihoods, see the precision table).
- Enable `-ftz=true` and `__sincosf` on the phase-generation code only, per kernel, inside the specialised variants.
- **Hopper/Blackwell clusters + DSMEM** let several CTAs share one projection tile among particles in a batch without a global-memory round trip. This is the natural home for local-search batching, where the projection tile is generated on the fly.
- Expected gain: 5–10% alone, but this is an **enabling** requirement for S1/S3 and for the GEMM note: without `sm_90a`, Hopper tensor cores run at roughly half throughput via legacy `mma.sync`.

## 3. Per-iteration use
Variants are keyed on `(healpix_order, coarse_size, current_size, precision mode)`, which are exactly the quantities RELION updates once per iteration in `updateImageSizeAndResolutionPointers()` (`ml_optimiser.cpp:5704`). Variant selection or JIT therefore happens once per iteration, before `expectation()`.

## 4. Risks
- Variant explosion: mitigated by bucketing.
- JIT cache invalidation across driver versions: key on the driver version.
- Graph capture is incompatible with host-side branching mid-sequence. Move the branching into device-side epilogues (S1) first.
- Numerical identity: shape specialisation alone leaves results bit-identical up to FMA contraction order.

## Related
[[T1-TensorCore-GEMM-Diff2-Batched-Particles]] · [[T1-Stream-Sync-Bottlenecks]] · [[T1-Backprojector-Atomic-Scatter]] · [[03-Speedup-Synthesis-10x]] · [[00-MOC-RELION-CUDA-Optimization]]
