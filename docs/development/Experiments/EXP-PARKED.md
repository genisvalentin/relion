---
type: "experiment"
id: "EXP-PARKED"
title: "Historical alternatives screened and parked"
issues: ["[[D1]]", "[[H3]]", "[[K3]]"]
kind: "diagnostic"
test_layer: null
fixture_id: null
quality_verdict: "not-applicable"
performance_verdict: "not-scored"
provenance: "legacy-incomplete"
---

# Historical alternatives screened and parked

Evidence imported from [[SRC-03-Results]]; numbers/verdicts are historical, not rerun. Some exact historical arm or build provenance is not recovered.

**Issues:** [[D1]] · [[H3]] · [[K3]]

Historical campaigns have different conditions. Do not use these as a common comparison group.



| WP | result |
|---|---|
| H3 multi-threaded FFTW | 138.3 s vs 137.0 s: the per-iteration overhead is not FFT-bound |
| K3 projection library | G3 kernel 1.13× (FP32, bit-identical); FP16 storage flipped 1/1000 particles by ~180°; no L3 gain |
| D1 subset warm-start | without catch-up: masked 3.17 Å (fail); with catch-up: pass but 455 s vs 376 s |
