---
type: "experiment"
id: "EXP-HW-ROOFLINE"
title: "DRAM bandwidth vs FP32 for the P100 -> RTX 4060 Ti hardware question"
issues: ["[[C1]]", "[[I81]]"]
kind: "profile"
test_layer: null
fixture_id: null
policy_id: null
execution_state: "complete"
quality_verdict: "not-scored; no RELION source or defaults changed"
performance_verdict: "diagnostic only; no cross-hardware timing claim"
provenance: "measured local roofline probe on sm_89/8 GB laptop Ada, vendor specifications, and existing vault ncu/nsys evidence; no P100 or 4060 Ti run"
source_shas: []
artifact_paths: ["runs/HW-ROOFLINE/roofline.cu", "runs/HW-ROOFLINE/roofline.out"]
---

# EXP-HW-ROOFLINE — bandwidth vs FP32, P100 → 4060 Ti

Question from the user (2026-12-13): how does memory bandwidth affect our FP32 performance, and is replacing the
P100s with 4060 Ti cards (more FP32, less bandwidth) sound?

## Hardware (vendor specs)

| | P100 PCIe (GP100, sm_60) | RTX 4060 Ti 16 GB (AD106, sm_89) |
|---|---|---|
| FP32 | 9.3 TFLOP/s | 22.06 TFLOP/s (2.37×) |
| FP64 | 4.7 TFLOP/s (1/2) | 0.345 TFLOP/s (1/64) |
| DRAM | 732 GB/s HBM2 (2.54×) | 288 GB/s GDDR6, 128-bit |
| L2 | 4 MB | 32 MB |
| Capacity | 16 GB HBM2 (ECC) | 8 or 16 GB GDDR6 (no ECC) |
| Host link | PCIe 3.0 x16 | PCIe 4.0 x8 |
| TDP | 250 W | 160/165 W |

Roofline ridge points: P100 **12.7 flop/byte**, 4060 Ti **76.6 flop/byte** (6× higher). A naive reading says
6× more of the kernel set becomes DRAM-bound on Ada. That reading is wrong for our hot kernels.

## Local roofline probe (`runs/HW-ROOFLINE/roofline.cu`, nvcc -O3 -arch=sm_89, under `gpu_lock.sh`)

RTX 2000 Ada Laptop, sm_89, 24 SMs, 8 GB, 32 MB L2, 128-bit memory — the same memory class as the 4060 Ti.
Diagnostic, not a scored timing: the host reported AC offline and the GPU was power-capped (SM clock 1455 MHz
vs 3105 MHz max), so the FP32 figure is a lower bound, not a datacenter peak.

- FP32 FFMA (PTX `fma.rn.f32`, register-only): **4.083 TFLOP/s**
- `sincosf` SFU throughput: **110.3 Gsincos/s**
- DRAM streaming read (512 MiB, float4): **181.2 GB/s** (180.8–184.3 over 6 reps)
- Cache-resident read (8 MiB × 32 reps): **873.8 GB/s** (≈4.8× DRAM; upper bound on L2)
- Deliberately low-AI kernel (`y = a*x + b`, 0.25 flop/byte): **161.9 GB/s / 40.5 GFLOP/s**
- Measured ridge 22.5 flop/byte at the throttled clock; ≈72 at nominal clocks.

## Why DRAM bandwidth is not the limiter on the shipped path

Existing ncu/nsys evidence, all on sm_89:

- [[EXP-V1-CODE]]: K1 coarse G3 at base clock — SM 58.6%, L1/TEX 44.9%, L2 22.6%, **DRAM 0.5%** → issue/latency bound.
- [[EXP-A3-RIB-REG]]: L2 hit 99%, **DRAM ≈1%**, issue-bound.
- [[EXP-I86-SHIFT-TABLES]]: wavg is **memory-bound on L2** (99.5% L2 hit, 2% DRAM).
- [[07-Handoff-10x]]: BP8 — L1/TEX 83%, L2 65%, issue 23%, occupancy 28% (128 registers); fine diff2 —
  L1/TEX 61–68% from projection gathers, <1 wave on 22 SMs.
- [[SRC-F24-TensorCore-GEMM-Batching|F24]]: after K1, G3 reaches **34% of FP32 peak**,
  FMA/shared-memory bound, DRAM 0.5%. This is the one place FP32 throughput genuinely matters.
- [[EXP-A3-GEMM-SCREEN]]: batched SGEMM reaches 4.4 TFLOP/s (≈80% of a 4096 square SGEMM) on the
  power-capped laptop Ada; [[EXP-A8-RESCORE]] measures TF32-vs-FP32-GEMM E-step at 1.62× (G3), 1.29× (RG3),
  1.03× (RE2). Pascal has no tensor cores at all.

The **binding resource is on-chip bandwidth (L1/texture and L2), register/occupancy limits, SFU latency and
host round trips**, not HBM bandwidth. Ada's 32 MB L2 (8× P100), 128 KB L1/SM, ~345 vs ~291 Gtexel/s texture
fill and higher clock therefore matter more than 288 vs 732 GB/s.

## Where bandwidth does matter: PCIe, not HBM

[[EXP-X10-PROFILE]]: the BG particle loop is **round-trip-bound, not GPU-bound** — 577 CUDA API calls/particle,
11 D2H readbacks as syncs, 48% GPU busy in it3–20, ≈850 KB H2D + ≈350 KB D2H per particle at 6–7.5 GB/s;
134 thread-s of D2H waits for 3.6 s of copying. [[EXP-H7-COPYPAD]]: +1 MB H2D per particle costs +3.15 s of
local time (≈88% of that MB's DMA time at gen4 x8); copies are 36% of the GPU-busy timeline.
[[EXP-I93-SLICES]]: 128 MiB pageable 7.2–7.8 GB/s, pinned 8.4–8.8 GB/s, link-limited (gen4 ×8).

A 4060 Ti is **x8**; in the Haswell (gen3) nodes it links at gen3 x8 ≈ 7.9 GB/s theoretical, about half the
P100's gen3 x16 ≈ 15.8 GB/s. This is the one real bandwidth risk for our transfer-bound loop. Mitigations already
shipped: [[Q5b]]/[[EXP-V1-ISOLATED]] sync and readback removal, [[H7]]-S9/S10 device-resident transforms and CTF, and
I93-V1/V1b row-packed volume transfers (~50% of volume bytes) explicitly justified in [[EXP-I93-SLICES#q4 — V1 (row-packed volume transfers)|EXP-I93-SLICES q4]] for "hardware where transfers cost more (P100 nodes, PCIe gen3; larger boxes)".

## Precision and architecture gates

- Default build is FP32 everywhere: `CMakeLists.txt:157` adds `-DRELION_SINGLE_PRECISION` and
  `DoublePrec_ACC` off keeps `XFLOAT float` (`src/acc/acc_ml_optimiser.h:15–18`); `run_calcPowerSpectrum`
  selects the `float2` kernel when `sizeof(RFLOAT)==sizeof(float)` (`src/acc/acc_helper_functions_impl.h:2805`).
  The 4060 Ti's 1/64 FP64 is therefore irrelevant **unless** a `DoublePrec_ACC`/`DoublePrec_CPU` build is used —
  `DoublePrec_ACC` also sets `DeviceTexture FALSE`, losing the texture path. No `double` in the hot `.cuh` kernels.
- `src/acc/cuda/architecture_policy.h`: `allowsTf32` ≥8.0, `allowsVoltaPaths` ≥7.0, `allowsBatchedScoring` ≥7.0
  (Pascal SGEMM only with configure-time `RELION_PASCAL_FP32_GEMM`). [[C1]]: Pascal uses scalar tiled K2
  backprojection instead of BB7 warp matching or BP8, no A7 cuBLASLt tuning, and needs a CUDA 12 toolchain
  (CUDA 13 dropped sm_60). **The P100 cannot run the shipped v16 kernel set**; this, not HBM bandwidth, is the
  decisive difference. No native Pascal timing exists ([[EXP-V11-RELEASE]], [[EXP-I81-P100-HOST]]).

## Assessment (not a measured speedup)

The swap is likely a net win for our FP32 path, but for tensor cores / Ada-only kernels / larger caches / lower
power — **not** because of the FP32 CUDA-core count. Buy the 16 GB model: the 8 GB class caused the transient
projector CPU fallback that [[EXP-I95-PROJECTOR]] fixed (−22.89% classification wall when removed), and ribosome
boxes are large. Check the host link (gen3 x8 on Haswell), ECC and cooling in a server chassis.

**Verification still required:** a matched A/B on the cluster with the same fixture, build and flags. All local
evidence is single-GPU sm_89 / 8 GB ([[07-Handoff-10x#Open questions most likely to change direction|07-Handoff-10x]],
open question 5; [[I81]]). No P100-vs-4060-Ti wall-time claim is made here.
