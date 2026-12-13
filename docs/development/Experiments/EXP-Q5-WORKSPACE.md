---
type: "experiment"
id: "EXP-Q5-WORKSPACE"
title: "Bounded coarse workspace slice"
issues: ["[[I24]]"]
kind: "comparison"
test_layer: "L2"
fixture_id: "FIX-BG-L2"
quality_verdict: "reported-pass"
performance_verdict: "no-established-gain"
provenance: "reported"
source_shas: ["32ed43c2306754eb9df8f931b33774e10d4a349f"]
artifact_paths: ["runs/Q5b-coarse-workspace"]
---

# Bounded coarse workspace slice

Evidence imported from [[SRC-03-Results]]; numbers/verdicts are historical, not rerun. 

**Issues:** [[I24]]

The limitations in the source narrative apply to this slice only. Later multiclass and MPI evidence is in [[EXP-I25|EXP-I25]] and [[EXP-Q5-INT|EXP-Q5-INT]].



`wp/Q5b-coarse-workspace` at `32ed43c2`; `RELION_Q5_COARSE_WORKSPACE=1` retains at most 4 MiB per CUDA worker. Two CUDA CTests, sanitizer stress, and all six interleaved single-class pad-1 L2 pairs passed. Independent lead L5 (200 particles) passed pad-1 gates with identical poses and shifts. L5 trace: event records 81,014 → 80,014; per-thread stream syncs unchanged (17,000), plus four teardown syncs. This is a reduction in **records**, not event creation.

| L2 regime | Median expectation off → on | Median wall off → on |
|---|---:|---:|
| G3 | 5.222 → 5.190 s | 8.432 → 8.401 s |
| L5 | 1.327 → 1.294 s | 4.505 → 4.559 s |

No end-to-end speedup established. Actual multi-class refinement, MPI/multi-GPU runtime and forced OOM were not tested; transient multi-class alignment remains open (I25 in [[04-Backlog|04-Backlog]]). Raw artifacts: `testbed/runs/Q5b-coarse-workspace/README.md`, `summary.json`, `trace-summary.json`.
