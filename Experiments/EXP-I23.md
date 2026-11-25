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
quality_verdict: "not-scored"
performance_verdict: "not-scored"
provenance: "measured"
source_shas: []
harness_shas: []
artifact_paths: []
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

Pending.
