---
type: "experiment"
id: "EXP-P1"
title: "Head attribution profile: GPU idle, host CUDA API volume dominates"
issues: ["[[Q5b]]"]
kind: "diagnostic"
test_layer: "L3"
fixture_id: "FIX-BG-L3"
policy_id: "POL-GATES"
execution_state: "complete"
quality_verdict: "not-applicable"
performance_verdict: "not-applicable"
provenance: "measured"
source_shas: ["589e29a54ecd7358944763555d82b57dcc13e8f7"]
harness_shas: []
artifact_paths: ["runs/P1/p1", "runs/P1/p2"]
---

# Head attribution profile: GPU idle, host CUDA API volume dominates

**Issues:** [[Q5b]]

## Plan (predeclared before any run)

**Question:** after K1/K2/Q5 and I27/I40/I52, what bounds the current head on [[FIX-BG-L3]]? Is the coarse scorer still large enough to justify the [[I23]] → [[A3-SINGLE]] investment?

**Design:** diagnostic only, not scored timing. Build `builds/I52` (src `bc7668ed` = `opt/int3` @ `c1424c86` src; Benchmarking, sm_89), `RELION_CTF_CACHE=1`, unchanged L3 flags (n3/j4, pad 1, no MPS). Each MPI rank runs under `nsys profile`. Two runs:
- `runs/P1/p1`: `-t cuda,nvtx,osrt`.
- `runs/P1/p2`: `-t cuda` only.

Scripts: `runs/P1/{profile.sh,profile-cuda.sh}`. Analysis: `python3 -m relopt nsys`.

## Run receipts

- Both runs exit 0 and converge. Wall time: 463.5 s (`osrt`) and 451.3 s (`cuda` only), versus ~227 s untraced. **Tracing alone doubles wall time**, so host-side API durations are inflated and are used only for ranking; kernel durations are unaffected.
- Rank 2's report was not written in either run (an nsys finalisation issue with two traced followers). Rank 1 is reported; the followers are symmetric by construction.
- Rank 1, cuda-only trace (`runs/P1/p2/nsys-r1.{json,md}`):

<!-- relopt:begin nsys-rank1 -->
**r1** (cuda): span 241.7 s, 2,796,566 kernels, kernel sum 34.4 s, GPU busy (kernel union) 32.9 s = 13.6% of span.

| Kernel | s | share | n | avg µs |
|---|---|---|---|---|
| `cuda_kernel_backproject3D_tiled` | 8.59 | 25.0% | 47,859 | 179.5 |
| `diff2_coarse_v3_kernel` | 8.42 | 24.5% | 45,580 | 184.7 |
| `cuda_kernel_diff2_fine` | 6.99 | 20.3% | 45,580 | 153.4 |
| `cuda_kernel_wavg_tiled` | 1.45 | 4.2% | 47,859 | 30.2 |
| `cuda_kernel_diff2_CC_coarse` | 1.21 | 3.5% | 2,279 | 529.3 |
| `DeviceRadixSortSingleTileKernel` | 1.08 | 3.1% | 82,637 | 13.0 |
| `DeviceReduceSingleTileKernel` | 0.58 | 1.7% | 380,593 | 1.5 |
| `prep_kernel` | 0.50 | 1.5% | 45,580 | 11.0 |
| `regular_fft` | 0.49 | 1.4% | 100,319 | 4.9 |
| `cuda_kernel_initOrientations` | 0.42 | 1.2% | 95,718 | 4.4 |

| Copy | host/src → dst | n | GB | GPU s | avg bytes |
|---|---|---|---|---|---|
| HtoD | pageable → device | 1,666,770 | 51.22 | 8.08 | 30733 |
| DtoH | device → pageable | 895,752 | 22.71 | 3.70 | 25356 |
| DtoD | device → device | 100,297 | 29.11 | 0.22 | 290284 |
| HtoA | pageable → array | 63 | 0.87 | 0.17 | 13863530 |

| CUDA API | s (summed over threads) | n | avg µs |
|---|---|---|---|
| `cudaMemcpyAsync_ptsz_v7000` | 212.84 | 2,614,097 | 81.4 |
| `cudaEventRecord_v3020` | 136.11 | 3,457,579 | 39.4 |
| `cudaLaunchKernel_ptsz_v7000` | 34.31 | 2,605,067 | 13.2 |
| `cudaEventQuery_v3020` | 8.04 | 10,779,687 | 0.7 |
| `cudaMemsetAsync_ptsz_v7000` | 6.67 | 292,712 | 22.8 |
| `cudaMemcpy_ptds_v7000` | 2.60 | 47,859 | 54.3 |
| `cuLaunchKernel` | 1.91 | 191,499 | 10.0 |
| `cudaEventRecord_ptsz_v7000` | 1.44 | 378,314 | 3.8 |
| `cudaStreamSynchronize_ptsz_v7000` | 1.17 | 799,971 | 1.5 |
| `cuKernelGetName` | 0.78 | 2,605,067 | 0.3 |
<!-- relopt:end nsys-rank1 -->

## Comparison and conclusion

- **The GPU is mostly idle; the head is host-bound.** Rank 1's kernels occupy 32.9 s of a 241.7 s span; even with both followers sharing the GPU, it is busy under about a third of the E-step. The coarse scorer (`diff2_coarse_v3`) is 8.4 s per follower, about 25% of kernel time; backprojection (8.6 s) and fine diff2 (7.0 s) are similar. Making coarse scoring faster cannot move wall time much while the host dominates. This **demotes [[A3-SINGLE]]** (tensor-core coarse scoring) as a wall-time lever on this fixture.
- **Host CUDA call volume per particle-pass (47,859 per follower):** about 58 kernel launches, 35 host-to-device copies (1.07 MB), 19 device-to-host copies, 72 `cudaEventRecord`s and about 225 `cudaEventQuery`s.
  - **Every** host↔device copy uses **pageable** memory: 1.67M host-to-device copies (51 GB) and 0.90M device-to-host copies (22.7 GB). From pageable memory these copies are staged and effectively synchronous.
  - The event records come from the allocator's deferred frees ([[Q0]] pool). `_freeReadyAllocs` restarts its scan from the list head after every free, which explains the 10.8M queries.
- **Next:** an untraced A/B is needed to size these; nsys inflates exactly the API calls in question. Candidate code changes, each a separate work package with L3 pairs: allocator free-scan and event-record reduction; pinned staging for the per-particle host↔device copies (the earlier single-buffer pinning test [[EXP-Q5-D2H-TIME]] showed no gain and does not cover the bulk transfers). Tracked under [[Q5b]].
