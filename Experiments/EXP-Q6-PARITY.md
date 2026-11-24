---
type: "experiment"
id: "EXP-Q6-PARITY"
title: "Exact key coefficient parity under live recomputation"
issues: ["[[I40]]"]
kind: "parity"
test_layer: "L3"
fixture_id: "FIX-BG-L3"
quality_verdict: "reported-pass"
performance_verdict: "not-scored"
provenance: "reported"
source_shas: ["8736155ef7ea862506360b5fbafdfd44ce595b55"]
artifact_paths: ["runs/Q6-ctf-parity/qualification.0JUlS0"]
aliases: ["I39"]
---

# Exact key coefficient parity under live recomputation

Evidence imported from [[SRC-03-Results]]; numbers/verdicts are historical, not rerun. 

**Issues:** [[I40]]

Opt-in diagnostic `8736155e`, native sm_89 MPI, pinned beta-gal L3. The producer still recomputed every call; the diagnostic compared each eligible repeated exact key against its first complete array on the same follower. Of **94,521** eligible calls, **93,945** were compared; **40,077** comparisons crossed both particle and iteration. **Zero byte mismatches or capacity/allocation drops**, 288 distinct keys and about 26 MiB of coefficient payload per follower. Both-follower smoke, no-CTF and opt-out passed. Results do not cover padding, premultiplication, multiple images, tomography, even aberrations or magnification matrices; unsupported-mode checks other than no-CTF were host classifier tests.

Corrected masked FSC **3.0097 / 3.4938 Å**, deltas **+0.00106 / −0.00134 Å** versus pinned baseline. Both 0.10 Å limits and the historical strict check passed. No production cache or performance claim. Raw: `runs/Q6-ctf-parity/qualification.0JUlS0/`.
