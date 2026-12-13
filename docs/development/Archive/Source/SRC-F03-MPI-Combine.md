---
tags: [relion, finding]
code: F03
status: OPEN
wp: [T2]
---
# F03 — MPI combine of the weighted sums

## Summary
After every E-step, CUDA builds combine `wsum_model` across followers with a blocking O(#ranks) ring of `MPI_Send`/`MPI_Recv`. The `MPI_Allreduce` path exists but is compiled only with `USE_MPI_COLLECTIVE`, which is defined for SYCL and ALTCPU builds only. The packed message is ≈1.6 GB per class at box 256 with `--pad 2`. Work package T2 replaces the ring with a collective and overlaps it with CPU work. On a single node the gain is ≈0; it matters for multi-node runs and large boxes.

## Evidence
Code at afdd816:
- `combineAllWeightedSums()` returns early when `(node->size − 1)/nr_halfsets ≤ 1` (`ml_optimiser_mpi.cpp:2045`). With `--split_random_halves` a combine therefore needs ≥2 followers per half-set, i.e. ≥5 ranks.
- `#ifdef USE_MPI_COLLECTIVE` at `:2050`; the `MPI_Allreduce` block at `:2052-2064`; the ring that CUDA builds actually run at `:2066-2160`.
- `USE_MPI_COLLECTIVE` is set only at `CMakeLists.txt:243` (SYCL) and `:249` (ALTCPU).
- `relion_MPI_Allreduce` is blocking (`mpi.cpp:434`) and chunks by `coll_blocksize` = 64 MiB (`mpi.cpp:112`).
- Iteration sequence: `expectation()` (`ml_optimiser_mpi.cpp:3928`) → barrier (`3933`) → combine (`3957`) → barrier (`3966`) → `symmetriseReconstructions()` (`3985`). Nothing overlaps the transfer.

Message size (model estimate): BackProjector `data` (complex double) + `weight` (double) at `pad_size = 2·(ROUND(pad·r_max)+1)+1` (`projector.cpp:69`):

| box | pad | pad_size | Mpack per class |
|---|---|---|---|
| 256 | 1 | 259 | ≈0.21 GB |
| 256 | 2 | 515 | ≈1.6 GB |
| 400 | 2 | 803 | ≈6.2 GB |
| 600 | 2 | 1203 | ≈21 GB |

Measured: in the 137 s benchmark run (n5, 2 followers per half-set, pad 1, one node), the combine took 1.5 s summed over the whole run (≈1 %).

## Proposed change / implementation
T2:
1. Enable the collective path for CUDA builds, either by defining `USE_MPI_COLLECTIVE` or by calling `MPI_Allreduce`/`MPI_Iallreduce` directly in `combineAllWeightedSums()`.
2. Overlap the non-blocking reduction with `updateCurrentResolution()` (read-only on `mymodel`; audit it for hidden collectives first). `Mpack`/`Msum` must stay untouched until `MPI_Wait`.
3. Keep the ring as the fallback path.

## Expected impact
- Model estimate: combine step 2–5× faster on multiple nodes; ≈0 on one node.
- The share grows with box size and as the E-step gets faster. Batching and the GPU-resident cache do not shrink the volume to combine.
- Pairs with [[SRC-F27-GPU-M-Step|F27-GPU-M-Step]]: both remove serial post-E-step time.

## Gate / tests
- L2 with ≥5 ranks and `--split_random_halves` (otherwise no combine runs); report combine time and the observed `MULTIDIM_SIZE(Mpack)`.
- Correctness: `wsum_model` after `unpack(Msum)` bit-identical or ≤1 ULP per term vs the ring (summation order may differ).
- L3 acceptance rule (see [[SRC-03-Results|03-Results]]).
- A real decision needs a multi-node or larger-box run; on the test node the expected effect is below the noise floor.

## Links
[[SRC-02-Roadmap|02-Roadmap]] · [[SRC-03-Results|03-Results]] · [[SRC-01-Architecture|01-Architecture]] · [[SRC-F27-GPU-M-Step|F27-GPU-M-Step]]
