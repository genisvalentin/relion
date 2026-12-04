---
type: "experiment"
id: "EXP-H6-BP8"
title: "H6 broad-posterior back-projection (BP8) and fine-pass shifts (FD1) on TRPV5-50K"
issues: ["[[H6]]"]
kind: "comparison"
test_layer: "L3"
fixture_id: "FIX-TRPV5-50K"
policy_id: "POL-GATES"
execution_state: "complete"
quality_verdict: "pass"
performance_verdict: "gain"
provenance: "measured"
source_shas: ["1ee13206439b55bb733776e13bb6a4b389465d02", "a8add8f37203e99618244e194a67cc030b443461"]
harness_shas: []
artifact_paths: ["runs/BP8", "runs/BP8/qual", "runs/EMPIAR-10256/bp8-50k-r1", "runs/EMPIAR-10256/bp8-50k-r2"]
paired_n: 2
wall_delta_pct: -6.06
---

# H6 broad-posterior back-projection (BP8) and fine-pass shifts (FD1) on TRPV5-50K

**Issues:** [[H6]]

## Summary

Branch `wp/BP8` (`src/wt/BP8`), qualified build `builds/BP8` @ `1ee13206` = v6 (`a8add8f3`) + **BP8** orientation-looped back-projection (`RELION_BP8=0` = BB7/K2 tiled kernel) + **FD1** fine-pass translated images precomputed once per particle image (`RELION_FD1=0` = per-job translation). Same-binary off arm = `RELION_BP8=0,RELION_FD1=0`. Quality passes everywhere; FIX-TRPV5-50K full run −14% wall, BG L3 −6%.

## Attribution (v6, order-6 local iteration it18 of FIX-TRPV5-50K, box 192)

GPU ~92% busy. Kernel time: back-projection 67% (~2.3 ms/particle, L2 reduction-bound: 37.7M L2 red sectors per captured particle at 77% L2 throughput), `diff2_fine` 15% (issue-bound, per-(job, pixel, translation) `sincosf`), wavg 6%. A0 TF32 never runs here: local searches set `PRIOR_ROTTILT_PSI`, which `blockEligible` excludes; the fine pass is per-particle FP32 (`a2_batch_driver.cuh`).

## Designs

- **BP8** (`BP.cuh` `cuda_kernel_backproject3D_bp8`): block = 128 consecutive pixels × all significant orientations of the particle (contiguous ranges over `blockIdx.y`, up to 4); significant (orientation, translation) pairs compacted per round into shared memory; each thread keeps the 8 corner sums of its **two** most recent voxel cells in registers and scatters a cell (24 float atomics) only when a third displaces it. Per-(orientation, pixel) arithmetic identical to the tiled kernel. Captured particle: 2.33 → 1.12 ms, L2 red sectors 37.7M → 16.2M.
- **FD1** (`diff2.cuh` `cuda_kernel_shift_images_2d` + `cuda_kernel_diff2_fine_pre`): shifted images computed once per (particle image, translation); the fine kernel loads them instead of calling `translatePixel` per job.

## Results

| Measurement | off (v6 kernels) | on | Δ |
|---|---|---|---|
| TRPV5-50K it18 replay E-step (order 6) | 161.3 s | 110.3 s | −32% |
| TRPV5-50K final joined iteration (box 256) wall | 308.9 s | 234.0 s | −24% |
| FIX-TRPV5-50K full run wall | 1981.8 s (`baseline-50k-r1`, v6) | 1702.2 / 1706.6 s (`bp8-50k-r1/-r2`) | −14.1% / −13.9% |
| FIX-TRPV5-50K masked 0.143 / 0.5 | 3.639 / 4.206 Å | 3.634 / 4.211 Å, 3.641 / 4.209 Å | gates PASS (0.10 Å and strict) |
| BG L3 wall (off-r1, on-r1, on-r2, off-r2) | 143.4, 140.5 s | 134.1, 132.6 s | −6.5% / −5.6% per pair |
| BG L3 0.143 / 0.5 | 3.009 / 3.494–3.495 Å | 3.006–3.009 / 3.494–3.495 Å | all PASS, schedule identical |

L2 parity (G3 RG3 RE2 L5 RL5, 2 reps, same binary): no pose/offset column differs; NormCorrection/LL/pmax differences at the off-vs-off level; it001 map rel-RMS on-vs-off at the repeat floor (2e-6–9e-6) except RE2 (1.05e-4 vs floor 1e-6).

**RE2 / TRPV5 map gap explained (BP8 is the more accurate one).** All 1000 RE2 back-projection calls were captured (`RELION_BP8_DUMP_N`) and replayed into accumulating volumes (`tests/bp8_accum.cu`) through the tiled kernel (twice) and BP8, with a double-precision host reference of the same formula: summed real volume vs double — **tiled 1.98e-4, BP8 3.6e-5** (imag 1.9e-5 vs 1.0e-5, weight 5.8e-5 both). Per call BP8 differs from tiled by 1–8× the tiled-vs-tiled floor with no zero-pattern mismatch; the gap is the tiled kernel's float rounding (one atomic per contribution into large sums), which BP8's register pre-summation reduces. Attribution runs: gap present with `--j 1` and with `RELION_BP8_SPLIT=1`, absent with BP8 off and FD1 on; FD1 alone is at the floor.

## Rejected candidates (code kept in branch history)

- **WV1** orientation-looped wavg: E-step 109.9 vs 109.8 s — no gain (`653a7fd1`, reverted).
- **FD1 register sums**: 114.5 vs 114.8 s — no gain (`baf94b69`, reverted).
- **BP9** 2D pixel tile + block-shared voxel hash (`580645f5`): L2 red sectors 16.2M → 0.37M (43×) but 2.77 ms vs BP8 1.19 ms (best tuned 1.79 ms); shared-memory float `atomicAdd` compiles to an `ATOMS.CAS` loop on sm_89 (768 sites). Offline model `runs/BP8/sim_atomics.py` (matches ncu: 16.07M predicted vs 16.2M measured for two held cells).
- **BP10** per-thread direct-mapped shared-memory voxel cache (no atomics, conflict-free columns): 1.26–1.35 ms, no gain (occupancy 16%).
- **PC1** (after v7, `wp/PC1` @ `c878a506`): per-thread cache of the fine-pass reference projections, reused by wavg of the same particle (same class stream, stamp per orientation, single class/image). Bitwise check mode on RE2/L5/G3 and TRPV5: 0 mismatches, every wavg call served from the cache; TRPV5 order-6 E-step 113.3 s on vs 112.4 s off, final iteration 239.0 vs 239.5 s — no gain (the cache writes in the fine kernel cost what wavg saves). Not merged.
- BP8 v3 after these: L1/TEX 83%, L2 65%, issue 23%, occupancy 28% (register-limited); further BP work needs a different decomposition.

## Profile after BP8 v3 + FD1 (order-6 replay)

GPU ~88% busy; BP8 52%, `diff2_fine_pre` 18%, wavg 10%, coarse 7% of kernel time. Host: FFT/normalise ~193 thread-s per iteration.

## Artifacts

`runs/BP8/` (screens `ab1`–`ab9`, `prof2/3.out`, `bp.dump`, `sim_*.py`, `re2attr/`, `re2all/`), `runs/BP8/qual/` (parity `score.md`, `maps.md`; L3 `l3/summary.md`), `runs/EMPIAR-10256/bp8-50k-r{1,2}`, replay harness `runs/TRPV5P/replay.sh`.
