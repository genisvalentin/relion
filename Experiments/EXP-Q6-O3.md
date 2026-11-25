---
type: "experiment"
id: "EXP-Q6-O3"
title: "Q6 CTF cache re-evaluated on the -O3 head (same binary, cache off vs on)"
issues: ["[[Q6]]"]
kind: "comparison"
test_layer: "L3"
fixture_id: "FIX-BG-L3"
policy_id: "POL-GATES"
execution_state: "planned"
quality_verdict: "not-scored"
performance_verdict: "not-scored"
provenance: "measured"
source_shas: []
harness_shas: []
artifact_paths: []
---

# Q6 CTF cache re-evaluated on the -O3 head (same binary, cache off vs on)

**Issues:** [[Q6]]

## Plan (predeclared before any run)

Pending.

## Run receipts

Pending.

## Comparison and conclusion

**Result:** the cache still pays on the optimised head. Wall −3.82/−1.70% (median −2.76%), matched E-step −4.78/−4.14%; strict quality pass. Before `-O3` it was −4.5% ([[EXP-I52]]).

**Decision (user direction, 2026-11-25): on by default.** One dataset is sufficient payoff ([[POL-INTEGRATION]] default-on rule). Ribosome transfer remains unshown, which no longer blocks a default. Opt-out: `RELION_CTF_CACHE=0`. Implemented on `opt/defaults-1` (`b7a7532b`) and qualified as part of the combined default path.

Pending.

<!-- relopt:begin screen -->
Fixture `FIX-BG-L3`; control **off**, candidate **cache**; pinned reference `/opt/relion-opt-tools/testbed/runs/L3/baseline_pad1`.

| Pair | First | Control wall (s) | Candidate wall (s) | Δ wall | Expectations (ctl/cand) | Matched E-step Δ | FSC vs control (Δ0.143 / Δ0.5 Å) | 0.10 Å | strict |
|---|---|---|---|---|---|---|---|---|---|
| 1 | off | 178.0 | 171.2 | -3.82% | 21/21 | -4.78% (21 it) | -0.0010 / -0.0001 | PASS | PASS |
| 2 | cache | 176.9 | 173.9 | -1.70% | 21/21 | -4.14% (21 it) | -0.0012 / +0.0003 | PASS | PASS |

- **Wall:** n = 2, median -2.76%, range -3.82% to -1.70%; same sign in all pairs: yes; order balanced: yes.
- **Quality:** all pairs pass 0.10 Å: yes; strict: yes; max |Δ0.143| 0.0012 Å, max |Δ0.5| 0.0003 Å.
- **Pinned reference:** every arm passes 0.10 Å vs pinned: yes.
- POL-GATES: a full-refinement performance claim needs ≥ 3 scored pairs; this has 2.
<!-- relopt:end screen -->

