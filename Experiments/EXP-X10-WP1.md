---
type: "experiment"
id: "EXP-X10-WP1"
title: "X10 work packages, round 1: H8 lazy reclaim, I38-S1 packed fetch, H7-S1 async BP, H9 int32 BP replay, MPS bound"
issues: ["[[H7]]", "[[H8]]", "[[H9]]", "[[I38]]", "[[I22]]", "[[I49]]", "[[A9]]"]
kind: "comparison"
test_layer: "L3"
fixture_id: "FIX-BG-L3"
policy_id: "POL-GATES"
execution_state: "complete"
quality_verdict: "pass"
performance_verdict: "mixed"
provenance: "measured"
source_shas: ["a2456f26bb71609dec443f828fd198a417a6bd48", "31f3b35f884a8d103f8400be59da6eead097c03d", "99538650ba56520380d1766fdd28b694b19c69c0", "17447415ea2609173eb1ddf8263405b2b00a6b2f", "b63b282c9d08ae6c9d16a32279cbba12ad3af586"]
harness_shas: ["b63b282c9d08ae6c9d16a32279cbba12ad3af586"]
artifact_paths: ["runs/X10/wp"]
---

# X10 work packages, round 1

**Issues:** [[H8]] · [[I38]] · [[H7]] · [[H9]] · [[I22]] · [[I49]] · [[A9]]. Follows [[EXP-X10-PROFILE]]; plan and ranking in [[02-Roadmap#Path to 10× — X10 audit (2026-12-04)]].

## Plan (predeclared per issue)

One variable per arm, each behind an env switch in a diagnostic build of `opt/int3` @ `a2456f26` (v7). Stop rules are the issues' step-1 falsifiers:

| Issue | Arm | Fixture / scope | Stop rule (from the issue) |
|---|---|---|---|
| [[H8]] | `RELION_H8_LAZY=1` (pending list of deferred frees, polled every 16th allocation or on a miss); `RELION_H8_NO_TRIM=1` (skip per-iteration `malloc_trim`) | FIX-BG-L3, 8 runs ABCD-DCBA + nsys census | stop if both arms within run-to-run spread |
| [[I38]] | `RELION_I38_TEX2=1` (one `tex3D<float2>` fetch in `project3Dmodel`) | [[FIX-TRPV5-50K]] order-6 replay (it18 from it017) under nsys, off/on, same launches | stop if fine diff2 < 1.10× |
| [[H7]] S1 | `RELION_H7_BPSTREAM=1` (BP on a per-thread stream, end-of-particle join waits for wavg only) | FIX-BG-L3 ABBA + stage-timer pair | stage wait −50% and loop wall −2%; flat loop = waits moved |
| [[H9]] | int32 fixed-point shared-hash BP (BP9 structure) vs BP8 | replay of captured calls (`runs/BP8/bp.dump` TRPV5 order 6; `runs/BP8/re2dump` ×8 RE2) + double reference | < 1.25× on both captures or error above BP8 → reject |
| MPS (diagnostic, **not a candidate**: setup change) | `nvidia-cuda-mps-control -d`, same binary | FIX-BG-L3 | bound on removing two-context switching |

## Run receipts

- GPU RTX 2000 Ada Laptop (sm_89, driver 595.99.02), CUDA 13.2.86, AC power, n3/j4, pad 1; host load in each `run.log` (`gpu_lock.sh` line). Builds via `runs/X10/wp/build_wp.sh` (same recipe as `builds/INTB`/`BP8`): `builds/H8` @ `31f3b35f` (refine_mpi sha256 `2442716c…`), `builds/I38S1` @ `99538650` (`51427550…`), `builds/H7S1` @ `17447415` (`d8a9d241…`), base `builds/BP8` @ `a2456f26`. H9 harness `tests/h9_replay.cu` (`wp/H9-fix` @ `b63b282c`) built by `runs/X10/wp/h9_build.sh` with BP8's nvcc flags (binary sha256 `804a233c…`).
- Scripts and raw output: `runs/X10/wp/seq1.sh`–`seq6.sh` (+ `.out`), `h9_run.sh`, `compare_kern.py`; run dirs `runs/X10/wp/{h8,h7,i38,h9,l2}`. Maps deleted after scoring (`tools/clean_run.sh`); final half maps and `pp/` kept for the H8 runs.
- **Session drift:** each session began right after a RELION build; walls fall monotonically over the first 4–6 runs (seq2: 141.3 → 130.3 s across arms). Only order-balanced comparisons (ABBA / ABCD-DCBA) are used below. Later sessions start with a discarded warm-up run.

## Results

### H8 — lazy deferred-free reclaim (FIX-BG-L3, `builds/H8`, seq1 ABCD-DCBA)

| arm | wall run 1 / 2 (s) | it2–20 sum (s) | Δ it2–20 vs off |
|---|---|---|---|
| off | 137.3 / 132.2 | 111.7 / 109.0 | — |
| `NO_TRIM` | 136.4 / 133.2 | 112.8 / 110.0 | +1.0% (spread) |
| `LAZY` | 132.3 / 130.1 | 108.7 / 107.1 | **−2.2%** |
| `LAZY`+`NO_TRIM` | 130.1 / 130.2 | 106.9 / 107.3 | −2.9% |

Per-iteration walls in the host-bound it4–8 are 0.1–0.2 s lower in every lazy run. **Mechanism (nsys census, rank 1, `LAZY`+`NO_TRIM`):** `cudaEventQuery` 14.5 M → **4.43 M calls (−69%)**, 14.1 → 4.1 thread-s; total CUDA API calls ≈ 27.6 M → 17.5 M. Quality ([[POL-GATES]], `tools/postproc.sh` + `fsc_metrics.py --gate` vs off-2): every lazy/both run strict PASS, Δ0.143 −0.001…+0.002 Å, Δ0.5 +0.001…+0.004 Å; off-1 vs off-2 (floor) +0.002 / +0.001 Å. `malloc_trim` skip: no measured gain → removed, not shipped.

### I38-S1 — packed float2 fetch (TRPV5 order-6 replay, `builds/I38S1`, nsys, rank 1, 25,031 identical launches per kernel)

| kernel | off (s) | on (s) | on/off |
|---|---|---|---|
| `cuda_kernel_diff2_fine_pre<256,7>` | 9.868 | 7.895 | **0.800 (1.25×)** |
| `cuda_kernel_wavg_tiled` | 5.615 | 4.980 | **0.887 (1.13×)** |
| `diff2_coarse_v3` (already packed, K1) | 3.602 | 3.461 | 0.961 |
| `backproject3D_bp8` (unaffected) | 27.537 | 26.459 | 0.961 |
| all kernels | 53.284 | 49.204 | 0.923 |

Unaffected kernels shift uniformly by ≈ −4% (less contention from the other follower's faster fine/wavg). Replay wall under nsys 292.6 → 275.7 s (−5.8%, traced, one pair). Falls far above the 1.10× stop. Untraced wall on the combined path: see Combined default path below (session 5).

### H7-S1 — async back-projection stream (FIX-BG-L3, `builds/H7S1`, seq2 ABBA + timers)

| arm | wall (s) | it2–20 (s) | it3–17 (s) |
|---|---|---|---|
| off | 141.3 / 137.4 | 114.6 / 113.3 | 77.5 / 76.7 |
| on | 139.8 / 137.0 | 113.7 / 113.0 | 76.8 / 76.7 |

Stage timers (both followers, thread-s): `sws: wavg+BP launch + sync` 57.5 → 48.1 (−16%, below the −50% bar); `storeWeightedSums` 138.2 → 129.6; but `convertToWeights` coarse+fine 195.8 → 202.5 and diff2 coarse+fine 99.4 → 102.2; per-particle total 668.2 → 670.1 (flat). **Falsified as written in [[H7]]: the waits moved to the next synchronisation points; the cap is GPU-side.**

### MPS diagnostic bound (same binary `builds/H7S1`, H7 off unless stated; seq2 positions 9–11)

| segment (s) | non-MPS (off-2) | MPS off-1 / off-2 | MPS + H7-S1 |
|---|---|---|---|
| wall | 137.4 | 114.8 / 115.9 | 113.7 |
| it2 (broad posterior) | 15.5 | 13.9 / 13.8 | 13.7 |
| **it3–17 (host-bound)** | **76.7** | **60.8 / 61.7 (−20%)** | 60.0 |
| it18–20 | 21.1 | 18.1 / 18.6 | 18.2 |

The MPS runs came last in a drifting session, but the gap (−13…−16% wall, −20% on it3–17, one shared context instead of two) is far beyond the drift. This quantifies the two-context cost on the loop that code can only remove by fewer synchronisation points per particle per context ([[H7]] S3/S4, then [[I22]]); deferring one sync (S1) does not.

### H9 — int32 fixed-point tile BP (replay, `runs/X10/wp/h9/h9_run.out`)

| capture | BP8 (ms) | H9 int32 (ms) | speed | accuracy vs double reference |
|---|---|---|---|---|
| TRPV5 order 6 (`bp.dump`, 97×192, 152 ori, 421 sig pairs) | 1.126 | 1.135 | **0.99×** | real/weight ratio rel_rms 3.5e-2 vs BP8 6.8e-3 (headroom 1); NaN at headroom 3 (small weights quantised to 0) |
| RE2 ×8 accumulated (19×36, ≤ 18,408 sig pairs) | 2.919 | 7.902 | **0.37×** | data 6.5e-6 vs 8.2e-7; ratio 2.3e-3 vs 2.7e-6; 33.4 M hash-overflow corners |

Native int32 shared atomics remove BP9's float-CAS penalty (BP9 was 2.3× slower than BP8) but tile aggregation does not beat BP8's register merging; broad-posterior captures overflow the 2048-slot hash, and a per-tile scale cannot represent small weights. **Reject** (stop rule met on speed and accuracy).

### L2 parity (seq3; G3 and L5, sub1000, `relion_refine` j4; each arm vs base `builds/BP8`)

| arm | angle / shift | max Δpmax G3 / L5 | nsig ratio | max map rel diff G3 / L5 |
|---|---|---|---|---|
| H8 `LAZY` | 0 / 0 | 8.6e-5 / 4.1e-4 | 1 | 2.3e-6 / 8.1e-6 |
| H7-S1 | 0 / 0 | 7.3e-5 / 3.7e-4 | 1 | 1.9e-6 / 7.6e-6 |
| I38-S1 | 0 / 0 | 1.1e-4 / 2.4e-4 | 1 | 2.1e-6 / 8.4e-6 |
| base vs base (floor) | 0 / 0 | 7.3e-5 / 4.5e-4 | 1 | 1.9e-6 / 8.2e-6 |

All at the run-to-run floor; FSC never below 0.99 up to Nyquist; Δloglik ≤ 0.1 (floor 0.1 on L5).

## Comparison and conclusion

- **H8 lazy reclaim:** measured −2.2% loop (−2.6% wall) on BG with the mechanism confirmed (−69% event polls), quality strict pass, L2 at floor → default on (`wp/H8-alloc` @ `f04163f6`, opt-out `RELION_H8_LAZY=0`).
- **I38-S1:** fine 1.25×, wavg 1.13× on TRPV5 order 6, L2 at floor → default on (`wp/I38-tex2` @ `28a6e482`, opt-out `RELION_I38_TEX2=0`).
- **H7-S1:** no loop or wall gain; waits move. Not merged; branch kept for reuse after S3.
- **H9:** rejected (0.99× / 0.37×, accuracy worse than BP8).
- **Two-context cap:** MPS bound −20% on the host-bound loop. Re-ranks [[H7]] towards S3 (device-side weights/significance, ≤ 1 readback per particle) as the lead slice; [[I22]] graphs after S3.
- **Combined default path `opt/int4` (H8 + I38):** FIX-BG-L3 −3.4% wall (137.75 → 133.0 s), strict quality pass vs session base and pinned v1 baseline; TRPV5 order-6 iteration −6.5%, final iteration −5.5%. Qualified; listed as unreleased in [[06-Releases]].
- **A9:** SGEMM batching gives nothing on TRPV5 it2; the CC kernel layout is the it1 bottleneck (redesign in [[A9]]).
- **Allocator policy screen:** mechanism visible in the serial buckets, wall within noise; not adopted.

### Combined default path `opt/int4` (H8 + I38-S1, both default on; seq5, `builds/INT4` @ `d297a0b1`)

FIX-BG-L3, discarded warm-up then base `builds/BP8` / INT4 / INT4 / base:

| arm | wall (s) | Δ |
|---|---|---|
| base v7 | 137.9 / 137.6 | — |
| **opt/int4** | **132.9 / 133.1** | **−3.4%** (spread ±0.2 s in each arm) |

Quality (`tools/postproc.sh`, `fsc_metrics.py --gate`): vs session base-2, int4 Δ0.143 −0.004 / −0.001 Å, Δ0.5 −0.0001 / +0.0008 Å (strict PASS; base-1 floor −0.002 / +0.001); vs the pinned `runs/L3/baseline_pad1`, int4 −0.003/−0.002 and −0.001/−0.001 Å (finer, strict PASS).

[[FIX-TRPV5-50K]] replays (`runs/TRPV5P/replay.sh`, untraced, maps deleted): order-6 iteration (it18 from it017) base 127.3 / 122.6 s vs int4 116.7 / 116.9 s (**−6.5%**); final joined iteration (from it018) base 239.3 s vs int4 226.2 s (**−5.5%**, one pair). L2 parity of both changes: table above.

### H8 design 3 / [[I49]] screen: glibc without arena trimming and without mmap (seq4, env only, base binary)

`GLIBC_TUNABLES=glibc.malloc.mmap_max=0:trim_threshold=4 GiB:top_pad=256 MiB`, warm-up then ctl / mmap0 / mmap0 / ctl: wall 134.1 / 130.2 / 133.2 / 139.6 s; it-sum ctl 122.3 / 127.5 s vs mmap0 118.8 / 122.0 s (−3.6% on means, but ctl-2 is high in every segment and mmap0-2 ≈ ctl-1: within noise). The targeted serial buckets move consistently: `expectation_1` per call 0.24–0.27 → 0.17–0.21 s (≈ −25%), `maximization` ≈ −10% (TIMING tables in each `run.log`). The earlier `mmap_threshold=32 MiB` arm (seq2 tun-1/2) ran at the drifting end of its session and is not used. **Not adopted as a global allocator policy** (never returns memory to the OS; resource cost for every user without a gain above noise). Lead for [[I49]]: reuse the 256³ volume buffers across iterations in code.

### [[A9]] step 1: A2 batching on TRPV5 iteration 2 (seq6, base binary, `--auto_iter_max 2`)

| arm | it1 (CC) s | it2 (global order 2) s | wall s |
|---|---|---|---|
| A2 on (default) | 177.7 / 177.9 | 51.2 / 51.4 | 233.4 / 233.9 |
| `RELION_A2_BATCH=0` | 177.3 | **49.0** | 231.0 |

Batching does not speed up TRPV5's global iteration (0.95×), so the it1/it2 gap (≈ 126 s) is not missing batching. It is the CC kernel itself: `cuda_kernel_diff2_CC_coarse` is RELION's original layout (one block per orientation × translation, the projection recomputed for every translation) and takes 91.5 s of rank 1's kernel time in it1, while the tiled v3 coarse kernel serves the same order-2 search in it2. A9's stop rule (< 1.5×) applies to the SGEMM batching design; the redesign is recorded in [[A9]].
