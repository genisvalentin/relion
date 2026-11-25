---
type: "experiment"
id: "EXP-I54"
title: "I54: -O3 host code for nvcc translation units (parity, L3 screen and qualification)"
issues: ["[[I54]]"]
kind: "comparison"
test_layer: "L3"
fixture_id: "FIX-BG-L3"
policy_id: "POL-GATES"
execution_state: "planned"
quality_verdict: "pass"
performance_verdict: "gain"
provenance: "measured"
source_shas: ["987c84d191be96fcc75084a3b42ad7c4ecfe5f02"]
harness_shas: []
artifact_paths: ["runs/I54/build", "runs/I54/parity-1", "runs/I54/l3-screen-1", "runs/I54/l3-qualify-1"]
paired_n: 3
---

# I54: -O3 host code for nvcc translation units (parity, L3 screen and qualification)

**Issues:** [[I54]]

## Plan (predeclared before any run)

See [[I54]] Work package: cross-binary, control = merged head `builds/Q5b` (`src/` identical to `opt/int3` @ `0542a97a`, built with the testbed nvcc flags, no `-O`); candidate = `builds/I54` (`987c84d1`, CMake default flags, `-O3`). Gates: build → L2 parity → L3 screen (2 pairs) → 3-pair qualification. Scope strictly `-O3` on nvcc host flags (user direction).

## Run receipts

`runs/I54/build` (receipt), `runs/I54/parity-1`, `runs/I54/l3-screen-1`, `runs/I54/l3-qualify-1` (harness `bench/harness` @ `b403bc5d`).

## Comparison and conclusion

**Result: qualified gain, merged as default.** [[FIX-BG-L3]], 3 cross-binary pairs vs the merged head: wall **−19.51/−21.42/−21.53%, median −21.42%** (≈223 s → ≈176 s); matched E-step −22.3 to −24.4%. Same sign in all pairs, both orders. Strict quality pass on every arm vs control and pinned reference (max |Δ0.143| 0.0012 Å). The 2-pair screen agreed (median −21.28%).

L2 parity: poses and significant counts identical, map FSC 1.0000000 on L5/G3/L4/G2. As expected, host `-O3` without `-ffast-math`/`-march` does not change the arithmetic.

**Merged:** `opt/int3` fast-forwarded to `452f70e3` (functional change `987c84d1`, `cmake/BuildTypes.cmake` only). Scope is strictly `-O3` on nvcc host flags, per user direction. Upstream Release builds have the same defect, so the fix applies to ordinary RELION GPU builds.

Pending.

<!-- relopt:begin parity -->
| regime | ang p95 (°) | frac >1° | shift max (Å) | |Δpmax| max | |ΔLL| max | nr-sig ratio min/max | map FSC min | verdict |
|---|---|---|---|---|---|---|---|---|
| L5 | 0.000 | 0.0000 | 0.000 | 4.16e-04 | 0.100 | 1.0000/1.0000 | 1.0000000 | PASS |
| G3 | 0.000 | 0.0000 | 0.000 | 8.00e-05 | 0.000 | 1.0000/1.0000 | 1.0000000 | PASS |
| L4 | 0.000 | 0.0000 | 0.000 | 2.11e-04 | 0.001 | 1.0000/1.0000 | 1.0000000 | PASS |
| G2 | 0.000 | 0.0000 | 0.000 | 3.50e-05 | 0.000 | 1.0000/1.0000 | 1.0000000 | PASS |

Thresholds: `fixtures/thresholds_pad1.json` exact_thresholds per regime. Overall: **PASS**
<!-- relopt:end parity -->

<!-- relopt:begin screen -->
Fixture `FIX-BG-L3`; control **head**, candidate **o3**; pinned reference `/opt/relion-opt-tools/testbed/runs/L3/baseline_pad1`.

| Pair | First | Control wall (s) | Candidate wall (s) | Δ wall | Expectations (ctl/cand) | Matched E-step Δ | FSC vs control (Δ0.143 / Δ0.5 Å) | 0.10 Å | strict |
|---|---|---|---|---|---|---|---|---|---|
| 1 | head | 224.8 | 176.4 | -21.53% | 21/21 | -24.43% (21 it) | -0.0008 / -0.0003 | PASS | PASS |
| 2 | o3 | 223.4 | 176.4 | -21.04% | 21/21 | -23.99% (21 it) | -0.0014 / +0.0001 | PASS | PASS |

- **Wall:** n = 2, median -21.28%, range -21.53% to -21.04%; same sign in all pairs: yes; order balanced: yes.
- **Quality:** all pairs pass 0.10 Å: yes; strict: yes; max |Δ0.143| 0.0014 Å, max |Δ0.5| 0.0003 Å.
- **Pinned reference:** every arm passes 0.10 Å vs pinned: yes.
- POL-GATES: a full-refinement performance claim needs ≥ 3 scored pairs; this has 2.
<!-- relopt:end screen -->

<!-- relopt:begin qualify -->
Fixture `FIX-BG-L3`; control **head**, candidate **o3**; pinned reference `/opt/relion-opt-tools/testbed/runs/L3/baseline_pad1`.

| Pair | First | Control wall (s) | Candidate wall (s) | Δ wall | Expectations (ctl/cand) | Matched E-step Δ | FSC vs control (Δ0.143 / Δ0.5 Å) | 0.10 Å | strict |
|---|---|---|---|---|---|---|---|---|---|
| 1 | head | 221.9 | 178.6 | -19.51% | 21/21 | -22.32% (21 it) | -0.0000 / +0.0001 | PASS | PASS |
| 2 | o3 | 223.2 | 175.4 | -21.42% | 21/21 | -24.25% (21 it) | +0.0000 / -0.0002 | PASS | PASS |
| 3 | head | 223.9 | 175.7 | -21.53% | 21/21 | -24.44% (21 it) | +0.0012 / -0.0002 | PASS | PASS |

- **Wall:** n = 3, median -21.42%, range -21.53% to -19.51%; same sign in all pairs: yes; order balanced: yes.
- **Quality:** all pairs pass 0.10 Å: yes; strict: yes; max |Δ0.143| 0.0012 Å, max |Δ0.5| 0.0002 Å.
- **Pinned reference:** every arm passes 0.10 Å vs pinned: yes.
<!-- relopt:end qualify -->

