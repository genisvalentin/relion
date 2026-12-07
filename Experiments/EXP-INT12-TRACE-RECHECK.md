---
type: "experiment"
id: "EXP-INT12-TRACE-RECHECK"
title: "opt/int12 CUDA trace recurrence and Fourier reference handoff census"
issues: ["[[H7]]", "[[I49]]", "[[H15]]"]
kind: "diagnostic"
test_layer: "L3"
fixture_id: "FIX-BG-L3"
policy_id: "POL-GATES"
execution_state: "complete"
quality_verdict: "not-scored-in-trace"
performance_verdict: "not-scored"
provenance: "measured"
source_shas: ["3b93b77b6fbde30b6d4094e4713757ed7853a2e7"]
harness_shas: []
artifact_paths: ["runs/BacklogReview-20261206/probe-event-teardown.sh", "runs/BacklogReview-20261206/I49-handoff-trace/run/run.log", "runs/BacklogReview-20261206/trace-recurrence-stack.txt", "runs/BacklogReview-20261206/EventProbe-base/run.log", "runs/BacklogReview-20261206/EventProbe-full-baseline-a/run.log", "runs/BacklogReview-20261206/EventProbe-full-legacy/run.log", "runs/BacklogReview-20261206/EventProbe-full-baseline-b/run.log", "runs/BacklogReview-20261206/i49-fourier-copies.py", "runs/BacklogReview-20261206/EventProbe-full-baseline-a/i49-copies.txt"]
---

# opt/int12 CUDA trace recurrence and Fourier reference handoff census

## Teardown crash not resolved

Open follow-up: [[H15]].

Despite the valid reservation ordering change and earlier successful trace ([[EXP-H14-RESERVE]]), rank 1 of `H14c` (`3b93b77b`, n3/j8) again exited 139 in the iteration-2 teardown with Nsight Systems CUDA/NVTX and `RELION_MSTEP_TIMERS=1`. The exporter and wrapper exited 0; the refinement log did not. Resolve the PIE offsets against the SHA-verified binary: `cudaEventRecord_ptsz → CudaCustomAllocator::deferFree → deferFreeCached → ~MlOptimiserCuda → MlOptimiserMpi::expectation`. Recorded event-create calls in the partial trace all report success; the trace is incomplete and does not prove the handle or stream was valid at the failed call.

A two-update rerun with memory probes enabled passed. Three full runs with the probe enabled (default, `RELION_H7_S7_EVPTSZ=0`, default) all returned 0. The lowest observed free memory after setup in the first successful full run was 1900 MiB; this is a snapshot, not evidence about the failed call or a bound on CUPTI memory growth. The successful arms do not isolate the entry point, memory pressure or stream lifetime. Keep the barrier and the measured untraced qualification; do not claim the trace crash is fixed or change the CUDA event path based on this matrix.

## I49: separate the host Fourier handoff from reconstruction

Read rank 1 of the **first successful full trace** only. For each of the 21 NVTX iteration ranges match the double `cuda_kernel_calcPowerSpectrum` launch to the following `PPref.data` download and real/imag/packed `cudaMemcpy3D` uploads. The byte sizes agree with `double2` on the download and 4+4+8 bytes per voxel on upload. Correlate runtime and device records by CUDA correlation ID and exclude invalid durations. The same pattern was found in both complete early calls of the failed trace, which is not used for the totals.

| Handoff | Calls | MiB | Device seconds | CPU API seconds |
|---|---:|---:|---:|---:|
| Spectrum kernel | 21 | — | 0.014 | — |
| Fourier D2H | 21 | 827.319 | 0.411 | 1.426 |
| Host-to-array uploads | 63 | 827.319 | 0.177 | 0.192 |

Same trace footer: reference build **2.576 s**, `FAUX` **1.549 s**, whole bundle setup **0.750 s** on rank 1. The **0.723 s** reconstruction map download is separate. API intervals include waits, staging and instrumentation; they cannot be added to device intervals or read as removable end-to-end time. Accuracy estimation and MPI reference sharing still consume the host reference on some paths. A direct device→texture link alone would not remove all the measured D2H. Re-rank a broad GPU-residency rewrite below the particle loop on BG. A more targeted I49 probe is to compare reuse of warm, bounded host destination storage against the current reset/re-allocation (no arithmetic change and no assumed saving); first check host readers, shape lifecycle and peak memory. No new code is qualified by this trace.
