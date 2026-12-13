---
type: "experiment"
id: "EXP-D2-S4-SHADOW"
title: "D2 slice 4 shadow: particle votes on the slice-3 BG and HA trajectories"
issues: ["[[D2]]"]
kind: "diagnostic"
test_layer: "L3"
fixture_id: "FIX-BG-L3"
policy_id: "POL-GATES"
execution_state: "planned"
quality_verdict: "n/a"
performance_verdict: "n/a"
provenance: "measured"
source_shas: ["c3533cb38ab14ee1937883ad6cf7f408dc5fb293"]
harness_shas: []
artifact_paths: ["runs/D2/s4-shadow", "runs/D2/s3-bg-1", "runs/D2/s3-ha-1"]
---

# D2 slice 4 shadow: particle votes on the slice-3 BG and HA trajectories

**Issues:** [[D2]]

## Plan (predeclared before any run)

[[D2]] slice 4, step 1 (shadow). Offline, on the saved per-iteration `data.star` of the slice-3 control trajectories: BG `runs/D2/s3-bg-1/default` (N = 4501, D2) and HA `runs/D2/s3-ha-1/gate-pose` (N = 50000, C3). Tool: `tests/d2s4_shadow.py` (harness `e7a849a3`); criteria are predeclared in its header before any alternative vote was evaluated.
- **Change statistic:** per-particle d_i is RELION's symmetry-aware `calculateAngularDistance`.
- **Settled test:** V(t) > 0.85·V(t−1) at the same order, as in slice 3.
- **Votes:** (a) equal weight (control); (b′) pmax-weighted, the cheapest sharp-posterior proxy of κ, *not* κ itself, with floor N_eff ≥ max(1000, 0.01N); (c) [[R1]] exclusion of particles with d > 2× the HEALPix step in both t−1 and t−2, with complement ≥ max(1000, 0.5N).
- **Targets:** BG t=5 SETTLED; HA t=9 falling.

## Run receipts

`runs/D2/s4-shadow/{bg,ha}.json`. No new refinement run; diagnostics only.

## Comparison and conclusion

**Control check:** V_a reproduces RELION's logged "Changes in angles" at every update. Vote (a) reproduces the slice-3 decisions: BG settles at t=6, HA order 3 at t=10.

**Decision at the targets (← rows):**
- **(a)** BG 0.828 is falling, so it does not advance.
- **(b′)** BG 0.817 is falling. Weighting by posterior sharpness moves BG *away* from settling (HA 0.796 → 0.783). An instrumented κ run is therefore not justified: κ also favours sharp posteriors, so it is unlikely to flip BG.
- **(c)** BG 0.857 settles, but HA 0.968 also settles. **Unsafe:** on HA it calls every global update from t=4 on settled because it excludes a large cohort (13,648 of 50,000 particles at t=4, 5,592 at t=8). This manufactures convergence by dropping difficult particles, which D2 explicitly forbids.
- Effective-sample floors are met everywhere, so no "use slice 3" fallback was triggered.

**Outcome per the slice-4 gate:** no candidate advances at the BG checkpoint while holding at HA's. **Slice 4 is parked; slice 3 is retained.**

**Post-hoc observation (not a candidate, not predeclared):**
- Under (a), the two checkpoints are separated only by a narrow ratio window: BG 0.828 vs HA 0.796, i.e. δ ≈ 0.18 instead of 0.15.
- Both fixtures informed this, so it would be a threshold fit. It may be screened only against an independent trajectory, the slice-3 [[FIX-RIB-30K]] run in progress. A 0.03 margin is not a safety argument.

Pending.

<!-- relopt:begin shadow -->
| Fixture | t | order | V_a (°) | (a) ratio / vote | (b′) ratio / vote | N_eff (b′) | (c) excluded | (c) ratio / vote |
|---|---|---|---|---|---|---|---|---|
| BG | 4 | 2 | 6.244 | 0.290 / falling | 0.296 / falling | 3823 | 612 | 0.392 / falling |
| BG | 5 **←** | 2 | 5.171 | 0.828 / falling | 0.817 / falling | 4307 | 19 | 0.857 / SETTLED |
| BG | 6 | 2 | 5.213 | 1.008 / SETTLED | 1.011 / SETTLED | 4396 | 10 | 1.021 / SETTLED |
| BG | 8 | 3 | 2.468 | 0.668 / falling | 0.668 / falling | 4207 | 10 | 0.685 / falling |
| BG | 9 | 3 | 2.390 | 0.968 / SETTLED | 0.966 / SETTLED | 4327 | 1 | 0.973 / SETTLED |
| HA | 4 | 2 | 17.681 | 0.546 / falling | 0.501 / falling | 35317 | 13648 | 0.980 / SETTLED |
| HA | 5 | 2 | 13.781 | 0.779 / falling | 0.749 / falling | 41959 | 4081 | 1.025 / SETTLED |
| HA | 6 | 2 | 16.567 | 1.202 / SETTLED | 1.201 / SETTLED | 44053 | 1890 | 1.375 / SETTLED |
| HA | 8 | 3 | 10.335 | 0.675 / falling | 0.596 / falling | 41661 | 5592 | 1.131 / SETTLED |
| HA | 9 **←** | 3 | 8.225 | 0.796 / falling | 0.783 / falling | 44173 | 2368 | 0.968 / SETTLED |
| HA | 10 | 3 | 7.350 | 0.894 / SETTLED | 0.901 / SETTLED | 45412 | 1728 | 1.021 / SETTLED |
<!-- relopt:end shadow -->

