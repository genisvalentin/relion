---
type: "experiment"
id: "EXP-A9-CCGEMM"
title: "A9 revision: why the --firstiter_cc iteration is slow (TF32 vs kernel layout) and the CC score through the A2 batched GEMMs"
issues: ["[[A9]]", "[[A2]]", "[[A0]]"]
kind: "comparison"
test_layer: "L3"
fixture_id: "FIX-BG-L3"
policy_id: "POL-GATES"
execution_state: "complete"
quality_verdict: "pass"
performance_verdict: "gain"
provenance: "measured"
source_shas: ["3aa22d60c0b1a18e7990354980a0ae44d2e647df", "590c9051a1facd8d92f4af3928a679cb40aa608c"]
harness_shas: []
artifact_paths: ["runs/A9"]
---

# A9 revision — the `--firstiter_cc` iteration

**Issues:** [[A9]]; context [[A2]] (batched driver), [[A0]] (TF32). Prompted by the user (2026-12-04): another agent attributed the long first iteration to the TF32 optimisations being turned off by `--firstiter_cc`.

## The claim, checked against the code (v8 = `d297a0b1`)

`--firstiter_cc` (do_CC in iteration 1) turns off the whole optimised coarse path, not only TF32:
- the [[A2]] batched driver, and with it [[A0]] TF32 and [[A7]] cuBLASLt: the task-block gate in `src/ml_optimiser.cpp` (`!(iter == 1 && do_firstiter_cc) && !do_always_cc` gives blocks of one particle, so `doBlock` never runs) and `blockEligible()` in `src/acc/cuda/a2_batch_driver.cuh`;
- the [[K1]] register-tiled kernel (`!do_CC` in the dispatch in `runDiff2KernelCoarse`, `src/acc/acc_helper_functions_impl.h`).

The iteration therefore runs the original `cuda_kernel_diff2_CC_coarse` (`src/acc/cuda/cuda_kernels/diff2.cuh` :473): one 128-thread block per (orientation, translation), which re-projects the reference and phase-shifts every pixel in every block.

Attribution: iteration 2 has the same grid, and removing TF32 and batching from it leaves it fast (TRPV5 it2 49.0 s without A2/A0 vs 51.2 s with them, [[EXP-X10-WP1]]). Missing TF32 therefore cannot explain a 3.5× slower iteration 1. The earlier reading of that control as "batching cannot fix iteration 1" was also wrong: iteration 2 is host-bound, while iteration 1 is GPU-saturated by the untiled kernel.

## Design (`wp/A9-ccgemm`, default on, opt-out `RELION_A9_CC_BATCH=0`)

The CC kernel accumulates s_weight = Σ c·(ref·img_t) and s_norm = Σ c·|ref|², with c = `corr_img` (CTF²/Xi2 for CC, `buildCorrImage`). The A2 direct-form prep stores √(c/2), so the existing GEMMs already give X = s_weight/2 and R = s_norm/2. A9 opens the three gates (task block size, `blockEligible`, and the `do_CC` that the production fallback had hard-coded to false), adds a CC combine kernel (score = −2X / (128·√(2R)), the production arithmetic, no Xi2 seed) and skips rescoring. Diagnostic arm: `RELION_A9_CC_TF32=1` puts the CC cross term on TF32 (default FP32).

## Results (`runs/A9`; builds/A9 = v8 + `3aa22d60`, same binary for every arm)

### L2 with `--firstiter_cc` (iteration 1 = CC; sub1000, j4, 2 reps interleaved; E-step in s)

| regime | base (`RELION_A9_CC_BATCH=0`) | A9 FP32 | A9 TF32 | A9 FP32 vs base | A9 TF32 vs base |
|---|---|---|---|---|---|
| G3 (order 3) | 78.2 / 77.7 | 3.69 / 3.81 (21×) | 2.86 / 2.90 | identical poses, map FSC 1.0, max abs ΔLL 1e-6 (= floor) | 1 pose changed (180°), FSC 0.99917 |
| RG3 (order 3) | 53.9 / 53.9 | 3.75 / 3.89 (14×) | 3.13 / 3.27 | identical, FSC 1.0 | 1 pose changed (5.1°), FSC 0.99869 |
| RE2 (order 2) | 3.34 / 3.28 | 1.32 / 1.26 (2.6×) | 1.32 / 1.33 | identical, FSC 1.0 | 3 offsets changed, FSC 0.999997 |

### FIX-TRPV5-50K iteration 1 (fixture from scratch with `--auto_iter_max 1`; order base, A9, TF32, TF32, A9, base)

| arm | it1 (s) | poses/offsets vs base (49,988 particles) |
|---|---|---|
| base (v8) | 162.9 / 162.1 | repeat: 0 differ |
| A9 FP32 | 34.2 / 36.1 (**4.6×, −127 s**) | 0 differ; max abs ΔLL 1e-6; half-1 map FSC 1.000000 |
| A9 TF32 | 37.0 / 34.3 (no gain over FP32) | 105 differ (0.21%) |

### FIX-BG-L3 (warm-up 132.9 s discarded, then base / A9 / A9 / base)

| arm | it1 | wall | masked 0.143 / 0.5 Å | gate |
|---|---|---|---|---|
| v8 base | 6.2 / 6.3 s | 130.3 / 129.6 s | 3.0096 / 3.4946; 3.0081 / 3.4922 | reference |
| A9 | 3.8 / 3.8 s | 125.5 / 125.8 s | 3.0063 / 3.4937; 3.0096 / 3.4934 | strict pass vs session base (Δ ≤ 0) and vs pinned v1 (≤ +0.001 Å) |

Per-iteration checkpoint times attribute −2.45 s (−39%) to iteration 1; iterations 2–20 differ by −0.8 s (within spread) and base-1 had a slow start-up, so the attributable BG gain is ≈ −2.5 s (−1.9%), not the −3.3% wall difference.

## Interpretation

- The other agent's mechanism is real (the flag disables TF32), but it is not the cause. Routing CC through the batched FP32 GEMMs removes the whole gap; TF32 then adds nothing on TRPV5 (iteration 1 becomes host-bound) and ≤ 1.3× on L2 E-steps while breaking parity. The CC iteration takes a hard argmax per particle, the most error-sensitive decision in the pipeline.
- A9 is exact at the repeat floor everywhere measured and saves ≈ 127 s per TRPV5 run (≈ 7.5%) and ≈ 2.5 s on BG. RIB and HA first iterations should gain similarly (RIB v6-era it1 E-step 104.9 s vs 33.1 s at it3); unmeasured.

## Decision

Accept: default on in `opt/int5` @ `3aa22d60` (fast-forward of `wp/A9-ccgemm` onto v8), opt-out `RELION_A9_CC_BATCH=0`. TF32 for CC stays a diagnostic arm (fails parity, no gain). Before the next release: one FIX-TRPV5-50K full run for the transfer gate and the wall claim.

## Follow-up: FIX-TRPV5-50K full run (release v9)

`opt/int5` @ `3aa22d60` (build `builds/A9`), `runs/EMPIAR-10256/int5-50k-r1`, AC power: wall **1514.6 s** (v7 `bp8-50k-r1` 1702 s; v6 1981.8 s). Iteration walls from optimiser STAR mtimes: it1 34.7 s (v7 177.0 s), it2–5 48.5 / 42.9 / 43.5 / 42.4 s (v7 49.3 / 44.1 / 44.7 / 42.9 s), it1–19 sum 1300.3 s (v7 1472.3 s), final joined iteration 209.7 s (v7 225.1 s). Corrected masked FSC 0.143 / 0.5: 3.627 / 4.211 Å; vs v7 r1 Δ −0.007 / −0.0002 Å, vs v7 r2 Δ −0.014 / +0.002 Å, vs v6 Δ −0.012 / +0.005 Å: one-sided 0.10 Å gate and strict gate pass. The gain over v7 includes v8 (H8, I38-S1).
