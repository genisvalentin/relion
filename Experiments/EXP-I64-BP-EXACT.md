---
type: "experiment"
id: "EXP-I64-BP-EXACT"
title: "I64: multi-body back-projection against an exact accumulation of the same float contributions (BP8 is the most accurate kernel)"
issues: ["[[I64]]"]
kind: "comparison"
test_layer: "L1"
fixture_id: "FIX-RIB-MB6K"
policy_id: null
execution_state: "complete"
quality_verdict: "pass: head-body real channel vs exact accumulation BP8 2.1e-6, BB7 2.2e-5, scalar tiled 2.5e-5 (318 U1 calls)"
performance_verdict: "not applicable"
provenance: "measured"
source_shas: ["5897ed9d0039444a38ad37890d32153539950e64", "08fa2092ceb044e0ddc887e495b95b4302a5b7c1"]
artifact_paths: ["runs/I64/bpcheck-r3/shellcmp_vs_O2.txt", "runs/I64/bpcheck-r3/shellcmp_vs_OBO1.txt", "runs/I64/bpcheck-r3/posecmp.txt", "runs/I64/queue-cap.sh", "runs/I64/capreplay.py", "runs/I64/cap-r1/replay_head/accum_ny1.txt", "runs/I64/fmadtest.sh", "runs/I64/fmad-r1/replay.out", "runs/I64/bp8_dacc.cu", "runs/I64/daccreplay.py", "runs/I64/daccrun.sh", "runs/I64/dacc-r1.out", "runs/I64/dacc-r1/replay/head_ny1.txt", "runs/I64/dacc-r1/replay/head_ny7.txt", "runs/I64/dacc-r1/replay/head_single.txt", "runs/I64/dacc-r1/replay/ssu_ny1.txt", "runs/I64/dacc-r1/replay/lsu_ny1.txt"]
---

# I64: back-projection numerics against an exact accumulation

## Question

At U1 on the v2 restart, BP8 maps differ from the upstream, scalar-tiled and BB7 maps by 8e-6 to 1.7e-5 in the SSU head shells. Those three kernels agree with each other to ≤ 2.7e-7 ([[I64]], triage r3). Is this a BP8 defect?

## Method

1. **Capture:** U1 back-projection calls of follower 1 (census arm `OCAP`, INT16; BP.cuh identical in `5897ed9d` and `opt/int16`).
2. **Replay:** the calls are replayed into accumulating volumes by `runs/I64/bp8_dacc.cu` (`runs/I64/daccrun.sh`, `runs/I64/daccreplay.py`). Variants:
   - **BB7** twice (production non-BP8 path; the identical-launch "floor");
   - **scalar tiled** (per-pair atomics, like upstream);
   - **BP8**;
   - **exact:** a copy of the scalar tiled kernel with double-precision volume atomics.
3. **Identical products:** everything is built with `--fmad=false`, so every variant adds the bitwise-same float products `dd[k] * real`, `dd[k] * imag` and `dd[k] * Fweight`. The exact volume is their sum up to double rounding.
4. **Grouping:** calls are grouped by body through the orientation count: head ≥ 200, SSU body 40–199, LSU < 40.

## Result (relative RMS against the exact accumulation)

| body (calls) | channel | BB7 | scalar tiled | BP8 | BB7 vs BB7 repeat ("floor") |
|---|---|---|---|---|---|
| SSU head (318) | real | 2.20e-5 | 2.48e-5 | **2.12e-6** | 1.6e-7 |
| | real, innermost eighth of the radius | 1.19e-4 | 1.34e-4 | **2.27e-6** | 8.8e-8 |
| | real, outer two eighths | 1.8–2.0e-6 | 1.9–2.0e-6 | 1.8–1.9e-6 | 1.6e-7 |
| | weight | 9.8e-6 | 1.09e-5 | 8.9e-6 | 6.4e-8 |
| | real/weight ratio | 3.52e-5 | 3.77e-5 | **1.16e-6** | |
| SSU body (183) | real; ratio | 5.6e-7; 6.4e-7 | 5.9e-7; 9.0e-7 | 5.0e-7; 1.4e-7 | 1.0e-7 |
| LSU (399) | real; ratio | 3.2e-7; 3.0e-7 | 3.4e-7; 3.9e-7 | 2.9e-7; 1.3e-7 | 1.0e-7 |

- **Orientation ranges:** seven instead of one changes nothing (head real 2.14e-6).
- **Single calls:** on the first 30 head calls every variant is near 3e-7 of the exact sum, and BP8 is lowest in 30 of 30. The atomic kernels' error builds up across calls.
- **FMA:** contraction was ruled out separately. A `--fmad=false` replay of 120 head calls left BP8 vs BB7 unchanged (`runs/I64/fmad-r1/replay.out`).

## Conclusion

The map difference is float accumulation error in the atomic kernels, not a BP8 defect. One atomic per contribution into a large voxel sum loses precision, worst in the innermost shells of the broad-posterior head body. BP8 first sums consecutive orientations in registers, which cuts this error about 10× overall and about 50× in the innermost shell. The same mechanism as single-body RE2 in [[EXP-H6-BP8]].

## Methodology

- **The identical-launch floor is not an accuracy floor.** Two launches of an atomic kernel add in nearly the same order, so their difference (1.6e-7) understates the kernel's accumulation error (2.2e-5) about 100×. Upstream, scalar tiled and BB7 agree because they share that order. Map differences between kernels that associate sums differently must be judged against an exact reference.
- **Tool:** `bp8_accum.cu`'s host double reference does not reproduce these multi-body calls: BB7 and BP8 are both 1.5e-2 from it, cause not investigated. `runs/I64/bp8_dacc.cu` isolates accumulation error exactly and should be used instead.
