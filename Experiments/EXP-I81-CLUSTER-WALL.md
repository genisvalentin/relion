---
type: "experiment"
id: "EXP-I81-CLUSTER-WALL"
title: "Cluster production wall times: original RELION, v11, and v12 handoff"
issues: ["[[I81]]"]
kind: "comparison"
test_layer: null
fixture_id: null
policy_id: "POL-GATES"
execution_state: "complete"
quality_verdict: "not supplied; Slurm completion is not a scientific-quality gate"
performance_verdict: "observed 1.551× elapsed ratio across different allocations; not a code-only comparison"
provenance: "User-supplied Slurm accounting rows and v12 queue status; no independent cluster access"
artifact_paths: []
---

# Cluster production wall-time observations

Reported in the context of the cluster ribosome refinement (600 px extraction box, approximately 500k particles). Exact matching input, flags, GPU count, GEMM mode, rank/thread mapping, launch layout, scratch timings and final FSC were not supplied with these accounting rows. `NTasks` is blank for both jobs; do not infer it from `AllocCPUS`. The original binary version and deployed executable hashes are also unknown.

| Build label | Job ID | JobName | ReqNodes | ReqCPUS | AllocNodes | AllocCPUS | NTasks | State | Elapsed |
|---|---:|---|---:|---:|---:|---:|---|---|---|
| Original RELION implementation | 660575 | `run_submit.script` | 2 | 60 | 2 | 60 | — | COMPLETED | `1-02:43:39` |
| v11 | 672980 | `run_submit.script` | 1 | 30 | 1 | 30 | — | COMPLETED | `17:14:07` |
| v12 | — | — | — | — | — | — | — | In queue (user-reported) | — |

The completed rows are 96,219 s and 62,047 s: **9:29:32 less elapsed time, 35.5% shorter (1.551× elapsed ratio)**. Slurm allocated CPU-hours (`AllocCPUS × Elapsed`) are **1,603.65 → 517.06**, a **3.10×** ratio; this is allocation accounting, not CPU consumption, billing, or GPU-hours. Different node and CPU counts prevent code-only attribution or direct use in the 10× ledger. Do not infer a GEMM effect or matched scientific quality. This receipt records the initial observations; add v12 when it finishes and compare comparable stages from ordinary logs if available, with no special cluster run required.
