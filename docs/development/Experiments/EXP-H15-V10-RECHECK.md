---
type: "experiment"
id: "EXP-H15-V10-RECHECK"
title: "v10 recurrence and CUDA worker-stream lifetime regression"
issues: ["[[H15]]"]
kind: "diagnostic"
test_layer: "L3"
fixture_id: "FIX-BG-L3"
policy_id: "POL-GATES"
execution_state: "complete"
quality_verdict: "not-scored"
performance_verdict: "not-scored"
provenance: "measured"
source_shas: ["3b5f1654c19226f79a765a97ff484d834c02de19", "bca0d4902e7a69d68285e1650ff2ddab2f587e12"]
harness_shas: []
artifact_paths: ["runs/H15/recheck-v10.sh", "runs/H15/v10-recheck/build.txt", "runs/H15/v10-recheck/result.txt", "runs/H15/v10-recheck/probe-exits.tsv", "runs/H15/v10-recheck/trace-a/run.log", "runs/H15/v10-recheck/plain/run.log", "runs/H15/v10-recheck/trace-b/run.log", "runs/H15/test-stream-lifetime.py"]
---

# v10 recurrence and CUDA worker-stream lifetime regression

The hash-verified `H7FineDefault` build has the same tree as `relion-opt-v10`. At BG n3/j8 with rank-1 CUDA/NVTX tracing, NVTX stage labels and M-step timers enabled and the memory probe disabled, `trace-a` exited **139** at iteration-2 teardown (`cudaEventRecord_ptsz`, address `0x11`; only it000–it001 models). The untraced control and identically traced `trace-b` both exited 0 and completed it020 and the joined map. The failed trace report exported successfully, so an export or report file alone is not a run-success check. No trace timing is scored.

In the verified v10 binary, destructor return PC `0xfd301` follows a call to `deferFreeCached`; its caller return PC `0xfba1f` is the cache **capacity eviction** call to `deferFree` on an older entry's stored stream, not the direct-free fallback for the current buffer. The main/OpenMP thread 0 can retain class-stream blocks in its thread-local cache, then execute optimiser teardown on the same thread. v10 destroys a worker's class and optional prep streams while that cache and its allocator remain live. A later eviction can therefore record on an already destroyed stream. The SQLite export has no CUDA API argument fields and ends during particle work, before the fatal record call. All 423 recorded event creates and all 30,954 recorded event records returned success; that says nothing about the call that crashed. The specific stale handle was not directly observed.

A standalone GPU regression uses the production optimiser and allocator. It first fills the same thread's cache with pooled blocks on both explicit streams, then destroys an optimiser before triggering eviction through the shared allocator. Linker wrapping detects the premature destroys without submitting an invalid stream to the driver. The test failed on v10 with `optimiser destroyed streams while its cached frees were still reachable`. This pins a real lifetime violation independent of the intermittent profiler behavior. The H15 candidate makes the shared device bundle own the streams through allocator teardown; trace and untraced qualification are tracked in [[H15]].
