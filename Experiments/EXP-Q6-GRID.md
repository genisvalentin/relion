---
type: "experiment"
id: "EXP-Q6-GRID"
title: "Ribosome CTF cache cap and grid-churn diagnosis"
issues: ["[[Q6]]", "[[I47]]"]
kind: "diagnostic"
test_layer: "L3"
fixture_id: "FIX-RIB-30K"
quality_verdict: "not-applicable"
performance_verdict: "not-scored"
provenance: "reported"
source_shas: ["5504fac1968583165403834138ede2bda6febed8"]
artifact_paths: ["runs/Q6-grid-diagnostics/full-30k/grid-summary.tsv"]
aliases: ["I44"]
---

# Ribosome CTF cache cap and grid-churn diagnosis

Evidence imported from [[SRC-03-Results]]; numbers/verdicts are historical, not rerun. 

**Issues:** [[Q6]] · [[I47]]

Historical checkpoint proxy and live untimed diagnostic are not timing evidence.

### Ribosome cache-capacity diagnosis (checkpoint proxy)

No new GPU run. Both transfer arms had the same 29 logged angular schedules; 28 printed expectation timers summed to **2526.212 s off / 2532.649 s on**. The initial STARs matched all 30,000 image/half-set assignments. Each half contained **308 distinct defocus U/V/angle triples**. The cache-off model checkpoints reported **18 distinct positive current sizes** across the 28 timed iterations, including **36, 106, 74, 146** in the first four. If all triples occur at each of those production grids and are eligible, these four alone need **at least 1,232 keys per follower**, exceeding the **1,024-key** cap; retaining the 18-grid cross-product would require about **617 MiB per follower** even with just one key per triple and grid (8-byte coefficients). This is a saved-checkpoint proxy, not a measured hit rate or a demonstrated cause of the timing result. The current cache never evicts admitted entries, so inspect live admissions and bypasses by grid before increasing caps, choosing an eviction policy, or repeating timing.

### Ribosome live cache-capacity verdict (I44)

Native MPI grid smoke and continuous frozen 30k diagnostic completed (`5504fac1`; no hit recomputation, but instrumented and untimed). Both followers retained **308 → 616 → 924 → 1,024 keys** in iterations 1–4. At grid 146 in iteration 4, only 100 entries per follower could be inserted; combined **19,971** calls bypassed the key cap. Retained payload was **31,361,280 bytes per follower**, below the 64 MiB cap. Across **870,000 eligible calls**, **97,980 hits (11.26%)**, **769,971 key-cap bypasses (88.50%)**, 2,048 insertions, one racing miss, no byte-cap bypasses. **Zero hits in iterations 5–29**. This confirms stale-grid capacity pressure, not that any particular retention change improves wall time or passes quality. Pilot an iteration-boundary retirement of inactive grids under the same caps; neither changing the grid nor increasing caps is required for that experiment. Raw: `runs/Q6-grid-diagnostics/full-30k/grid-summary.tsv`.



`runs/Q6-ctf-screen/{screen.py,C1.json}` replayed the model-size remap and exact-grid keys over **90,020** serialized C1 checkpoint particle records. The six input CTF metadata fields were unchanged at STAR precision. One retained grid per particle yielded **25%** modeled hits and **722 MiB** peak combined RFLOAT array payload; retaining every visited key yielded **45%** and **3,741 MiB**. Cache metadata and transient storage are excluded. These are offline checkpoint estimates, not actual L3 hit rate or time saved; the screen omits the unnumbered final pass and does not validate CTF equivalence or runtime input bits. Measure live result grids and CTF time before allocating a general cache.
