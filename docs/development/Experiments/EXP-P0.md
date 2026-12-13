---
type: "experiment"
id: "EXP-P0"
title: "Upstream benchmark profile"
issues: []
kind: "diagnostic"
test_layer: "L2"
fixture_id: "FIX-BG-L2"
quality_verdict: "not-applicable"
performance_verdict: "not-scored"
provenance: "legacy-incomplete"
aliases: ["P0"]
---

# Upstream benchmark profile

Evidence imported from [[SRC-03-Results]]; numbers/verdicts are historical, not rerun. Some exact historical arm or build provenance is not recovered.

**Issues:** Historical context (no live issue).

| regime | E-step s | M-step s | dominant |
|---|---|---|---|
| G2 | 1.67 | 0.57 | host-bound (GPU busy 19 %) |
| G3 | 7.76 | 0.58 | `diff2_coarse` 92 % of kernel time |
| L4 | 2.10 | 0.56 | coarse diff2, BP, wavg; host prep |
| L5 | 3.41 | 0.62 | host prep (prior selection 4 ms per particle), BP, wavg |

GPU kernel shares in L3 before K1/K2: coarse diff2 45 %, BP 25 %, wavg 13 %, memcpy 11 %, fine diff2 6 %.
