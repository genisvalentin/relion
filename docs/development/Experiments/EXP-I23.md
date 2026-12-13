---
type: "experiment"
id: "EXP-I23"
title: "I23: integrated K1 capture/replay coverage on the default head"
issues: ["[[I23]]"]
kind: "qualification"
test_layer: "L2"
fixture_id: "FIX-BG-L2"
policy_id: "POL-GATES"
execution_state: "planned"
quality_verdict: "pass"
performance_verdict: "not-scored"
provenance: "measured"
source_shas: ["91753da68a38ea0bbcb2bfbc62070c6b9d5770ad", "da4e876f8e1d831aceff010fe0b2ce89345a6719"]
harness_shas: []
artifact_paths: ["runs/I23/build", "runs/I23/qualify-1", "runs/I23/edge-1", "runs/I23/edge-2"]
---

# I23: integrated K1 capture/replay coverage on the default head

**Issues:** [[I23]]

## Plan (predeclared before any run)

Pending.

## Run receipts

Pending.

## Comparison and conclusion

**Gate 1, capture neutrality on the default head: PASS.** In all four regimes, capture-on vs capture-off and off vs off2 give geodesic 0.000° (median/p95/max), shift 0.000 Å and significant-sample ratio 1. |ΔLL| max is 2.4e-4 (G3), 0.1 (L5, equal to the run-to-run floor), 4.9e-4 (L4) and 8.4e-5 (G2).

**Gate 2, configurations exercised: PASS (40/40 replays).**

| Regime | Replays | cfg | ksplit | T | O | O % 32 ≠ 0 | P | Bitwise vs golden |
|---|---|---|---|---|---|---|---|---|
| G3 | 8 | 50 | 1 | 21 | 36864 | no | 1860 | 8/8 |
| G2 | 8 | 50 | 1 | 21 | 4608 | no | 480 | 8/8 |
| L5 | 16 | 50 | 48 / 95 | 21 | 40–52 | yes | 13612 | 0/16 (within split-K bound) |
| L4 | 8 | 50 | 45 / 89 | 21 | 48–56 | yes | 6384 | 0/8 (within split-K bound) |

**Coverage gaps (recorded, not inferred):**
- Config 57 (T ≤ 9) and the one-shift path are **not reached** by any L2 regime, which always has T = 21. Late [[FIX-BG-L3]] iterations shrink the offset range to ≈0.84 Å at a 0.56 Å step, so small T is reachable in production.
- Signed near-zero CTF, non-unit scale and near ties appear only as they occur naturally.
- Zero oversampling is not reachable in auto-refine.

Gate 3 (synthetic mutations: T truncation to 9 and 1, orientation and pixel tails, CTF sign and scale edits, duplicated orientations for ties) addresses these, with a legacy-kernel reference arm. **Envelope rule:** a candidate must agree with integrated K1 at least as closely as K1 agrees with the legacy coarse kernel on the same inputs.

**Gate 3, synthetic edge cases: PASS (398/398 case runs).** Tool `tests/i23_edge.cu`, with runner `tests/i23_edge_all.sh` and aggregator `tests/i23_edge_summary.py` (`da4e876f`). For each of the 40 captures and each case, the tool runs K1 twice (natural config and split-K) and the original `cuda_kernel_diff2_coarse` with the production dispatch, all on identical inputs. Artifacts: `runs/I23/edge-2`.

| Case | Captures | Regimes | K1 cfg | K1 ksplit | Pass | K1~legacy max rel | K1~legacy score−min | K1~K1 max rel | K1~K1 score−min | Note |
|---|---|---|---|---|---|---|---|---|---|---|
| base | 40 | G2 G3 L4 L5 | 50 | 1–95 | 40/40 | 1.13e-06 | 0.00173 | 4.3e-07 | 0.000433 | captured call, unmodified |
| T9 | 40 | G2 G3 L4 L5 | 57 | 1–142 | 40/40 | 8.72e-07 | 0.00293 | 5.82e-07 | 0.00195 | first 9 shifts: K1 config 57 (T<=9) |
| T1 | 40 | G2 G3 L4 L5 | 57 | 1–142 | 40/40 | 6.91e-07 | 0.00586 | 3.57e-07 | 0.000977 | one shift |
| Otail | 38 | G2 G3 L4 L5 | 50 | 1–95 | 38/38 | 1.14e-06 | 0.0013 | 4.6e-07 | 0.000196 | O-7 orientations: partial tiles / legacy rest path |
| O1 | 40 | G2 G3 L4 L5 | 50 | 10–95 | 40/40 | 8.49e-07 | 0.00293 | 2.83e-07 | 0.000977 | single orientation |
| Ptail | 40 | G2 G3 L4 L5 | 50 | 1–95 | 40/40 | 1.22e-06 | 0.00152 | 5.03e-07 | 0.000118 | P-13 pixels: reduction tail |
| ctf_cutoff | 40 | G2 G3 L4 L5 | 50 | 1–95 | 40/40 | 1.25e-06 | 0.00137 | 4.34e-07 | 0.00274 | every 7th pixel: signed CTF just above/below the 1e-8 cutoff |
| corr_zero | 40 | G2 G3 L4 L5 | 50 | 1–95 | 40/40 | 1.19e-06 | 0.00045 | 4.45e-07 | 0.000376 | every 11th pixel weight exactly 0 (ctf == 0) |
| scale | 40 | G2 G3 L4 L5 | 50 | 1–95 | 40/40 | 1.27e-06 | 0.000882 | 3.12e-07 | 0.00046 | image x1.37 and weights x0.73 (non-unit scale) |
| tie | 40 | G2 G3 L4 L5 | 50 | 1–95 | 40/40 | 1.13e-06 | 0.00293 | 4.64e-07 | 0.00293 | last orientation duplicates the best one; shift 1 duplicates shift 0 |

Overall: **PASS**

Two `ctf_cutoff`-style lessons and one tie lesson came out of the iterations:
- **Weights are non-negative by construction** (`corr = Minvsigma2·CTF²·scale²`). The signed CTF enters through the image: it is divided by CTF when |CTF| > 1e-8. A first mutation with negative weights made K1 return NaN everywhere: its direct form takes `sqrt(corr/2)`, while the legacy kernel stayed finite. Negative weights are unreachable, so this is a **precondition** to state for any candidate, not a K1 defect.
- The realistic edge is signed CTF just above and just below 1e-8: image ≈1e8× larger, weight ≈1e-16. It passes with K1~legacy agreement within 1.25e-6 relative.
- **Exact ties:** which tied entry wins is decided by ≈1 ulp of rounding, even between the two production kernels (`edge-1`: 17/40 captures picked different members of the same tie group). Ties are therefore judged by tie group, not by exact argmin index (`edge-2`).

Not exercised: zero oversampling (unreachable in auto-refine), CC scoring, data-3D and ref-2D shapes. These stay on the existing CUDA path in [[A3-SINGLE]]'s scope.


Pending.
