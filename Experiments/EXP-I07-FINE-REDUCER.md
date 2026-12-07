---
type: "experiment"
id: "EXP-I07-FINE-REDUCER"
title: "Same-call CUDA fine posterior and parent indexing replay"
issues: ["[[I07]]"]
kind: "diagnostic"
test_layer: "L2"
fixture_id: "FIX-BG-L2"
policy_id: "POL-GATES"
execution_state: "complete"
quality_verdict: "fine-reducer-pass-m0-not-cleared"
performance_verdict: "not-scored"
provenance: "measured"
source_shas: ["b57d3efe48cf166a0b7804432e416cc894b07ba6"]
harness_shas: []
artifact_paths: ["runs/I07/capture-fine-pilot.sh", "runs/I07/replay_fine.py", "runs/I07/test_replay_fine.py", "runs/I07/same-call-fine-v1/build.txt", "runs/I07/same-call-fine-v1/global/run.log", "runs/I07/same-call-fine-v1/global/replay.txt", "runs/I07/same-call-fine-v1/local/run.log", "runs/I07/same-call-fine-v1/local/replay.txt"]
---

# Same-call CUDA fine posterior and parent indexing replay

Hash-verified CUDA build `I07FineCapture` captured paired coarse and fine scoring-to-posterior records from the same single-class particle calls. G3 and L5 subprocesses returned 0. The four reducer tests passed. The offline replay decoded fine child IDs, checked the job partition and actual prior indices, and verified that every captured fine candidate descended from a selected coarse parent. Measured candidate IDs were unique, with 32 children per represented parent in both regimes.

| Regime | Calls | Candidates per call | Max normalized-weight L1 | Max absolute pmax error | Min significance Jaccard |
|---|---:|---:|---:|---:|---:|
| Global G3 | 8 | 32–128 | 1.86e-8 | 4.79e-8 | 1.0 |
| Local L5 | 8 | 32–64 | 2.12e-10 | 5.09e-8 | 1.0 |

In all 16 calls, positive support and argmax matched, reconstruction of the production cutoff from the captured weights was exact, and independently recomputed weights selected the same significant set. This replays **from the GPU's raw scores** and verifies the captured child-to-parent mapping; it does not independently generate the perturbed grid or Fourier-domain scores. The first eight IDs in each fixture are a development sample, not held-out confirmation. M0 and [[I50]] remain gated. No timing scored.
