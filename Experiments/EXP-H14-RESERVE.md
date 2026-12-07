---
type: "experiment"
id: "EXP-H14-RESERVE"
title: "First-expectation image-cache reservation and initial trace check"
issues: ["[[H13]]", "[[H7]]"]
kind: "diagnostic"
test_layer: "L3"
fixture_id: "FIX-BG-L3"
policy_id: "POL-GATES"
execution_state: "complete"
quality_verdict: "not-scored-in-trace"
performance_verdict: "not-scored"
provenance: "measured"
source_shas: ["442e4d98002a4cae99227d09f1384d97649fd267", "3b93b77b6fbde30b6d4094e4713757ed7853a2e7"]
harness_shas: []
artifact_paths: ["runs/H12/chain16.sh", "runs/H12/chain18.sh", "runs/H12/census_h14/run/run.log", "runs/H12/census_h14j8/run/run.log", "runs/H12/census_h14j8.out", "runs/H12/census_h14j8.census.out"]
---

# First-expectation image-cache reservation

`H14b` (`442e4d98`) and `H14c` (`3b93b77b`) ran the same FIX-BG-L3 n3/j8 rank-1 Nsight Systems census. Before the fix, one follower could size its pool while the other follower's image-cache allocation was still outstanding. Both logs show one rank seeing 570 MB more free memory before reserving; previously that rank could also use the early snapshot for pool sizing. With the fix, all ranks finish the reservation phase before any follower sizes its pool (`src/ml_optimiser_mpi.cpp`, `MlOptimiserMpi::expectation`). The barrier runs once per run, not per particle or update.

| Build | Outcome |
|---|---|
| `H14b` | Signal 11 at `cudaEventRecord_ptsz`, address `0x11`; child exit 139 at iteration 2 |
| `H14c` | Child exit 0; export exit 0; full refinement completes with both caches active |

The barrier fixes the ordering defect and this trace passed. It does **not** resolve all traced teardown crashes: `H14c` later exited 139 once, then passed the rerun matrix ([[EXP-INT12-TRACE-RECHECK]]). On this successful rank-1 trace, kernels plus copies cover 68.1% of the global it3–10 loop, 89.9% of the local it11–20 loop and 94.1% of iteration 2. Those are per-rank diagnostics, not full-run speedup bounds.

The later `H14d` (`7cdc9db8`) global-only FD3/packed-only projector bundle is separate. Existing same-binary attribution arms were both 65.9 s at j8, equal to the full-default arm to the displayed precision (`runs/H12/h14dab.out`). G3, L5 and RE2 kept the same poses and offsets, but the two-switch screen recorded a one-sample RE2 significant-count difference (`runs/H12/h14dl2.out`). No isolated speedup, explanation of that difference, or default promotion is claimed for `H14d`.
