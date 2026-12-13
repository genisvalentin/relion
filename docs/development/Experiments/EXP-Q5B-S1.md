---
type: "experiment"
id: "EXP-Q5B-S1"
title: "Q5b slice 1: fused significance finalisation (parity, engagement, L3 screen)"
issues: ["[[Q5b]]"]
kind: "comparison"
test_layer: "L3"
fixture_id: "FIX-BG-L3"
policy_id: "POL-GATES"
execution_state: "planned"
quality_verdict: "pass"
performance_verdict: "gain"
provenance: "measured"
source_shas: ["8abcd77f813ddf14c3e6f3acd19bef328e96527d"]
harness_shas: []
artifact_paths: ["runs/Q5b/build", "runs/Q5b/parity-1", "runs/Q5b/calls-1", "runs/Q5b/l3-screen-1", "runs/Q5b/l3-qualify-1", "runs/Q5b/l3-vs-v2-1"]
paired_n: 3
---

# Q5b slice 1: fused significance finalisation (parity, engagement, L3 screen)

**Issues:** [[Q5b]]

## Plan (predeclared before any run)

Change: [[Q5b]] slice 1 (design Q5-5), branch `wp/Q5b-sigfinal` @ `8abcd77f` from v2 `c1424c86`. Same-binary control `RELION_SIGFINAL=0`. Gates in order:
1. native build;
2. L2 parity, off vs on, on L5/G3/L4/G2 within `fixtures/thresholds_pad1.json` exact_thresholds;
3. engagement: CUPTI copy counts −6 D2H and −2 H2D per particle;
4. [[FIX-BG-L3]] screen of 2 alternating pairs with the FSC gate;
5. ≥ 3 pairs before any claim.

Stop on parity failure, or if the screen is within the ~0.4% spread.

## Run receipts

- **Build** `builds/Q5b`: source `8abcd77f` (clean), Benchmarking, CUDA 13.2, native sm_89 (6 cubins), `executables.sha256`.
- **Parity** `runs/Q5b/parity-1` (`tests/q5b_parity.sh` @ `0542a97a`).
- **Engagement** `runs/Q5b/calls-1`: L5 under `nsys -t cuda`, counting only, not timing.
- **Screen** `runs/Q5b/l3-screen-1` (`bench/harness` `l3_pairs.sh`).

## Comparison and conclusion

**Gate 1 (build): PASS.**

**Gate 2 (L2 parity): PASS** in all four regimes. Poses and shifts are identical (all 0.000); `rlnNrOfSignificantSamples` matches for every particle (ratio exactly 1); map FSC is 1.0000000. The remaining |Δpmax| ≤ 4.1e-4 is at the same-code repeat floor (4.5e-4, L5), from atomics upstream. Table below.

**Gate 3 (engagement): PASS.** CUPTI copy records on L5 (1,000 particles): D2H 19,003 → 13,005 (−6.0 per particle), H2D 35,039 → 33,041 (−2.0 per particle), matching the design. The path engages; no silent fallback.

**Gate 4 (L3 screen, 2 pairs): PASS on quality, faster in both pairs.** Wall −0.34% and −3.19% (matched E-step −0.96% and −3.86%); every arm passes the 0.10 Å gate against its control and the pinned reference, and is strict-pass.

The size is uncertain. Pair 2's control (244.2 s) is ~8 s slower than the other three runs (235.3–236.4 s), and pair 1 alone is within the ~0.4% spread. Per the plan, a fresh 3-pair qualification (`runs/Q5b/l3-qualify-1`) follows before any claim. The screen table is below.

**Gate 5 (same-binary qualification, 3 pairs): faster in all pairs, quality pass.** Wall −2.05/−3.78/−5.27% (median **−3.78%**), matched E-step −2.58/−4.62/−6.06%; strict-pass, max |Δ0.143| 0.0005 Å. Across all 5 same-binary pairs the sign is negative every time.

**Caveat, checked next.** The fused-path arms are tight (233.6–236.4 s), while the switched-off arms vary 236.1–246.6 s and are slower than historical v2 runs (234–235 s). Either the original path's extra blocking syncs expose it to host jitter (a genuine effect), or the off path in this binary is slower than v2 (an artifact). Since the claim must be new default vs v2 default, a cross-binary run follows: `runs/Q5b/l3-vs-v2-1`, 3 pairs, `builds/I52` vs `builds/Q5b`, harness `68e86aec` (setup fix `14535100`).

**Cross-binary qualification vs v2 (3 pairs): PASS, gain established.** v2 `builds/I52` (source `589e29a5`, `src/` identical to tag `relion-opt-v2`) vs new default `builds/Q5b` (`8abcd77f`): wall **−3.25/−3.85/−3.34%, median −3.34%**, same sign in all pairs, both orders; matched E-step −2.42/−4.34/−4.12%. Every arm is strict-pass at 0.10 Å against its control and the pinned reference (max |Δ0.143| 0.0031 Å, |Δ0.5| 0.0011 Å). The v2 arms (233.5–239.8 s) match historical v2, so the gain is real, not an artifact of the switched-off path.

**Decision: merged as default** into `opt/int3` (fast-forward to `0542a97a`) under [[POL-INTEGRATION]]: correctness gates pass, the same-binary fallback is `RELION_SIGFINAL=0`, and the qualified tree is exactly the merged tree. Scope: CUDA builds; HIP/SYCL/CPU unchanged. Not yet in a release ([[06-Releases]] Unreleased).

<!-- relopt:begin parity -->
| regime | ang p95 (°) | frac >1° | shift max (Å) | |Δpmax| max | |ΔLL| max | nr-sig ratio min/max | map FSC min | verdict |
|---|---|---|---|---|---|---|---|---|
| L5 | 0.000 | 0.0000 | 0.000 | 4.08e-04 | 0.000 | 1.0000/1.0000 | 1.0000000 | PASS |
| G3 | 0.000 | 0.0000 | 0.000 | 1.16e-04 | 0.000 | 1.0000/1.0000 | 1.0000000 | PASS |
| L4 | 0.000 | 0.0000 | 0.000 | 1.23e-04 | 0.001 | 1.0000/1.0000 | 1.0000000 | PASS |
| G2 | 0.000 | 0.0000 | 0.000 | 4.60e-05 | 0.000 | 1.0000/1.0000 | 1.0000000 | PASS |

Thresholds: `fixtures/thresholds_pad1.json` exact_thresholds per regime. Overall: **PASS**
<!-- relopt:end parity -->

<!-- relopt:begin screen -->
Fixture `FIX-BG-L3`; control **off**, candidate **on**; pinned reference `/opt/relion-opt-tools/testbed/runs/L3/baseline_pad1`.

| Pair | First | Control wall (s) | Candidate wall (s) | Δ wall | Expectations (ctl/cand) | Matched E-step Δ | FSC vs control (Δ0.143 / Δ0.5 Å) | 0.10 Å | strict |
|---|---|---|---|---|---|---|---|---|---|
| 1 | off | 236.1 | 235.3 | -0.34% | 21/21 | -0.96% (21 it) | +0.0011 / +0.0003 | PASS | PASS |
| 2 | on | 244.2 | 236.4 | -3.19% | 21/21 | -3.86% (21 it) | -0.0021 / -0.0002 | PASS | PASS |

- **Wall:** n = 2, median -1.77%, range -3.19% to -0.34%; same sign in all pairs: yes; order balanced: yes.
- **Quality:** all pairs pass 0.10 Å: yes; strict: yes; max |Δ0.143| 0.0021 Å, max |Δ0.5| 0.0003 Å.
- **Pinned reference:** every arm passes 0.10 Å vs pinned: yes.
- POL-GATES: a full-refinement performance claim needs ≥ 3 scored pairs; this has 2.
<!-- relopt:end screen -->

<!-- relopt:begin qualify -->
Fixture `FIX-BG-L3`; control **off**, candidate **on**; pinned reference `/opt/relion-opt-tools/testbed/runs/L3/baseline_pad1`.

| Pair | First | Control wall (s) | Candidate wall (s) | Δ wall | Expectations (ctl/cand) | Matched E-step Δ | FSC vs control (Δ0.143 / Δ0.5 Å) | 0.10 Å | strict |
|---|---|---|---|---|---|---|---|---|---|
| 1 | off | 239.1 | 234.2 | -2.05% | 21/21 | -2.58% (21 it) | +0.0004 / +0.0003 | PASS | PASS |
| 2 | on | 243.7 | 234.5 | -3.78% | 21/21 | -4.62% (21 it) | +0.0005 / -0.0001 | PASS | PASS |
| 3 | off | 246.6 | 233.6 | -5.27% | 21/21 | -6.06% (21 it) | +0.0002 / +0.0004 | PASS | PASS |

- **Wall:** n = 3, median -3.78%, range -5.27% to -2.05%; same sign in all pairs: yes; order balanced: yes.
- **Quality:** all pairs pass 0.10 Å: yes; strict: yes; max |Δ0.143| 0.0005 Å, max |Δ0.5| 0.0004 Å.
- **Pinned reference:** every arm passes 0.10 Å vs pinned: yes.
<!-- relopt:end qualify -->

<!-- relopt:begin vs-v2 -->
Fixture `FIX-BG-L3`; control **v2**, candidate **q5b**; pinned reference `/opt/relion-opt-tools/testbed/runs/L3/baseline_pad1`.

| Pair | First | Control wall (s) | Candidate wall (s) | Δ wall | Expectations (ctl/cand) | Matched E-step Δ | FSC vs control (Δ0.143 / Δ0.5 Å) | 0.10 Å | strict |
|---|---|---|---|---|---|---|---|---|---|
| 1 | v2 | 239.8 | 232.0 | -3.25% | 21/21 | -2.42% (21 it) | -0.0031 / -0.0011 | PASS | PASS |
| 2 | q5b | 233.9 | 224.9 | -3.85% | 21/21 | -4.34% (21 it) | +0.0017 / +0.0000 | PASS | PASS |
| 3 | v2 | 233.5 | 225.7 | -3.34% | 21/21 | -4.12% (21 it) | +0.0001 / +0.0003 | PASS | PASS |

- **Wall:** n = 3, median -3.34%, range -3.85% to -3.25%; same sign in all pairs: yes; order balanced: yes.
- **Quality:** all pairs pass 0.10 Å: yes; strict: yes; max |Δ0.143| 0.0031 Å, max |Δ0.5| 0.0011 Å.
- **Pinned reference:** every arm passes 0.10 Å vs pinned: yes.
<!-- relopt:end vs-v2 -->

