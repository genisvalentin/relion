---
type: "experiment"
id: "EXP-I87-RG3-CENSUS"
title: "Fixed-window v13 ribosome census of GEMM packing and CTF preparation"
issues: ["[[I87]]", "[[I84]]"]
kind: "diagnostic"
test_layer: "L2"
fixture_id: "FIX-RIB-30K"
policy_id: "POL-GATES"
source_shas: ["5119645236dad3e59ba3e5432452261801a40655"]
execution_state: "complete"
quality_verdict: "all arms completed; matched projection-content hash for both batch sizes; no final-map quality qualification"
performance_verdict: "Ada diagnostic only; no native P100, crop, or paired wall result"
provenance: "Hash-checked v13 installed mixed CUDA build; three serial n1/j4 RG3 diagnostic arms on native Ada (1000-particle subset of a 360 px ribosome fixture)."
artifact_paths: ["runs/I87/rg3-census.sh", "runs/I87/rg3-census-r1"]
---

# Fixed-window v13 ribosome census

Ran native v13 `RG3.sh` at unchanged extraction, reference, angular/shift grids, and scoring windows, using `RELION_STAGE_TIMERS=1`, `RELION_CTF_CACHE_STATS_DIR` and `RELION_A2_VERBOSE=1`. Arms were stock batch 8, forced batch 4, and A2 disabled. Each completed. This experiment measures diagnostics and engagement, not stable wall time: verbose logging and timers were on, only one run per route, and batch size also changes task grouping. Run logs, cache reports and hash receipts are retained; deleted maps and bulky STARs are inventoried in `deleted-intermediates.json`.

| Arm | Coarse / fine window (px) | Particles served by GEMM | GEMM calls | CTF cache hits / eligible | CTF prep summed worker CPU time |
|---|---|---:|---:|---:|---:|
| Batch 8 | 50 / 100 | 1000 | 250 | 692 / 1000 | 0.032 s |
| Batch 4 | 50 / 100 | 1000 | 500 | 692 / 1000 | 0.032 s |
| Direct | 50 / 100 | 0 | 0 | 691 / 1000 | 0.034 s |

- **Packing:** actual `O=36864`, `T=21`, half-plane `P=1300`, compact `Pk=1008` in both batch runs. Default already removed 22.46% of stored pixels from the GEMM reduction, without cutting science bandwidth; the two reduction lengths were 2016 and 1008. Both runs used the same projection-content hash and 445,916,416 B of projection/cache buffers (~425.26 MiB), with no admission, projection allocation or workspace fallback recorded. This is well below the nearby-width case of interest and gives no evidence that changing the crop helps. It does establish a real, non-power-of-two fully batched case and a ready local recipe for exact layout checks.
- **CTF:** 308 successful new inserts per arm; no capacity bypass, one generation. The direct arm had one racing insert. The `ft: CTF` scope is prep elapsed/thread CPU as reported by the stage timers, not isolated `sin/exp` cost or E-step wall. On this small early/global grid it does not suggest enough exposed work to justify immediate device CTF. A late wide grid or ~500k-particle capacity-limited job can be different; neither one-generation cache hits nor Ada runtime establishes target cost.
- **Decision:** leave crop and CTF defaults alone. Use the production Fourier-window history and fallback counters, when emitted, to select a representative larger native geometry. Do not repeat a separate cluster job solely for this census. If a potential batching cliff is real, test it first against exact packing and full coarse stage costs, then check downstream parent survival and masked FSC for a changed crop. If wider/more distinct CTF shapes dominate, reopen the I84 offload screen at that shape rather than extrapolating RG3.
