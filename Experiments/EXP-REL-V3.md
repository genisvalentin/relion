---
type: "experiment"
id: "EXP-REL-V3"
title: "relion-opt-v3 release qualification: v2 + compiler fixes (I54, I55) vs v2"
issues: ["[[I54]]"]
kind: "comparison"
test_layer: "L3"
fixture_id: "FIX-BG-L3"
policy_id: "POL-GATES"
execution_state: "planned"
quality_verdict: "pass"
performance_verdict: "gain"
provenance: "measured"
source_shas: ["7f4a018db1bdafdab9ca10ceebf6009350329903"]
harness_shas: []
artifact_paths: ["runs/RELV3/build", "runs/RELV3/parity-1", "runs/RELV3/l3-qualify-1"]
paired_n: 3
---

# relion-opt-v3 release qualification: v2 + compiler fixes (I54, I55) vs v2

**Issues:** [[I54]]

## Plan (predeclared before any run)

User direction (2026-11-25): v3 = the compiler fixes alone on v2, v4 = the runtime features. `rel/v3` = `relion-opt-v2` + cherry-picks of `987c84d1` (I54), `146333d3` and `d90621db` (I55). It differs from v2 only in `cmake/BuildTypes.cmake` and `CMakeLists.txt`, which are identical to `d90621db`. This combination was untested, so it gets a full release qualification: build with plain CMake defaults (`-O3` and `-march=x86-64-v3` verified in `flags.make`), L2 parity vs the v2 build `builds/I52`, then 3 [[FIX-BG-L3]] pairs vs v2.

## Run receipts

`runs/RELV3/build`; `runs/RELV3/parity-1` (control provenance in `off_build.txt`; scored with the `DEF1` worktree scorer because the v2-based branch has no `tests/`); `runs/RELV3/l3-qualify-1`.

## Comparison and conclusion

**Result: qualified; tagged `relion-opt-v3`.** L2 parity vs v2 is exact on L5/G3/L4/G2 (map FSC 1.0000000). [[FIX-BG-L3]] wall **−21.25/−19.67/−19.62%, median −19.67%** (≈233 s → ≈186 s), matched E-step −22.2 to −24.0%; strict quality pass (max |Δ0.143| 0.0030 Å).

Pending.

<!-- relopt:begin parity -->
| regime | ang p95 (°) | frac >1° | shift max (Å) | |Δpmax| max | |ΔLL| max | nr-sig ratio min/max | map FSC min | verdict |
|---|---|---|---|---|---|---|---|---|
| L5 | 0.000 | 0.0000 | 0.000 | 4.08e-04 | 0.100 | 1.0000/1.0000 | 1.0000000 | PASS |
| G3 | 0.000 | 0.0000 | 0.000 | 1.21e-04 | 0.000 | 1.0000/1.0000 | 1.0000000 | PASS |
| L4 | 0.000 | 0.0000 | 0.000 | 2.02e-04 | 0.001 | 1.0000/1.0000 | 1.0000000 | PASS |
| G2 | 0.000 | 0.0000 | 0.000 | 2.90e-05 | 0.000 | 1.0000/1.0000 | 1.0000000 | PASS |

Thresholds: `fixtures/thresholds_pad1.json` exact_thresholds per regime. Overall: **PASS**
<!-- relopt:end parity -->

<!-- relopt:begin qualify -->
Fixture `FIX-BG-L3`; control **v2**, candidate **v3**; pinned reference `/opt/relion-opt-tools/testbed/runs/L3/baseline_pad1`.

| Pair | First | Control wall (s) | Candidate wall (s) | Δ wall | Expectations (ctl/cand) | Matched E-step Δ | FSC vs control (Δ0.143 / Δ0.5 Å) | 0.10 Å | strict |
|---|---|---|---|---|---|---|---|---|---|
| 1 | v2 | 233.9 | 184.2 | -21.25% | 21/21 | -23.97% (21 it) | -0.0000 / -0.0000 | PASS | PASS |
| 2 | v3 | 233.4 | 187.5 | -19.67% | 21/21 | -22.36% (21 it) | +0.0016 / -0.0001 | PASS | PASS |
| 3 | v2 | 232.4 | 186.8 | -19.62% | 21/21 | -22.24% (21 it) | -0.0030 / -0.0002 | PASS | PASS |

- **Wall:** n = 3, median -19.67%, range -21.25% to -19.62%; same sign in all pairs: yes; order balanced: yes.
- **Quality:** all pairs pass 0.10 Å: yes; strict: yes; max |Δ0.143| 0.0030 Å, max |Δ0.5| 0.0002 Å.
- **Pinned reference:** every arm passes 0.10 Å vs pinned: yes.
<!-- relopt:end qualify -->

