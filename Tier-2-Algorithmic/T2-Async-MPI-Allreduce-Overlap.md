---
tags: [relion, cuda, optimization, tier-2]
status: proposed
impact: high
risk: medium
files:
  - src/ml_optimiser_mpi.cpp
---

# Async MPI_Allreduce: Overlap Backprojected-Volume Reduction with Post-Expectation CPU Work

> [!warning] Revision round 6 (2026-11-21)
> - **The quoted `MPI_Allreduce` is dead code in CUDA builds.** It is guarded by `USE_MPI_COLLECTIVE`, which is defined only for SYCL/ALTCPU (`CMakeLists.txt:243,249`). CUDA builds use a blocking O(#ranks) Send/Recv ring (`ml_optimiser_mpi.cpp:2066-2160`).
> - The message is ~1.6 GB/class at box 256 (6.2 GB at 400, 21 GB at 600).
> - A 2-rank job does no combine (`:2045`).
> - The revised work package is T2 in [[06-Revised-Roadmap-and-Work-Packages]].


## Bottleneck & Root Cause (with exact file:line references)

After every E-step, all follower ranks pack `wsum_model` into a contiguous `Mpack` array and perform a synchronous, blocking `MPI_Allreduce` across followers. Call site `src/ml_optimiser_mpi.cpp:2052-2064` inside `combineAllWeightedSums()`:
```cpp
wsum_model.pack(Mpack);
Msum.initZeros(Mpack);
if (do_split_random_halves)
    node->relion_MPI_Allreduce(MULTIDIM_ARRAY(Mpack), MULTIDIM_ARRAY(Msum),
        MULTIDIM_SIZE(Mpack), MY_MPI_DOUBLE, MPI_SUM, node->splitC);   // line 2056
else
    node->relion_MPI_Allreduce(MULTIDIM_ARRAY(Mpack), MULTIDIM_ARRAY(Msum),
        MULTIDIM_SIZE(Mpack), MY_MPI_DOUBLE, MPI_SUM, node->followerC); // line 2058
Mpack.clear();
wsum_model.unpack(Msum);
```
`Mpack` contains complex Fourier backprojection volumes + weight grids for all classes — typically 50-400 MB per follower at common refinement scales, making latency network-bound on modern fabrics.

Call chain is fully serialized (`src/ml_optimiser_mpi.cpp:3928-3966`):
```
expectation()                // line 3928  — all GPU work finished
MPI_Barrier(MPI_COMM_WORLD)  // line 3933
combineAllWeightedSums()     // line 3957  — blocking Allreduce here
MPI_Barrier(MPI_COMM_WORLD)  // line 3966
symmetriseReconstructions()  // line 3985  — CPU Fourier-space symmetry
```
All CPU-intensive post-E-step work sits after the barrier at line 3966 — none overlaps the network transfer.

## Current Code Pattern

```cpp
// ml_optimiser_mpi.cpp:3928-3966 — iterate() body, simplified
expectation();
MPI_Barrier(MPI_COMM_WORLD);            // barrier 1
if (combine_weights_thru_disc)
    combineAllWeightedSumsViaFile();     // sequential disc I/O ring
else
    combineAllWeightedSums();           // blocking MPI_Allreduce
MPI_Barrier(MPI_COMM_WORLD);            // barrier 2
symmetriseReconstructions();            // first work after the gap
```

## Proposed Optimization Strategy (with concrete C++/CUDA pseudocode or patch diff)

Replace blocking `MPI_Allreduce` with non-blocking `MPI_Iallreduce`, overlapping useful CPU work with the communication window. Fall back to a manual async ring for pre-MPI-3.0 implementations.

```cpp
#if MPI_VERSION >= 3
#  define RELION_HAVE_IALLREDUCE 1
#endif
```
```cpp
// --- PROPOSED PATCH to combineAllWeightedSums core (ml_optimiser_mpi.cpp:2052-2064) ---
wsum_model.pack(Mpack);
Msum.initZeros(Mpack);
#ifdef RELION_HAVE_IALLREDUCE
MPI_Request req;
MPI_Comm comm = do_split_random_halves ? node->splitC : node->followerC;
MPI_Iallreduce(MULTIDIM_ARRAY(Mpack), MULTIDIM_ARRAY(Msum),
               MULTIDIM_SIZE(Mpack), MY_MPI_DOUBLE, MPI_SUM, comm, &req);
// ---- CPU OVERLAP WINDOW: only operations that do not touch wsum_model or issue MPI ----
if (!node->isLeader())
    updateCurrentResolution();     // sigma2_noise fit — read-only on mymodel
MPI_Wait(&req, MPI_STATUS_IGNORE); // block only for the remaining gap
#else
node->relion_MPI_Allreduce(...);   // legacy path
#endif
Mpack.clear();
wsum_model.unpack(Msum);
```
Existing ring-reduction fallback (`ml_optimiser_mpi.cpp:2067-2140`) can be similarly converted to matched `MPI_Isend`/`MPI_Irecv` pairs, interleaving local accumulation with transfer.

## Validation & Numerical Stability Risks

- `MPI_Iallreduce` with `MPI_SUM` is semantically identical to `MPI_Allreduce`; cross-rank summation order may differ by <=1 ULP per term, already true across different MPI implementations — no convergence impact.
- Deadlock risk: the CPU overlap window must not call any other MPI operation on `followerC`/`splitC` before `MPI_Wait` completes; audit `updateCurrentResolution()` for hidden collectives.
- `Mpack`/`Msum` must remain live and unmodified between `MPI_Iallreduce` and `MPI_Wait`.
- Gate behind `#ifdef RELION_HAVE_IALLREDUCE`, retaining the blocking path as default for MPI-2 builds.
- Validation: compare `wsum_model` after `unpack(Msum)` between blocking and non-blocking runs on 2-8 ranks with a fixed particle subset — expect bit-exact or 1-ULP-difference output.

## Related Notes

- [[00-MOC-RELION-CUDA-Optimization]]
- [[T2-VDAM-Gradient-Descent-Ideas-for-Auto-Refine]]
