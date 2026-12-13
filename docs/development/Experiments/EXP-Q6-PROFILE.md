---
type: "experiment"
id: "EXP-Q6-PROFILE"
title: "Live ordinary 2D CTF cost and key duplication"
issues: ["[[Q6]]", "[[I40]]"]
kind: "diagnostic"
test_layer: "L3"
fixture_id: "FIX-BG-L3"
quality_verdict: "reported-pass"
performance_verdict: "not-scored"
provenance: "reported"
source_shas: ["10b1b43ea27bfd58d4ff5ff11489d2ae6680a062"]
artifact_paths: ["runs/Q6-live-ctf/L3"]
aliases: ["I37"]
---

# Live ordinary 2D CTF cost and key duplication

Evidence imported from [[SRC-03-Results]]; numbers/verdicts are historical, not rerun. 

**Issues:** [[Q6]] · [[I40]]

Native Ada MPI, pinned beta-gal L3 (n3/j4, pad 1, no MPS). Enabled smoke captured both followers; no-CTF and opt-out emitted nothing. Full refinement exited 0 with both final half-maps. Corrected masked FSC **3.0108 / 3.4939 Å** (Δ **+0.00214 / −0.00118 Å**; mean FSC Δ **−0.00027**): both 0.10 Å limits and the historical strict gate passed.

- **94,521** eligible calls recorded across 21 passes, none dropped. **42.86%** matched the same particle and exact key from an earlier iteration, close to the earlier 45% checkpoint estimate for retaining every per-particle grid (different coverage).
- **288 distinct exact keys per follower**; **98.93%** of records were in excess of one evaluation per distinct key per follower and iteration. This is an offline duplicate count, not a measured cache hit rate. All observed keys were ordinary unpadded, non-premultiplied CTF. Holding all distinct coefficient payloads would use **26.0 MiB per follower**, versus **1,134 MiB combined** for one largest grid per particle; excludes overhead and temporaries.
- Producer work totaled **37.39 worker CPU seconds** (19.02 s on exact prior-iteration key revisits). These are sums across workers, not wall-clock savings. No cache was enabled and no speedup is claimed. Next: prove coefficient-byte equality on identical effective keys before testing a bounded cache. Raw: `runs/Q6-live-ctf/L3/{summary.json,fsc-gate.txt,trace/}`.
