---
type: "experiment"
id: "EXP-I86-J14-NCU"
title: "J14 kernel profile of the joined pass: the wavg and BP8 pair loops are translatePixel-bound"
issues: ["[[I86]]"]
kind: "profile"
test_layer: "L2"
fixture_id: "FIX-RIB-MB6K"
policy_id: null
execution_state: "complete"
quality_verdict: "not applicable (profile)"
performance_verdict: "diagnostic: per-pair loop is 83% (BP8) and 92% (wavg) of executed instructions on head-body calls"
provenance: "measured"
source_shas: ["e3e4e9e5591a08733a57f69df1bfe074728b302e"]
artifact_paths: ["runs/I86/queue-r2.sh", "runs/I86/ncu-r1/summary.md", "runs/I86/ncu-r1/sass_bp8.txt", "runs/I86/ncu-r1/sass_wavg_tiled.txt", "runs/I86/ncu-r1/sass_diff2_fine_pre_g.txt", "runs/I86/ncu-r1/pipes_stalls_raw.csv", "runs/I86/ncu_summary.py", "runs/I86/ncu_sass.py"]
---

# J14 kernel profile (I86 build, follower 1)

## Setup

The run is `runs/I86/queue-r2.sh`, J14 replay from the v2 checkpoints ([[EXP-I62-RESTART-V2]]), build `builds/I86`. That build is `opt/int16` plus the rejected I86-S1 compaction, which leaves per-pair work unchanged.

ncu (`--set full`) profiled follower rank 1 only: 60 launches matching `wavg_tiled|backproject3D_bp8|diff2_fine`, after skipping 3,000. ncu serialises the kernels and runs them at base clock, so the absolute durations are not production values; the shares are. They match the INT15 nsys shares in [[I86]] (BP8 48%, fine diff2 26%, wavg 25%).

- **Summary:** `ncu_summary.py` gives one row per launch plus per-kernel medians. A unit bug fixed here: "Memory Throughput" is also reported in GB/s.
- **SASS:** `ncu_sass.py` gives the per-instruction breakdown of the first matching launch, which is a head-body call.

## Result

Head-body (SSU head) calls are 91% of the profiled kernel time.

| kernel (head-body calls, n = 8) | median ms | range ms | achieved occupancy | IPC | SM % | registers |
|---|---:|---:|---:|---:|---:|---:|
| `cuda_kernel_backproject3D_bp8` | 39.5 | 35.7–51.2 | 30% (theoretical 33%) | 2.2 | 52 | 128 |
| `cuda_kernel_wavg_tiled` | 22.3 | 20.6–26.5 | 97% | 3.6 | 91 | 29 |
| `cuda_kernel_diff2_fine_pre_g` | 22.8 | 20.8–28.0 | 82% | 1.6 | 73 | 27 |

The SASS breakdown of one head-body call per kernel ("hot loop" = instructions executed ≥ 90% of the per-instruction maximum):

| kernel | executed warp instructions | hot-loop iterations | instructions per iteration | hot loop share | loop contents |
|---|---:|---:|---:|---:|---|
| BP8 | 3.32 G | 56.5 M | 58.7 | 82.7% of instructions, 74% of stall samples | 53 SASS: the sincosf fast path (FMUL, `F2I.NTZ`, `I2FP`, 3 Cody–Waite FFMA, sin/cos polynomials, 4 FSEL / 3 LOP3 quadrant select, large-argument test and branch) and the weight / real / imag multiply-adds |
| wavg_tiled | 3.37 G | 56.4 M | 59.8 | 92.0% | the same translatePixel sequence plus the difference, `sum_parts`, `sum_XA`, `sum_A2` FMAs |
| diff2_fine_pre_g | 1.46 G | 14.9 M | 97.8 | 68.5% | 8 `LDG.E.CONSTANT` (FD1 table and projection loads); `long_scoreboard` 16.5 cycles per issued instruction |

- **Pair-loop counts:** in BP8 and wavg the hot loop is the pair loop. The call had 1,308 significant orientations × 327 pixel tiles × 4 warps per tile = 1.71 M warp-orientations, and the pair loop ran 56.5 M times. That is about 33 significant translations per significant orientation, of the 52 fine translations.
- **Kernel limits:** wavg is issue-bound (91% SM throughput, `not_selected` and barrier stalls). BP8 is limited by occupancy at 128 registers per thread. Its 327 blocks run in about 3.7 waves on 22 SMs.
- **Where the instructions go:** in both kernels, roughly half of the executed instructions evaluate `translatePixel(x, y, tx, ty, …)`, a precise `sincosf` and four multiply-adds. That value depends only on (pixel, translation), yet each particle recomputes it once for every significant orientation.

## Conclusion

The cost of the broad-posterior bodies in the joined pass is per-pair arithmetic, and half of it is recomputation of one value. Fine diff2 already removed the same recomputation with the FD1 per-image translated-image table and is now load-latency bound. The next slice is I86-S2: give wavg and BP8 the same kind of table ([[I86]]). After this profile was recorded, the 1 GB `rep.ncu-rep` was deleted under the disk rule.
