---
tags: [relion, cuda, optimization, tier-1]
status: proposed
impact: high
risk: medium
files: [src/acc/acc_ml_optimiser_impl.h, src/acc/cuda/cuda_settings.h]
---
# T1: Stream Synchronization Bottlenecks — All `DEBUG_HANDLE_ERROR(cudaStreamSynchronize(...))` Fire in Production

> [!warning] Revision round 6 (2026-11-21)
> **Kept as an enabler** (work package Q5); it must land before A2.


## Bottleneck & Root Cause (with exact file:line references)

**Root cause: `DEBUG_HANDLE_ERROR` is a no-op for the return code but NOT for the call.**

cuda_settings.h:38–41:
```c
#ifdef DEBUG_CUDA
#define DEBUG_HANDLE_ERROR( err ) (HandleError( err, __FILE__, __LINE__ ))
#else
#define DEBUG_HANDLE_ERROR( err ) (err) //Do nothing
```

In non-debug builds `DEBUG_HANDLE_ERROR(cudaStreamSynchronize(stream))` expands to `(cudaStreamSynchronize(stream))` — the synchronization still executes; only the cudaError_t return value is discarded. All ~20+ occurrences in `acc_ml_optimiser_impl.h` stall the host CPU on every call, every particle-batch iteration:

```
acc_ml_optimiser_impl.h: lines 675, 1305-1306, 1372-1373, 1758-1759, 1826, 1847-1848,
2031, 2047, 2213, 2334-2337, 2363-2364, 2451-2452, 2480, 2748, 2819,
3156-3157, 3266-3267, 3450-3451, 3454
```

All these syncs are inside `doThreadExpectationSomeParticles`'s per-particle call chain:

```
doThreadExpectationSomeParticles (outer loop over particles)
  |- getAllSquaredDifferencesCoarse  -> syncs at 1305-1306, 1372-1373
  |- convertAllSquaredDifferencesToWeights (coarse) -> syncs at 2031,2047,2213,2334-2337,2363-2364,2451-2452,2480
  |- getAllSquaredDifferencesFine    -> syncs at 1758-1759, 1847-1848
  |- convertAllSquaredDifferencesToWeights (fine)   -> syncs at 2334-2337,2363-2364,2451-2452,2480
  `- storeWeightedSums              -> syncs at 2748, 2819, 3156-3157, 3266-3267, 3450-3454
```

Classification:

| Lines | Location | Type | Load-bearing? | Notes |
|---|---|---|---|---|
| 1305-1306 | getAllSquaredDifferencesCoarse | classStreams + perThread | Yes | Host reads `allWeights` immediately after |
| 1372-1373 | getAllSquaredDifferencesCoarse | classStreams + perThread | classStreams Yes; perThread **possibly removable** | Source comment: "does not appear to be NEEDED FOR NON-BLOCKING CLASS STREAMS in tests" |
| 1758-1759 | getAllSquaredDifferencesFine | classStreams + perThread | Yes | Precedes fine-pass data use |
| 1847-1848 | getAllSquaredDifferencesFine | classStreams + perThread | Yes | Before FinePassWeights reads |
| 2031, 2047 | convertAllSquaredDifferences | perThread | Yes | After `cpToHost()` calls |
| 2213 | convertAllSquaredDifferences | perThread | Yes | After kernel_exponentiate + sort |
| 2334, 2337 | convertAllSquaredDifferences | perThread | Yes | Brackets arrayOverThreshold + cpToHost |
| 2363-2364, 2451-2452 | convertAllSquaredDifferences | classStreams + perThread | Yes | Before/after exponentiate weight normalize |
| 2480 | convertAllSquaredDifferences | perThread | Yes | After cpToHost of sorted weights |
| 2748, 2819 | storeWeightedSums | perThread | Yes | After cpToHost of p_weights / collect_data_2 |
| 3156-3157, 3266-3267 | storeWeightedSums (wavg) | classStreams + perThread | Yes | Source comment at 3267: "necessary for multiple ranks on same GPU" |
| 3450-3454 | storeWeightedSums (BP) | classStreams + perThread | Yes | Before/after wdiff2s.cpToHost() |

## Current Code Pattern

```cpp
// acc_ml_optimiser_impl.h:1304-1306 — double-barrier pattern (repeated ~8x)
for (int exp_iclass = sp.iclass_min; exp_iclass <= sp.iclass_max; exp_iclass++)
    DEBUG_HANDLE_ERROR(cudaStreamSynchronize(accMLO->classStreams[exp_iclass]));
DEBUG_HANDLE_ERROR(cudaStreamSynchronize(cudaStreamPerThread));

// acc_ml_optimiser_impl.h:1372-1373 — explicitly flagged as questionable:
for (unsigned long exp_iclass = sp.iclass_min; exp_iclass <= sp.iclass_max; exp_iclass++)
    DEBUG_HANDLE_ERROR(cudaStreamSynchronize(accMLO->classStreams[exp_iclass]));
DEBUG_HANDLE_ERROR(cudaStreamSynchronize(cudaStreamPerThread));
// comment: "does not appear to be NEEDED FOR NON-BLOCKING CLASS STREAMS in tests,
//           but should be to sync against classStreams"
```

## Proposed Optimization Strategy (with concrete C++/CUDA pseudocode or patch diff)

**Strategy 1 — Replace double-barrier with stream-to-stream event dependency:**

```cpp
// Before: host stalls on each class stream, then stalls again on perThread.
// After: GPU streams coordinate without blocking host CPU:
for (int c = sp.iclass_min; c <= sp.iclass_max; c++) {
    cudaEventRecord(accMLO->classDoneEvents[c], accMLO->classStreams[c]);
    cudaStreamWaitEvent(cudaStreamPerThread, accMLO->classDoneEvents[c], 0); // GPU-only dep
}
cudaStreamSynchronize(cudaStreamPerThread); // ONE host stall instead of N+1
```

**Strategy 2 — Remove the perThread sync at line 1373 flagged unnecessary in source comments.**

**Strategy 3 — Pool event objects** (pre-allocate with `cudaEventCreateWithFlags(..., cudaEventDisableTiming)` in the constructor instead of per-iteration creation).

**Strategy 4 — Audit syncs that bracket a single async memcpy** (lines 2031, 2047, 2334, 2337, 2480): these submit an async DtoH copy then immediately sync and read host data — equivalent to (but slower than) a synchronous `cudaMemcpy`. Replace with `cudaMemcpy` directly, or pipeline with the next batch's H2D work.

## Validation & Numerical Stability Risks

- Stream event dependencies produce identical arithmetic — no numerical change.
- Removing line 1373: low risk per source comment, but must be verified on multi-rank-per-GPU configurations (comment at 3267 explicitly warns "necessary for multiple ranks on same GPU").
- Pooled events with `cudaEventDisableTiming`: pure performance change.
- Risk: a race condition currently masked by a "defensive" sync could become visible. Run RELION's test suite plus a 2-class 3D refinement on a standard EMPIAR dataset before closing this change.

## Related Notes

- [[00-MOC-RELION-CUDA-Optimization]]
- [[T1-Diff2-Kernel-Memory-Layout]]
- [[T1-Backprojector-Atomic-Scatter]]
