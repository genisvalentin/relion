---
type: "experiment"
id: "EXP-D0-FORK-BG"
title: "D0 step 2 forks on beta-gal L3: forced advance after it05; --ini_high 30"
issues: ["[[D0]]"]
kind: "comparison"
test_layer: "L3"
fixture_id: "FIX-BG-L3"
policy_id: "POL-GATES"
execution_state: "planned"
quality_verdict: "pass"
performance_verdict: "gain"
provenance: "measured"
source_shas: ["5f55e55c5904c560fa31c89219825f958bfeb692"]
harness_shas: []
artifact_paths: ["runs/D0/traj-bg-head-1", "runs/D0/fork-bg-1"]
---

# D0 step 2 forks on beta-gal L3: forced advance after it05; --ini_high 30

**Issues:** [[D0]]

## Plan (predeclared before any run)

[[D0]] step 2. Diagnostic forks, one run each (D0 is a schedule question; repeatability is checked later). Same binary `builds/D2` @ `5f55e55c`: `opt/int3` + the inactive D2 slice-1 option + the diagnostic knob `RELION_D0_FORCE_ADVANCE_ITER`; the baseline ran on `0ad1ce35`, identical except for the knob. Runner `tests/d0_fork.sh` (harness `6ce5d592`). Arms: (a) **advance5**, `RELION_D0_FORCE_ADVANCE_ITER=5`; the knob fires while iteration 5 is set up, i.e. on the model from it04, so order 2 = it01–04 (correction: the knob comment's "end of iteration k" means end of k−1); (b) **ini30**, `--ini_high 30` instead of 50 (user suggestion: a possible enabling mechanism; fixture `L3.sh` now takes `INI_HIGH`, default 50). Quality: acceptance postprocessing and FSC gate vs the baseline run.

## Run receipts

`runs/D0/fork-bg-1/{advance5,ini30}` (run, per-iteration inventory, final postprocessing); `summary.md`.

## Comparison and conclusion

> **Count correction (2026-11-25):** reference update counts were first hand-typed including it00 (BG 21, HA 17). Counted from it01, as for every arm, they are **BG 20, HA 16**; figures below are corrected.

**Reading (single runs; repeatability pending).**
- **advance5:**
  - 20 → **17 updates**, wall **−7.9%**, strict quality pass with a marginally better map.
  - Two of the four skipped order-2 updates reappear at orders 3/4 (`2222 333 444`), so the gates re-converge rather than skip refinement.
  - This confirms "the grid advances too late" at order 2.
- **ini30:**
  - 20 → **16 updates**, wall **−18.8%** (136.0 s), strict quality pass with a marginally better map.
  - Mechanism: iteration 1 aligns against a less filtered reference (angular accuracy 6.3° vs 17.1°, it02 resolution 10.3 vs 12.7 Å, and the baseline's slow 16 s it02 is gone), so order-2 signal saturates one update earlier.
  - **The order-2 overstay remains:** it04–05 are flat (7.62/7.56 Å) before the advance. ini30 and the gate fix are therefore likely additive.
- `--ini_high` is user input. A promotion would be a recommended setting or a RELION default change, which needs transfer evidence and a model-bias check; a hidden override is not acceptable.

Pending.

<!-- relopt:begin forks -->
| Arm | Updates | Orders | Wall (s) | masked 0.143 (Å) | masked 0.5 (Å) | mean FSC 60–120 | Δ0.143 | Δ0.5 | Δmean | 0.10 Å | strict |
|---|---|---|---|---|---|---|---|---|---|---|---|
| baseline (`runs/D0/traj-bg-head-1`) | 20 | 22222222334455566777 | 167.4 | 3.010 | 3.494 | 0.4972 | — | — | — | — | — |
| advance5 | 17 | 22223334445566777 | 154.2 | 3.003 | 3.485 | 0.5016 | -0.0079 | -0.0085 | +0.0044 | PASS | PASS |
| ini30 | 16 | 2222233445566777 | 136.0 | 3.001 | 3.482 | 0.5011 | -0.0097 | -0.0121 | +0.0039 | PASS | PASS |
<!-- relopt:end forks -->

