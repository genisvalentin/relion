---
type: "experiment"
id: "EXP-I93-EXT"
title: "I93 extension: P1 active-pixel lists for the tiled coarse diff2 and the wavg, V1b packed projector-map download, S5 power-spectrum skip; opt/int23 qualification"
issues: ["[[I93]]"]
kind: "qualification"
test_layer: "L3"
fixture_id: "FIX-BG-L3"
policy_id: "POL-INTEGRATION"
execution_state: "complete"
quality_verdict: "checks at their floors (coarse split-K, wavg atomic order; V1/V1b bitwise, 0 mismatching); strict FSC PASS on every BG arm vs pinned and same-session native; TRPV5-50K and RIB-30K strict PASS; L3-MBRIB per-body gates PASS vs native and opt/int22; P1 crash fixed (0 failures in 11 list-on L3 runs since)"
performance_verdict: "BG L3 57.8 / 57.6 s = 10.42x vs pinned 601.0 s (10.5x vs same-session native 606.2 s); same session -2.1 / -0.7 s vs opt/int22; lists -2.8 / -1.6 s vs lists-off; coarse -22% and wavg -18% kernel time; V1b bucket lower in both pairs; L3-MBRIB 766.4 s single run (2.24x), no claim; TRPV5/RIB walls slowed by host page-cache pressure, no claim"
provenance: "measured"
source_shas: ["ad90b6dc21e418018888154387fde9f978901811", "6167c23e5d69a004b916e0a3fb22361e63dee14d", "a0e17b7802329a9ef9b46da046cace2691c0fac5", "5c8a292c6f28c3537621ea2df13ff9f820dbe2c6", "4f8bbfa49a49dd04c5f8b06319d1555dbcd63b8b", "96b98b5447eb1f93bf4334dc5154d770758e90b0", "b16079065ff5c5e1869c9323f0d8ad5b72346a6f", "9aa02d00b8fd965dd08b71bf8d40ba91f1e9f789"]
artifact_paths: ["runs/I93/q10.sh", "runs/I93/q10.out", "runs/I93/q10/table.json", "runs/I93/q10/K93G.census.out", "runs/I93/q10/K93GX.census.out", "runs/I93/q11.sh", "runs/I93/q11.out", "runs/I93/q11/table.json", "runs/I93/q12-transfer.sh", "runs/I93/q12.out", "runs/I93/q12/TRPV5/gate.txt", "runs/I93/q12/TRPV5/runmon.csv", "runs/I93/q12/TRPV5/iterations.json", "runs/I93/q12/RIB/gate.txt", "runs/I93/q12/RIB/runmon.csv", "runs/I93/q12/mbrib/body_fsc.json", "runs/I93/q12/mbrib-gates.json", "runs/I93/q12/mbrib-gates-vs-int22.json", "runs/I93/q13.sh", "runs/I93/q13.out", "runs/I93/dbg1.sh", "runs/I93/dbg1.out", "runs/I93/dbg2.sh", "runs/I93/dbg2.out", "runs/I93/receipts/dbg2-A.1-run.log", "runs/I93/receipts/q13-C93J-run.log", "runs/I93/receipts/q13-u1-J93C-run.log", "runs/I93/build-native.sh", "runs/I93/build-native.out", "runs/INT21/build-I93g.out", "runs/I93/CLEANUP.md"]
---

# I93 extension and `opt/int23` qualification

**Scope.** This continues [[I93]] after `opt/int22` (`b1607906`, [[EXP-I93-QUAL]]). It covers three pieces of work:
- P1 for the two kernels the first pass did not build: the tiled coarse diff2 and the tiled/grouped wavg.
- A packed download of the projector Fourier map (V1b).
- A skip of the discarded reference power spectrum (S5).

Branch `wp/I93` (worktree `src/wt/I93`). Laptop RTX 2000 Ada, 2026-12-10. Runs: `runs/I93/q10`, `q11`, `q12`, `q13`, `dbg1`, `dbg2`.

## Designs

| id | change | switch | exactness | commit |
|---|---|---|---|---|
| P1-coarse | Tiled coarse diff2 loops over a packed list of the pixels with `Minvsigma2 ≠ 0` (78.5% of the window) instead of the full rectangle. | `RELION_I93_D2CACT=0\|1\|2` | Split-K association class, the same as the accepted coarse split-K change. Check 2 runs the stock kernel twice for the floor and once against the list. | `5c8a292c` |
| P1-wavg | Tiled/grouped wavg loops only over pixels with `Mresol_fine > −1`, the only outputs `storeWeightedSums` reads (`acc_ml_optimiser_impl.h`). | `RELION_I93_WAVGACT=0\|1\|2` | Per-pixel terms unchanged; atomic order only. Check 2 compares the consumed outputs against a full run and a full-vs-full floor, and counts nonzero untouched outputs (must be 0). | `5c8a292c` |
| P1 fix | Uploads a lazily built list with `cudaMemcpyAsync(…, cudaStreamPerThread)` + `cudaStreamSynchronize` before publishing its pointer to other threads. | — | no numeric effect | `6167c23e` |
| V1b | `computeFourierTransformMap` device path downloads each row's prefix inside r² ≤ max_r² (the only part `calcPowerSpectrum` writes into the zeroed array) and zero-fills the host tails. | `RELION_I93_FAUXPACK=0\|1\|2` | bitwise; check 2 does both copies and compares bytes | `a0e17b78`, `ad90b6dc` |
| S5 | Data-only variant of `calcPowerSpectrum` when `setFourierTransformMaps` discards the spectrum. | `RELION_I93_PSSKIP=0\|1\|2` | bitwise data array (check 2 runs the stock kernel into a second buffer) | `4f8bbfa4`, reverted `96b98b54` |

## Crash in q10 and its cause

In q10, G93.2 (`builds/I93f` = `opt/int22` + P1 lists) aborted in iteration 10 (exit 134, an illegal memory access reported at a later launch check). In `dbg2`, A.1 on the same build failed in the final iteration (exit 139, `operation not supported on global/shared address space`, reported at the `s10_pass` launch check). Both iterations are where a new pass size first creates a new list.

**Cause.** The list was uploaded with a pageable `cudaMemcpy` and its pointer was then published to the other threads. For pageable H2D, `cudaMemcpy` can return once the data is staged, before the DMA lands (CUDA runtime "API synchronization behavior"). RELION builds with per-thread default streams, so other threads' kernels could read uninitialised indices.

**Investigation.**
- `dbg1`: base run 57.5 s, exit 0. compute-sanitizer memcheck could not attach to the GPU-less leader (`No attachable process found`), and memcheck serialises copies anyway.
- `dbg2`: A.1 crashed. W.1, the same build with the wavg list off, finished with exit 0. The queue was stopped once the cause was found.

**Fix** (`6167c23e`): async copy on the per-thread stream plus stream synchronisation before publication.

**After the fix:** 0 failures in 11 list-on L3 runs (q11: H93 ×2, H93X ×2, T93H ×2, T93HX ×2, C93H; q13: C93J; q12 transfer). Before the fix: 2 failures in about 6 list-on L3 runs.

## Checks

**q10, `builds/I93f`:**
- U1 multi-body (`I93_P1CW_U1 PASS`). Both lists engaged on every call (coarse 4,003 of 5,100 pixels, wavg 7,365 of 9,384; 78.5% of the pixels).
- U1 maps G93.1 against G93X.1 are within the G93X repeat floor (rel-RMS 3.0e-6 to 4.3e-5, against 2.7e-6 to 6.7e-5 for the off-vs-off repeat). 0 pose changes in 6,000 particles per body.

**q11 L3 check arm C93H** (`builds/I93g`, all check modes):
- Coarse: `max_abs(d2−min | d2−min<30)` 0.0156 against a stock-vs-stock floor of 0.0117; max_rel 4.9e-7 against 4.3–4.4e-7.
- wavg: max_dev/max 2.7e-7 / 2.8e-7 against floors of 2.4e-7 / 2.6e-7; `untouched_nonzero=0`. Bitwise-equal share 84.8% against 90.6% for full-vs-full.
- V1/V1b: 43 + 42 and 21 + 21 calls, 0 mismatching (`I93_V1B_L3_CHECK PASS`, `I93_V1B_U1 PASS`).
- I86 table/group checks 0 mismatches; I72 device checks at 1e-14.

**q13 S5 check gate:** on U1, 6 of 9 calls skipped per follower, 6 checks, 0 mismatching. On FIX-BG-L3, 0 of 21 calls were skipped: `ml_optimiser.cpp:4202` passes `!fix_tau`, so the spectrum is needed every iteration. The pre-registered gate requires engagement, so q13 stopped after the check arm. **S5 parked.**

## FIX-BG-L3 timing, n3/j8

**q10, interleaved:**

| arm | build | walls (s) |
|---|---|---|
| F93 | `opt/int22` | 58.9, 58.3 |
| G93X | `I93f`, lists off | 59.2, 58.4 |
| G93 | `I93f`, lists on | 57.4, crash |
| NAT | same-session native, n3/j4 | 606.2 |

**Kernel census** (rank 1, nsys, whole run, K93G on vs K93GX off):

| kernel | on (ms) | off (ms) | change |
|---|---:|---:|---:|
| coarse `diff2_coarse_v3` | 3,801 | 4,851 | −22% |
| `wavg_tiled` | 1,083 | 1,313 | −18% |
| all kernels | 38,994 | 42,157 | |

The untouched kernels moved by ±4% (fine diff2 8,814 against 9,239 ms), which is the run-to-run level.

**q11** (`builds/I93g` = `opt/int23` @ `ad90b6dc`), two interleaved rounds; MSTEP-timer arms T93H/T93HX are from the same binary:

| arm | lists | V1b | round 1 (s) | round 2 (s) | mean (s) |
|---|---|---|---:|---:|---:|
| F93 (`opt/int22`) | — | — | 59.9 | 58.3 | 59.1 |
| H93P | off | on | 60.6 | 59.2 | 59.9 |
| H93X | on | off | 58.6 | 58.4 | 58.5 |
| **H93 (default)** | on | on | **57.8** | **57.6** | **57.7** |

Paired differences:
- H93 − F93: −2.1 / −0.7 s (−2.4%).
- H93 − H93P: −2.8 / −1.6 s (the lists).
- H93 − H93X: −0.8 / −0.8 s (V1b, at the wall-spread level).

V1b's own bucket (`TIMING_FAUX`, MSTEP timers) is lower on both ranks in both pairs: rank 1 1.52/1.54 → 1.45/1.45 s, rank 2 1.49/1.49 → 1.44/1.42 s. That meets its pre-registered rule.

The lists-off path costs a little: H93P − F93 is +0.7 / +0.9 s in q11 and G93X − F93 is +0.3 / +0.1 s in q10. Only `RELION_I93_D2CACT=0 RELION_I93_WAVGACT=0` users pay it.

**Quality:** strict FSC PASS on every q10/q11 arm against the pinned baseline (H93 masked 0.143 / 0.5: 3.0097 / 3.4961 and 3.0085 / 3.4945 Å, against 3.0087 / 3.4951 Å) and against the same-session native NAT.1 (masked 0.143 3.0044 Å).

## Native control

`builds/NAT-master` is pristine upstream master `c8a33f56` (2026-12-03). It was applied as the GitHub compare diff onto `afdd8167` (commit `9aa02d00`); its tree `44070d02` equals the upstream tree. Random123 v1.14.0 comes from a blob-SHA-verified local copy. Upstream default Release build, `CUDA_ARCH=89`.

It prints `RELION version: 5.1.1`, as does the 601 s pinned baseline (`5.1.1-commit-7fcce3`). The user confirmed that 5.1.1 is the latest release (2026-12-10); GitHub's newest tag is 5.1.1 = `29dfb4e3`, and the user's pinned base `afdd8167` is 5.1.1 + 13 master commits. NAT.1 ran 606.2 s at the pinned layout (n3/j4), 0.9% from the pinned 601.0 s.

## Transfer (q12, `builds/I93g`)

`runs/I93/q12-transfer.sh` (template: the opt/int13 transfer, n3/j4, PAD 1), then one L3-MBRIB v3 run (budget rule).

| specimen | reference | masked 0.143 / 0.5 (Å) | Δ (Å) | gate | wall |
|---|---|---|---|---|---|
| TRPV5-50K | `opt/int12` transfer run (3.6292 / 4.2084) | 3.6369 / 4.2130 | +0.008 / +0.005 | strict PASS | 1,586.4 s |
| RIB-30K | native `baseline-30k-r1` (3.7799 / 4.8118) | 3.7780 / 4.7969 | −0.002 / −0.015 | strict PASS | 1,666.2 s |

**TRPV5 and RIB walls: no claim.** They are slower than the `opt/int13` record (1,275.7 / 1,339.0 s). [[EXP-I93-MEM]] later confirmed by measurement that host memory pressure caused this, not code: sustained page-cache pressure alone reproduces the +13 s per iteration, and under the same pressure `opt/int23` is faster than `opt/int13`. The evidence at the time:
- Both recipes read particles from disk every iteration (no preread). This time the host held only part of each stack in page cache: TRPV5 8.8 of 13 GB resident against 13.0 GB in the record; RIB 8.0 against 9.8 GB.
- The container's cgroup limit is 24 GB, and the host had 15.4 GB of cache in total. The memory pressure came from outside the container.
- GPU utilisation fell to 57% / 38% (75% / 49% in the record), and every TRPV5 iteration took a near-constant 13–17 s longer. That points to I/O waits, not slower kernels.

**L3-MBRIB v3** (`runs/I93/q12/mbrib`, `--build I93g`):
- **Engagement:** the coarse list served 78,000 calls per follower (78.5% of the pixels, 4 lists), the wavg list engaged, V1b served 108 calls per follower (50.2% of the bytes) and V1 served 55 / 52 reconstruct calls.
- **Wall:** 766.4 s, 2.24× against native (1,715.2 s). It is −1.3% against `opt/int22` (q7, 776.5 s), but both are single runs, so no claim.
- **Per-body gates** (Δ 0.143 / 0.5, Å), all pass:

  | body | vs native | vs `opt/int22` |
  |---|---|---|
  | LSU | +0.004 / +0.004 | +0.005 / +0.002 |
  | SSU body | +0.004 / +0.001 | −0.002 / −0.004 |
  | SSU head | −0.011 / +0.018 | −0.036 / +0.023 |

## Ledger

- **Pinned:** 601.0 s / 57.7 s (mean of the two default runs) = **10.42×**; same-session native 606.2 s / 57.7 s = 10.5×.
- **Code-only, same session:** −1.4 s (−2.4%) against `opt/int22`.

## Decision

`opt/int23` @ `ad90b6dc` = `opt/int22` + P1-coarse, P1-wavg, the P1 fix and V1b, all default-on with opt-outs. S5 is parked (it does not engage on the target fixture).

`opt/int23` replaces `opt/int22` as the qualified 10× candidate and as the source for the next release or P100 test package. Release tagging remains the user's decision ([[06-Releases]]).
