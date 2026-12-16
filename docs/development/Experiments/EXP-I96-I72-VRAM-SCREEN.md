---
type: "experiment"
id: "EXP-I96-I72-VRAM-SCREEN"
title: "Live-translation tables, mask ownership and one tail slab under excess VRAM"
issues: ["[[I96]]", "[[I72]]"]
kind: "diagnostic"
test_layer: null
fixture_id: "FIX-RIB-MB6K"
policy_id: "POL-GATES"
execution_state: "complete"
quality_verdict: "Captured-call replay parity and two memcheck receipts passed; mask-cache leak reproduced and removed; no MPI or final-map gate"
performance_verdict: "Sparse live-translation columns are worth 7.5-11.8% of BP8 on captured calls; the single tail slab is inside Ada run-to-run noise"
provenance: "Committed v16 captures replayed with real BP8 kernels on native sm_89, plus a standalone native sm_60 compile"
source_shas: ["8f018c20d92e7fe0c6af5e0f30de6bcd22a021cc", "46d30c19ebc0544fdb48f97ad4e33df3c8926358", "01088dbfaa23bd7f96c68acc2c4e3b6be4dd18fd", "243ccda201f8d910c776fd2747060c8b3c8a3a26", "97b67e6c11f8bb597bd30f12e4d22a11c0d3fc84", "55dc8ebf8f157e46a9d391588839b17de5cbade3", "529b7b4b053c903a034c9328fa02cc152bbb84fa"]
artifact_paths: ["runs/local-vram-screen/U7.tsv", "runs/local-vram-screen/J12.tsv", "runs/local-vram-screen/U7-controls.tsv", "runs/local-vram-screen/J12-controls.tsv", "runs/local-vram-screen/archive.tsv", "runs/local-vram-screen/mask-before.san", "runs/local-vram-screen/mask-after.san", "runs/local-vram-screen/live.san", "runs/local-vram-screen/g2-timings.json", "runs/local-vram-screen/kit/replay.sbatch"]
---

# Excess VRAM on the P100 pool: what it is actually worth

Premise under test: the cluster GPUs are P100-SXM2-16GB with ~900 GB/s and, on these jobs, a large unused device-memory margin, so extra VRAM should be turned into speed. Three questions: can more device memory remove work from local-search backprojection, does the custom allocator waste that margin, and does dynamic per-call pooling help. All timings are native `sm_89` on the RTX 2000 Ada testbed; `sm_60` was compiled but not run. No P100 number appears below.

## What was measured

Real BP8 dispatch inputs were captured from committed v16 `8f018c20` on one Ada GPU: rank 1 of U7 (narrow body pass, 16 calls, T=84, P=17,860, 3–173 significant pairs) and of J12 (joined multi-body pass, 16 calls, T=36, P=41,760, 117–38,358 pairs), plus ten archived calls. The replay harness calls the shipped `cuda_kernel_backproject3D_bp8`; arms differ only in how the translated pixel is obtained. Times are sums of per-call medians over 17 repetitions and include table construction, spatial compaction and packing; the input copy is excluded. Dense-dense repeat calls establish the atomic-order floor for every arm.

"Live" translations are those holding at least one weight at the shipped cutoff. They are 8.5% of T on U7 and 52.4% of T on J12, so most of a wide translation axis carries no posterior support.

| Arm (U7, narrow) | GPU total | vs inline |
|---|---:|---:|
| Inline, no table | 2.139 ms | — |
| Table over all T | 3.193 ms | **+49.3%** |
| Live-only table, inline consumer | 1.979 ms | −7.5% |
| Live-only table, shared column | 1.958 ms | −8.5% |

| Arm (J12, wide) | GPU total | vs inline |
|---|---:|---:|
| Inline, no table | 201.564 ms | — |
| Table over all T | 202.303 ms | +0.4% |
| Live-only table, inline consumer | 203.324 ms | +0.9% |
| Live-only table, shared column | 182.477 ms | −9.5% |
| Packed shared column, all T (existing) | 178.884 ms | −11.3% |
| Live-only + packed column | 177.830 ms | −11.8% |

Host planning for the live set costs 0.01 ms (U7) and 0.2 ms (J12) per call; the gather is 3(K+O·K) floats. Largest relative RMS against a fresh dense reference was 6.9e-8 (U7) and 2.5e-7 (J12) against repeat floors of 8e-8–1.6e-7; memcheck reported zero errors.

Reading: bandwidth is not the limiter. Materialising every translated image is a 49% loss when orientations do not reuse translations, and only breaks even at J12 density. Selecting live translations first makes the table pay, and the gain comes from the shared-column consumer rather than from compaction itself — at J12 the existing packed-column path already captures most of it. No production dispatch, default or release change.

## Mask-cache ownership defect

The I72 device mask geometry was cached in a header-level `thread_local` array keyed to OpenMP threads, with `cudaMalloc` per slot and no owner, and a partially failed allocation left the slot half-initialised. A worker-lifetime repro (eight workers, six sizes, exit with live slots) leaks **28,565,248 bytes in 96 allocations** under Compute Sanitizer. Job 680291's logs show no device-memory telemetry at all (no OOM, `proj_alloc_fail=0`, every fallback bucket zero), so this was invisible there while still consuming the margin the premise depends on.

`243ccda2` moves the cache into a worker-owned `MaskBank` held by `MlOptimiserCuda`, allocates each slot as one aligned block, invalidates the key before allocation, and returns NULL on `cudaMemoryAllocation` so the caller keeps its host path. After: **0 bytes leaked in 0 allocations, 0 errors**. Arithmetic is unchanged and independent of the slab work.

## Single tail slab

`55dc8ebf` adds a call-scoped `TailLease` that serves the six per-particle tails from one `tryAlloc` slab with a 128 MB keep-free reserve, and overlays `dctf` on `dreal` after the last `dev_ctf_window_up`, with the inverse FFT on the same stream. Every view was checked disjoint and the release ordering reviewed; `RELION_I72_SLAB=1` is opt-in and a failed serve falls back to the six stock allocations. A mode-2 arm confirmed the slab path is numerically identical (maxrel 1.2e-14) and engaged on both ranks.

Ada U7 end to end (wall, seconds): 33.02 off, 32.59 on, 32.81 on, 32.94 off — paired differences of −0.43 s and −0.13 s, inside the 0.35 s spread, with identical expectation bars. Allocation count was never the limiter at six allocations per call. The documented scaling limit remains allocator-lock contention and deferred-free polling ([[H8]]), which spare capacity does not touch; fewer allocations under the mutex do.

## Consequences

- Candidate: live-translation selection as an opt-in BP8 path for wide local and body passes, qualified natively on P100 and gated on live fraction and T. Planning cost is negligible and parity is at the atomic floor.
- Keep the mask ownership fix for correctness; expose the slab only as opt-in headroom.
- Add per-rank `cudaMemGetInfo` (start and peak) to refinement logs so the excess-margin premise is measurable on the cluster instead of assumed.
- A self-contained P100 replay kit of the captured calls is staged for native verification; nothing here is a Pascal timing, an E-step total or a resolution claim.
