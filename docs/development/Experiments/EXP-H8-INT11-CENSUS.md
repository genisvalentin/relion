---
type: "experiment"
id: "EXP-H8-INT11-CENSUS"
title: "H8: current-head allocator counters and beta-gal quality check"
issues: ["[[H8]]"]
kind: "diagnostic"
test_layer: "L3"
fixture_id: "FIX-BG-L3"
policy_id: "POL-GATES"
execution_state: "complete"
quality_verdict: "pass"
performance_verdict: "not-scored"
provenance: "measured"
source_shas: ["442e4d98002a4cae99227d09f1384d97649fd267"]
harness_shas: []
artifact_paths: ["runs/BacklogReview-20261206/probe_backlog.sh", "runs/BacklogReview-20261206/H8/receipt.txt", "runs/BacklogReview-20261206/H8/run.log", "runs/BacklogReview-20261206/H8/counters.txt", "runs/BacklogReview-20261206/H8/gates.txt", "runs/BacklogReview-20261206/H8/run/pp/postprocess.star", "runs/BacklogReview-20261206/H8/deleted_files.txt"]
---

# H8: allocator counters on opt/int11

**Issue:** [[H8]]. One default-path FIX-BG-L3 run, `builds/H14b` at `442e4d98`, n3/j8, AC. Enabled `RELION_H8_LOCKSTATS=1` and `RELION_H8_MEMPROBE=1`; this is a diagnostic, not an A/B timing. Refinement reported exit 0, both final half-maps were postprocessed, and the pinned reference scored **pass** at both corrected masked FSC crossings (Δ0.143 −0.00235 Å, Δ0.5 −0.00095 Å; strict pass).

| Follower | Mutex acquisitions | Mutex wait (thread-s) | Cache hits | Cache misses | A2 projection allocation failures |
|---|---:|---:|---:|---:|---:|
| 1 | 165,519 | 5.973 | 3,438,480 | 41,079 | 0 |
| 2 | 162,377 | 5.375 | 3,351,755 | 40,809 | 0 |

Both cache hit rates are ~98.8%, with no cache flushes. The counters show the current default path still engages the accepted work, without restoring the pre-H8 allocator bottleneck. A summed mutex wait is not removable launcher wall. This does not measure libc scratch allocation, larger-box transfer, or any incremental speedup.
