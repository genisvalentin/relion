---
tags: [relion, finding]
code: F08
status: PARTLY DONE
wp: [Q0, Q5, Q5b]
---
# F08 — Per-particle stream synchronisations and copies

## Summary
The per-particle GPU path stalls the host 63 times per particle: `DEBUG_HANDLE_ERROR(cudaStreamSynchronize(...))` still executes the call in release builds, all host buffers are pageable (every D2H copy blocks), and kernels run on two unordered streams whose hand-overs need host sync pairs. Q5 removed 46 syncs per particle (63 → 17) with bitwise-identical poses; measured E-step gain is small (L4 −5 %, L5 −1.3 % at j8) because MPS and multiple ranks already hide latency. The remaining items (Q5b: pinned buffers, persistent workspace) mainly enable batching (A2) and CUDA Graphs (A7).

## Evidence
Code at afdd816:
- `DEBUG_HANDLE_ERROR(err)` expands to `(err)` without `DEBUG_CUDA` (`cuda_settings.h:38-41`).
- Sync sites in `acc_ml_optimiser_impl.h`: 675, 1305–1306, 1372–1373, 1758–1759, 1847–1848, 2031, 2047, 2213, 2334, 2337, 2363–2364, 2451–2452, 2480, 2748, 2819, 3156–3157, 3266–3267, 3450–3451, 3454. The comment at 1373 says the perThread sync "does not appear to be NEEDED"; the comment at 3267 says the sync is "necessary for multiple ranks on same GPU".
- Hidden syncs also sit in `AccPtr::streamSync`/`getAccValueAt` (`acc_ptr.h`), host-returning cub wrappers (`cuda_utils_cub.cuh`) and `findThresholdIdxInCumulativeSum`.

Measured inventory (code count matches nsys, L5, per particle): 63 syncs, 59 memcpy (33 H2D, 24 D2H), ~70 events, 8 host-returning cub reductions, 79 allocator calls; the Fourier image makes a GPU→host→GPU round trip three times.

Q5 (done; `testbed/reports/Q5-implementation.md`):
- 25 same-stream syncs removed; `powerClass` now honours its stream argument.
- 8 cross-stream sync pairs replaced by an event fork/join.
- Reduction scalars kept on the device; one dead D2H copy removed.
- nsys L5 per particle: syncs 63 → 17, memcpy 61 → 55, D2H 24 → 19, events 72 → 80.
- E-step at j8: L4 −5.0 %, L5 −1.3 %, G3 −1.3 %; poses and shifts identical in all regimes.

Q0 (done, related): a per-device pool of recycled `cudaEventDisableTiming` events replaces ≈70 event create/destroy pairs per particle that took the driver context lock; L5 E-step −13 % at j8 (j4 2.90 vs 3.19 s), ≈5 % end to end. It also fixes an event leak on re-record.

Side findings from the inventory: `my_significant_weight` is used uninitialised (`acc_ml_optimiser_impl.h:1994/2540`); the image is copied by value three times; the helical + noise-mask path reads host data without a sync, which breaks once buffers are pinned.

## Proposed change / implementation
Q5b (remaining inventory items, see `testbed/reports/Q5-sync-inventory.md`):
- pinned host buffers (Q5-3), after fixing the unsynced helical read;
- a persistent per-thread device workspace instead of 79 allocator calls per particle;
- the remaining copy/sync items Q5-5, Q5-6b–f, Q5-8, Q5-9.
The inventory's estimate for the full set is 5 syncs / 6 H2D / 7 D2H / 0 events per particle (estimate, not measured).

## Expected impact
Model estimate: a few % of E-step time on today's per-particle driver under MPS; larger without MPS or with one rank per GPU. The main value is as a prerequisite: the batched driver must not sync per particle, and graph capture cannot contain blocking syncs.

## Gate / tests
- L2 all regimes: E-step time (≥3 repeats), nsys syncs/memcpy/events per particle.
- Identical poses and shifts; pmax and log-likelihood within the pad-1 noise thresholds.
- No deadlock with 2 and 4 ranks per GPU, with and without MPS.

## Links
[[SRC-02-Roadmap|02-Roadmap]] · [[SRC-03-Results|03-Results]] · [[SRC-F24-TensorCore-GEMM-Batching|F24-TensorCore-GEMM-Batching]] · [[SRC-F25-Specialization-Fusion-Graphs|F25-Specialization-Fusion-Graphs]] · [[SRC-F16-Particle-FT-Cache|F16-Particle-FT-Cache]]
