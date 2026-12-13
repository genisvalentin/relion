---
type: "experiment"
id: "EXP-A3-S2"
title: "A3 slice 2: expanded-form v3 kernel at 2 blocks/SM (no-go) and the single-particle ceiling"
issues: ["[[A3-SINGLE]]"]
kind: "comparison"
test_layer: "L2"
fixture_id: "FIX-RIB-30K"
policy_id: "POL-GATES"
execution_state: "planned"
quality_verdict: "n/a"
performance_verdict: "regression"
provenance: "measured"
source_shas: ["4650e49eb8568f9ce7024f4bc9ac694956644deb", "dcc310db1d685914188731a95ba62c5dcaf26b29"]
harness_shas: []
artifact_paths: ["runs/A3s2/build", "runs/A3s2/rib", "runs/A3/rib/ncu-RG3-impl2", "runs/A3/rib/sass.csv"]
---

# A3 slice 2: expanded-form v3 kernel at 2 blocks/SM (no-go) and the single-particle ceiling

**Issues:** [[A3-SINGLE]]

## Plan (predeclared before any run)

[[EXP-A3-RIB-REG]] left the direct v3 kernel issue-bound at 7.8 lane-instructions per (o,t,p). Two questions:
1. Where do the instructions go?
2. Why is the expanded form (`RELION_D2C_IMPL=2`, half the FP32 work) slower?

Hypothesis: impl 2 is occupancy-limited, and fixing that should make it the faster form.
- **Change** (`wp/A3-s2` @ `4650e49e`, branched from `wp/A3-pxyf`): `__launch_bounds__(NT, minBlocks)` with minBlocks 2 for the expanded kernel and 1 for direct, plus the maximum shared-memory carveout for expanded.
- **Measurement:** RG3 and G3 regimes under nsys (`tests/a3_kernel_time.sh`), interleaved against `builds/A3` (`dcc310db`), with `cuobjdump --dump-resource-usage`.

## Run receipts

`runs/A3s2/build` (NATIVE_PASS `4650e49e`); `runs/A3s2/rib/ktime-*`; impl-2 NCU `runs/A3/rib/ncu-RG3-impl2`; SASS attribution `runs/A3/rib/sass.csv`.

## Comparison and conclusion

**Where the direct v3 kernel spends its instructions** (RG3 call, SASS with execution counts):
- **Inner multiply-accumulate block: 61.5% of executed instructions.**
  - One super-chunk iteration (3 pixels × 3 orientations × 7 translations) is 298 SASS instructions: 252 FADD/FFMA (exactly 4 per (o,t,p)), 30 LDS.64 and only 16 others.
  - The block is 85% arithmetic and already at the direct form's floor.
- **Everything else: ≈36%.**
  - Mostly the per-(o,p) projection, about 28 instructions each: coordinate LDG, 6 rotation FMUL/FFMA, 3 padding-factor FMULs, radius test (FMUL/FFMA/F2I/ISETP/BRA), Hermitian sign and centring (≈7), and TEX.
  - Plus image loads, the scaled STS and the barrier.
  - On these shapes the projection is amortised over only T = 21 translations (one translation tile per block), so it costs ≈1.5 instructions per (o,t,p) and cannot be shared further inside a single-particle call.

**Expanded form (impl 2):**

| Build | kernel | registers / stack | blocks/SM | RG3 kernel per call |
|---|---|---|---|---|
| `builds/A3` (`dcc310db`) | direct (impl 1, default) | 80 / 0 | 2 | **2.38–2.46 ms** |
| `builds/A3` | expanded (impl 2) | 108 / 0 | 1 (NCU: 25% occupancy, issue 38% busy) | 2.88 ms |
| `builds/A3s2` (`4650e49e`) | expanded, minBlocks 2 | 80 / **24 B spill** | 2 | 2.81 ms |
| `builds/A3s2` | direct, `__launch_bounds__(NT, 1)` | **94** / 0 | 1 | 3.05–3.08 ms (**+29% regression**) |

**Conclusions:**
- Even at the direct form's occupancy, the expanded form is **slower** (2.81 vs 2.38 ms). Halving the FMAs is offset by its extra norm stream, the larger shared tile and the spills needed to fit 2 blocks. **Slice 2: no-go; not merged.**
- **Pitfall:** adding an explicit minBlocks = 1 to `__launch_bounds__` is *not* a no-op with this nvcc (CUDA 13.2). The direct kernel went 80 → 94 registers and 2 → 1 blocks/SM. Never touch the direct kernel's launch bounds without checking the resource usage.
- **Single-particle ceiling:**
  - The default kernel's inner block is at the arithmetic floor. The only remaining single-call overhead is the projection, about a third of kernel instructions.
  - Exact-semantics trimming (the radius test as a float compare) saves ≈1 instruction per projection.
  - Folding the padding factor or the +0.5 centring into constants saves ≈5, but changes rounding (no longer bitwise; envelope-tested only). Upper bound ≈5–8% of the kernel, i.e. ≲3% of ribosome wall.
  - **Larger gains require amortising the projection or the image across particles:** many particles per block sharing one projected tile, the [[A2]] route, i.e. reuse that a single-particle call cannot reach.

Pending.
