---
type: "experiment"
id: "EXP-A8-RESCORE"
title: "A8: is exact rescoring of the TF32 coarse cross term needed? Error census, L2 parity, TRPV5 iteration 2, BG L3"
issues: ["[[A8]]", "[[A0]]", "[[I50]]"]
kind: "comparison"
test_layer: "L2"
fixture_id: "FIX-BG-L3"
policy_id: "POL-GATES"
execution_state: "complete"
quality_verdict: "mixed (L3 gates pass; L2 parity and the M2 screen fail)"
performance_verdict: "broad global iterations only (TRPV5 it2 -3.3%); BG L3 within spread"
provenance: "measured"
source_shas: ["d6387bd4d2388369ddde3fe7e7dc168ab0583678"]
harness_shas: []
artifact_paths: ["runs/A8"]
---

# A8 — is exact rescoring of TF32 coarse scores needed?

**Issues:** [[A8]] (the question), [[A0]] (the rescoring under test), [[I50]] (M2 gate for reduced-precision significance). Prompted by the user's hypothesis (2026-12-04): rescoring brings nothing when the posterior is broad (errors cancel) or sharp (the signal is numerically strong).

## Setup

- Build `builds/A8` = `relion-opt-v8` + `wp/A8-norescore` @ `d6387bd4`: one env switch, default off. `RELION_A8_NORESCORE=1` keeps the TF32 cross term for every [[A2]] batch and skips all rescoring and the FP32 speed policy. Same binary for every arm; RTX 2000 Ada (sm_89), CUDA 13.2, AC power throughout.
- Arms: **t30** = v8 default (TF32 + exact W = 30 window + FP32 fallback policy); **tn** = no rescoring; **f** = `RELION_A0_TF32=0` (FP32 GEMM + near-minimum rescoring, the pre-A0 path). Census only: **d** = exact direct form for every entry (`RELION_A0_TF32=0 RELION_A2_RESCORE_WINDOW=1e30`), **fn** = `RELION_A2_RESCORE=0` (FP32 expanded form, no rescoring).
- Scripts in `runs/A8`: `seq_a8.sh` (campaign), `census.py` (per-particle analysis of dumped coarse slices, `RELION_A2_DUMP_DIR`), `tf32_round.cu` (conversion probe), `pose_changes.py`, `cmp_pair.sh`.

## Results

### 1. TF32 conversion on sm_89 (cuBLAS `CUBLAS_COMPUTE_32F_FAST_TF32`)

Round-to-nearest, not truncation: the probe a = 1 + 2^-11 + 2^-13 becomes 1 + 2^-10. In a production-shaped GEMM (168 × 4608 × 2048) the error relative to Σ|ab| is: zero-mean operands mean −2e-8, rms 7.7e-6, max 3.2e-5; positive operands mean −2.6e-5 (a uniform shrink, consistent with round-toward-zero accumulation). The worst-case bound used by A0's window is 3.9e-3, i.e. 150–500× pessimistic.

### 2. Census of coarse scores

1,000 particles per L2 regime and 1,200 of TRPV5 iteration 2; reference = arm d; weights without priors; significant set = 0.999 of the cumulative mass (`adaptive_fraction`).

| regime (coarse pmax median, set size) | TF32 error in sig. set rms / max (nats) | particles whose set changes | max dropped mass | best coarse pose changed | FP32 without rescoring: max error / set changes |
|---|---|---|---|---|---|
| G3 beta-gal global (0.995, 2) | 1.7e-3 / 0.050 | 2 | 8.8e-4 | 1 | 1.6e-3 / 0 |
| RG3 ribosome global (0.958, 3) | 4.5e-3 / 0.043 | 4 | 7.1e-4 | 0 | 1.2e-3 / 0 |
| RE2 ribosome early, broad (0.298, 91) | 5.8e-3 / 0.049 | 232 | 2.5e-4 | 1 | 1.8e-4 / 1 |
| TRPV5-50K iteration 2 (0.380, 48) | 4.1e-3 / 0.034 | 80 | 1.7e-4 | 0 | 2.4e-4 / 0 |

By posterior breadth (RE2): pmax < 0.05 → 4.9 set changes per particle, median flipped mass 2e-6 (the errors cancel); pmax > 0.5 → 0.1 changes per particle, but up to 5e-4 of the mass each. M2 screen ([[I50]]: Jaccard ≥ 0.999, dropped mass ≤ 1e-4, ≤ 20% extra samples): tn **fails** on every regime (Jaccard and dropped mass); fn passes on G3, RG3 and TRPV5 (identical sets) and changes one particle on RE2.

### 3. L2 parity (`runs/A8/parity`; sub1000, `relion_refine` j4, 2 reps interleaved)

| regime | tn vs t30: poses changed | max abs ΔLL | max Δpmax | nsig changed | map FSC min | floors t30 r1–r2 and tn r1–r2 |
|---|---|---|---|---|---|---|
| G3 | 1 (179.9°) | 5.89 | 0.049 | 2 | 0.99931 | identical poses, FSC 1.0 |
| RG3 | 3 (≤ 5.0°, 3.0 Å) | 11.5 | 0.35 | 1 | 0.99935 | identical poses, FSC 1.0 |
| RE2 | 0 | 0.072 | 0.012 | 155 | 0.9999999 | identical poses, FSC 1.0 |

f vs t30 gives identical poses (A0 is exact near the minimum by construction). The changed particles are the same in both tn repeats (deterministic), and 3 of 4 end at a lower log-likelihood (G3 #863 −5.89; RG3 #456 −11.47, #466 −2.96, #925 +5.06): the better region sat at the coarse 0.999-mass edge and was not fine-sampled.

E-step (s, rep1 / rep2): G3 t30 1.75 / 1.83, tn 1.72 / 1.82, f 2.89 / 2.90; RG3 t30 2.16 / 2.05, tn 2.00 / 2.05, f 2.70 / 2.74; RE2 t30 1.92 / 1.84, tn 1.88 / 1.95, f 1.93 / 1.93. Dropping rescoring gains nothing; TF32 itself is the 1.6× on G3.

### 4. FIX-TRPV5-50K iteration 2 (broad, global order 2)

Replays from a v8 trunk checkpoint at it001 (`runs/A8/trpv5`; trunk it0–it1 167.2 s).
- Wall: t30 53.7 / 53.2 s, tn 51.6 / 51.8 s (**−3.3%**). The default path used the FP32 policy for 1,348 / 3,120 and 1,203 / 3,129 batches (ranks 1 / 2).
- nsys, rank 1 kernel time 14.57 → 13.42 s: A2 rescore kernels 0.93 → 0 s (6.4% of kernel time), GEMMs 0.56 → 0.39 s, all other kernels unchanged. The GPU is busy ≈ 27% of the iteration (host-bound).
- Poses (50k particles): floor t30 r1–r2 frac > 1° 0.0000 (max 11.3°, max abs ΔLL 0.77, because the FP32/TF32 policy switch depends on thread timing); tn r1–r2 identical; tn vs t30 frac > 1° 0.0002 (≈ 10 particles, max 174°), max abs ΔLL 1.66, nsig ratio 0.89–1.17, half-1 map FSC min 0.999984.

### 5. FIX-BG-L3 (full auto-refine; warm-up discarded, then t30 / tn / tn / t30)

| arm | wall | masked 0.143 / 0.5 Å | Δ vs session t30-1 | Δ vs pinned v1 |
|---|---|---|---|---|
| t30-1 | 131.1 s | 3.0067 / 3.4944 | reference | −0.002 / −0.001, strict pass |
| tn-1 | 130.5 s | 3.0113 / 3.4930 | +0.005 / −0.001, strict pass | +0.003 / −0.002, strict pass |
| tn-2 | 129.5 s | 3.0117 / 3.4943 | +0.005 / −0.000, strict pass | +0.003 / −0.001, strict pass |
| t30-2 | 129.9 s | 3.0097 / 3.4934 | +0.003 / −0.001, strict pass | +0.001 / −0.002, strict pass |

Mean wall t30 130.5 s, tn 130.0 s (−0.4%, within spread).

## Interpretation

- **Broad posteriors (the user's first case): confirmed.** Errors of ~0.005 nats move many significance-edge entries, but those carry ~1e-6 of the mass; no pose changes on RE2, ≈ 10 of 50,000 on TRPV5 iteration 2, maps within 2e-5 in FSC.
- **Sharp posteriors (second case): mostly, not always.** For 99.6–99.8% of particles the edge is far from any error. For the rest a second region sits within ~0.05 nats of the coarse 0.999-mass edge, and the error decides whether it is fine-sampled. These flips are deterministic and mostly lose likelihood, so L2 parity fails.
- **The payoff is small.** Rescoring costs nothing measurable where posteriors are sharp (G3, RG3, BG L3) and ~6% of GPU kernel time (≈ 3% of wall) in the broadest global iteration measured (TRPV5 iteration 2), where the window overflows and forces whole-slice rescoring plus the FP32 fallback. Estimated ceiling ≈ 1–1.5% of a TRPV5 run.
- FP32 expanded scores without near-minimum direct rescoring had maximum errors ≤ 2e-3 nats here. The significant set was unchanged except for one RE2 particle (see the census). This is not evidence that FP32 likelihood rescoring is redundant; the separate norm and cross-term arithmetic can lose relative accuracy near the minimum even without TF32. The campaign did not establish a speed benefit from removing the FP32 guard.

## Decision

Keep exact rescoring as the default; [[A8]] closed (reject). Dropping it fails M2 and L2 parity for a ≤ 1.5% ceiling. Parked variant: breadth-adaptive rescoring, which rescores exactly when the list does not overflow (the sharp case) and skips whole-slice rescoring plus the FP32 fallback when it overflows (the broad case, where errors cancel). Revisit only if [[H7]] makes the global iterations GPU-bound, through [[I50]].
