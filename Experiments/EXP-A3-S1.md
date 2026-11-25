---
type: "experiment"
id: "EXP-A3-S1"
title: "A3 slice 1: v3 coarse kernel texture pipelining (deferred sign, float2 coords) vs default head"
issues: ["[[A3-SINGLE]]"]
kind: "comparison"
test_layer: "L3"
fixture_id: "FIX-BG-L3"
policy_id: "POL-GATES"
execution_state: "planned"
quality_verdict: "pass"
performance_verdict: "gain"
provenance: "measured"
source_shas: ["dc9ebbe6b7fddcd6a2b59dc0c858485903440f85"]
harness_shas: []
artifact_paths: ["runs/A3/ncu-k1-g3", "runs/A3/ncu-pxyf-g3", "runs/A3/qualify-1", "runs/A3/edge-1", "runs/A3/vs-head-replay", "runs/A3s1/build", "runs/A3s1/parity-1", "runs/A3s1/l3-screen-1", "runs/A3s1/l3-qualify-1"]
paired_n: 3
---

# A3 slice 1: v3 coarse kernel texture pipelining (deferred sign, float2 coords) vs default head

**Issues:** [[A3-SINGLE]]

## Plan (predeclared before any run)

Candidate `builds/A3s1` = `relion-opt-v4` (`d90621db`) + the kernel commit only (`wp/A3-s1`, no capture code). Gates: the [[I23]] contract (edge cases on all captures of a fresh campaign; replay of the 40 head captures against head goldens; L2 parity vs `builds/DEF1`), then a [[FIX-BG-L3]] screen and a 3-pair qualification vs `builds/DEF1`.

## Run receipts

Diagnosis `runs/A3/ncu-k1-g3`, `runs/A3/ncu-pxyf-g3`, `runs/A3/ktime-G3-impl{1,2}`. Contract: `runs/A3/qualify-1` (build `runs/A3/build`, `dcc310db`), `runs/A3/edge-1`, `runs/A3/vs-head-replay`. Product build `runs/A3s1/build`; `runs/A3s1/parity-1`, `runs/A3s1/l3-screen-1`, `runs/A3s1/l3-qualify-1`.

## Comparison and conclusion

**Result: qualified, merged default-on (bitwise-identical output).**
- **Contract ([[I23]]): PASS.**
  - New-build capture campaign: capture-neutral; 384/384 edge-case runs pass, with K1~legacy within the I23 envelope.
  - **Replay of all 40 head captures against head goldens: 40/40 PASS; G3/G2 16/16 bitwise identical.**
  - L2 parity vs v4: exact pass on L5/G3/L4/G2, map FSC 1.0000000.
- **Kernel:** G3 `diff2_coarse_v3_kernel` 4.37 → 3.65 ms (−16.5%), FMA pipe 38 → 47%.
- **[[FIX-BG-L3]]:**
  - Screen −1.19/−0.78%. Qualification −1.13/−0.42/−0.60%: **median −0.60%**, all 5 pairs negative, both orders.
  - Strict quality pass (max |Δ0.143| 0.0020 Å).
  - Matched E-step −0.76 to −1.55%.
- **Why the wall gain is much smaller than the kernel gain:** with two followers sharing one GPU, coarse-kernel time largely overlaps the other follower's host work. Global iterations are ≈38% of wall, and the GPU is not the critical path for much of that time.
- **Decision:** default-on under [[POL-INTEGRATION]] (a small gain with possible payoff on GPU-bound datasets such as larger particle boxes or global searches). `opt/int3` fast-forwarded to `dc9ebbe6`. No opt-out is needed, since the output is bitwise identical to the previous kernel.

Pending.

<!-- relopt:begin parity -->
| regime | ang p95 (°) | frac >1° | shift max (Å) | |Δpmax| max | |ΔLL| max | nr-sig ratio min/max | map FSC min | verdict |
|---|---|---|---|---|---|---|---|---|
| L5 | 0.000 | 0.0000 | 0.000 | 4.08e-04 | 0.100 | 1.0000/1.0000 | 1.0000000 | PASS |
| G3 | 0.000 | 0.0000 | 0.000 | 1.21e-04 | 0.000 | 1.0000/1.0000 | 1.0000000 | PASS |
| L4 | 0.000 | 0.0000 | 0.000 | 1.56e-04 | 0.001 | 1.0000/1.0000 | 1.0000000 | PASS |
| G2 | 0.000 | 0.0000 | 0.000 | 3.80e-05 | 0.000 | 1.0000/1.0000 | 1.0000000 | PASS |

Thresholds: `fixtures/thresholds_pad1.json` exact_thresholds per regime. Overall: **PASS**
<!-- relopt:end parity -->

<!-- relopt:begin edge -->
| Case | Captures | Regimes | K1 cfg | K1 ksplit | Pass | K1~legacy max rel | K1~legacy score−min | K1~K1 max rel | K1~K1 score−min | Note |
|---|---|---|---|---|---|---|---|---|---|---|
| base | 39 | G2 G3 L4 L5 | 50 | 1–95 | 39/39 | 1.33e-06 | 0.0013 | 4.65e-07 | 0.000433 | captured call, unmodified |
| T9 | 39 | G2 G3 L4 L5 | 57 | 1–142 | 39/39 | 7.75e-07 | 0.00293 | 5.38e-07 | 0.000909 | first 9 shifts: K1 config 57 (T<=9) |
| T1 | 39 | G2 G3 L4 L5 | 57 | 1–142 | 39/39 | 7.57e-07 | 0.00211 | 4.98e-07 | 0.00195 | one shift |
| Otail | 38 | G2 G3 L4 L5 | 50 | 1–95 | 38/38 | 1.22e-06 | 0.00173 | 4.56e-07 | 0.000649 | O-7 orientations: partial tiles / legacy rest path |
| O1 | 39 | G2 G3 L4 L5 | 50 | 10–95 | 39/39 | 9.33e-07 | 0.00284 | 3.33e-07 | 0.000815 | single orientation |
| Ptail | 39 | G2 G3 L4 L5 | 50 | 1–95 | 39/39 | 1.14e-06 | 0.00109 | 4.65e-07 | 0.000283 | P-13 pixels: reduction tail |
| ctf_cutoff | 39 | G2 G3 L4 L5 | 50 | 1–95 | 39/39 | 1.15e-06 | 0.00205 | 5.06e-07 | 0.00038 | every 7th pixel: signed CTF just above/below the 1e-8 cutoff |
| corr_zero | 39 | G2 G3 L4 L5 | 50 | 1–95 | 39/39 | 1.09e-06 | 0.00051 | 4.47e-07 | 0.00027 | every 11th pixel weight exactly 0 (ctf == 0) |
| scale | 39 | G2 G3 L4 L5 | 50 | 1–95 | 39/39 | 1.27e-06 | 0.000882 | 4.39e-07 | 0.000278 | image x1.37 and weights x0.73 (non-unit scale) |
| tie | 39 | G2 G3 L4 L5 | 50 | 1–95 | 39/39 | 1.22e-06 | 0.00195 | 4.65e-07 | 0.00195 | last orientation duplicates the best one; shift 1 duplicates shift 0 |

Overall: **PASS**
<!-- relopt:end edge -->

<!-- relopt:begin screen -->
Fixture `FIX-BG-L3`; control **head**, candidate **a3s1**; pinned reference `/opt/relion-opt-tools/testbed/runs/L3/baseline_pad1`.

| Pair | First | Control wall (s) | Candidate wall (s) | Δ wall | Expectations (ctl/cand) | Matched E-step Δ | FSC vs control (Δ0.143 / Δ0.5 Å) | 0.10 Å | strict |
|---|---|---|---|---|---|---|---|---|---|
| 1 | head | 167.9 | 165.9 | -1.19% | 21/21 | -1.45% (21 it) | -0.0001 / +0.0004 | PASS | PASS |
| 2 | a3s1 | 167.7 | 166.4 | -0.78% | 21/21 | -0.75% (21 it) | +0.0020 / -0.0001 | PASS | PASS |

- **Wall:** n = 2, median -0.98%, range -1.19% to -0.78%; same sign in all pairs: yes; order balanced: yes.
- **Quality:** all pairs pass 0.10 Å: yes; strict: yes; max |Δ0.143| 0.0020 Å, max |Δ0.5| 0.0004 Å.
- **Pinned reference:** every arm passes 0.10 Å vs pinned: yes.
- POL-GATES: a full-refinement performance claim needs ≥ 3 scored pairs; this has 2.
<!-- relopt:end screen -->

<!-- relopt:begin qualify -->
Fixture `FIX-BG-L3`; control **head**, candidate **a3s1**; pinned reference `/opt/relion-opt-tools/testbed/runs/L3/baseline_pad1`.

| Pair | First | Control wall (s) | Candidate wall (s) | Δ wall | Expectations (ctl/cand) | Matched E-step Δ | FSC vs control (Δ0.143 / Δ0.5 Å) | 0.10 Å | strict |
|---|---|---|---|---|---|---|---|---|---|
| 1 | head | 168.7 | 166.8 | -1.13% | 21/21 | -1.55% (21 it) | -0.0010 / +0.0004 | PASS | PASS |
| 2 | a3s1 | 166.9 | 166.2 | -0.42% | 21/21 | -0.76% (21 it) | -0.0000 / -0.0002 | PASS | PASS |
| 3 | head | 166.6 | 165.6 | -0.60% | 21/21 | -1.05% (21 it) | +0.0002 / -0.0002 | PASS | PASS |

- **Wall:** n = 3, median -0.60%, range -1.13% to -0.42%; same sign in all pairs: yes; order balanced: yes.
- **Quality:** all pairs pass 0.10 Å: yes; strict: yes; max |Δ0.143| 0.0010 Å, max |Δ0.5| 0.0004 Å.
- **Pinned reference:** every arm passes 0.10 Å vs pinned: yes.
<!-- relopt:end qualify -->

