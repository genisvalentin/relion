---
type: "experiment"
id: "EXP-FD2"
title: "FD2 split fine diff2 (bitwise identical, ~8x shorter kernel in isolation on L5) is wall-neutral on FIX-BG-L3: the fine kernel's few blocks were not using SM capacity the other threads needed"
issues: ["[[H7]]"]
kind: "comparison"
test_layer: "L3"
fixture_id: "FIX-BG-L3"
policy_id: "POL-GATES"
execution_state: "complete"
quality_verdict: "pass"
performance_verdict: "neutral"
provenance: "measured"
paired_n: 2
wall_delta_pct: 0.1
source_shas: ["863acf6785fbede84ea75245a3ca81373706646f", "5284576447cdd525a13f1f71fb3533e7d2df2e66"]
harness_shas: []
artifact_paths: ["runs/H12/ncu_l5.sh", "runs/H12/ncu_l5.out", "runs/H12/ncu/l5_raw.csv", "runs/H12/ncu/l5_details.txt", "runs/H12/census_s10.out", "runs/H12/chain11.sh", "runs/H12/chain11.out", "runs/H12/fd2l2m2.out", "runs/H12/fd2l2m1.out", "runs/H12/fd2ab.out"]
---

# FD2 split fine diff2: neutral

**Issue:** [[H7]]. Branch `wp/FD2` (worktree `src/wt/FD2`) on `opt/int10` @ `52845764`; build `builds/FD2` @ `863acf67` (removed after the decision). Not merged.

## Why it was tried

Nsight Compute on the L5 regime (`runs/H12/ncu_l5.sh`, `ncu/l5_raw.csv`, builds/H7S10):

| Kernel | Grid x block | Duration (us) | SM % | Occupancy % | Top stalls |
|---|---|---|---|---|---|
| `cuda_kernel_diff2_fine_pre<256,7>` | 8 x 256 (0.06 waves) | 71-82 | 6 | 16 | long scoreboard 52% |
| `diff2_coarse_v3_kernel<3,7,16,3,3,8>` | 95-96 x 384 (2 waves) | 54-83 | 42-57 | 43-47 (theor. 50, 80 regs) | long scoreboard 28%, barrier 19% |
| `cuda_kernel_backproject3D_bp8` | 428 x 128 (4.5 waves) | 33-42 | 14-16 | 27-32 (theor. 33, 128 regs) | lg_throttle 29% (L2 atomics), barrier 18% |
| `cuda_kernel_wavg_tiled<1,1,128>` | 856 x 128 (3 waves) | 9-10 | 16-23 | 64-84 | barrier 46% |

Local searches have few significant fine jobs per particle, and the reference fine kernel runs one 256-thread block per job.

## Change

`cuda_kernel_diff2_fine_pre_part` runs each job's 256 reference threads as 8 blocks of 32 (or 2 of 128 above 64 jobs), keeps the per-thread pixel order and expression with register accumulators and two passes in flight, and `cuda_kernel_diff2_fine_pre_reduce` performs the reference tree. `RELION_FD2=2` runs both and compares every score: no difference in L5/G3/RE2 (about 1,000 calls each). Poses are identical in both modes.

## FIX-BG-L3 (same session, same binary, `runs/H12/fd2ab.out`)

| Arm | Wall (s) | it2 | Global it3-10 | Local it11-20 |
|---|---|---|---|---|
| base j8 (`RELION_FD2=0`) | 75.0 / 74.8 | 12.12 / 12.08 | 16.95 / 16.75 | 28.07 / 27.90 |
| FD2 j8 | 75.1 / 74.9 | 12.24 / 12.18 | 16.88 / 16.89 | 28.02 / 27.91 |
| FD2 j12 | 75.3 / 75.2 | 12.58 / 12.61 | 17.13 / 17.15 | 27.62 / 27.65 |

Gates pass.

## Conclusion

The reference fine kernel was latency-bound on a few SMs with 8 warps each; the other worker threads' kernels used the remaining capacity, so a shorter fine kernel frees nothing. With [[EXP-H7-COPYPAD]] (copy bytes cost 0.38 us of wall per us of DMA) and the earlier all-SM GPU pad (0.75 us of wall per us), the local loop is bounded by the SM capacity of the wide kernels (BP8, coarse diff2, FD1 shifted images, wavg, S10 pass) and copy bytes, not by the latency of narrow kernels. **Rule for the next slices:** rank kernels by the SM capacity they hold (duration x fraction of the GPU), not by their duration.
