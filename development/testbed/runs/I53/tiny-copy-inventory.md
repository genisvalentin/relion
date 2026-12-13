# Tiny-copy inventory — CUDA E-step (`opt/int3`, c1424c86)

Scope: read-only inventory of reachable CUDA host↔device transfers smaller than 4 KiB per particle-pass. No build or GPU activity. Byte sizes assume `XFLOAT`=4 B, beta-gal L3 box 256/current size up to 128, one class, D2 symmetry, coarse translation count 21 or 9, oversampling 1. Active branches and runtime array lengths affect totals.

## Transfer wrappers

| Current path:line | Function | Operation / size | Sync and dependency |
|---|---|---|---|
| `src/acc/cuda/shortcuts.cuh:23-32` | `CudaShortcuts::cpyHostToDevice<T>` | H2D `size*sizeof(T)`; stream overload is `cudaMemcpyAsync` | Async form has no explicit wait; host buffer must stay unchanged until consumed. |
| `src/acc/cuda/shortcuts.cuh:37-46` | `cpyDeviceToHost<T>` | D2H `size*sizeof(T)`; stream overload async | Caller must wait before host read. |
| `src/acc/acc_ptr.h:730-753,804-939` | `AccPtr::cpToDevice/Host` | H2D/D2H AccPtr element count × `sizeof(T)` | No explicit sync in these methods. |
| `src/acc/acc_ptr.h:1108-1185` | `getAccValueAt` | D2H one element, usually 4 B | Calls `streamSync()` then returns host value. |
| `src/acc/acc_ptr.h:1190-1204` | `setAccValueAt` | H2D one element, usually 4 B | Calls `streamSync()` afterward. |
| `src/acc/cuda/cuda_utils_cub.cuh:30-189` | CUB argmax/min/sum helpers | Result struct/scalar D2H via `cpToHost()`, typically 4-8 B per field | Host uses result for decisions; inspect each helper's wait before consuming result. |

## Per-particle call sites

| Current path:line | Call site / phase | Direction, expression and typical size | Frequency and host use / ordering |
|---|---|---|---|
| `acc_ml_optimiser_impl.h:1335,1661` | Coarse/fine scoring translation list | H2D `XFLOAT[3*translation_num]`: 21→252 B or 9→108 B | Once per corresponding setup/phase; kernel input; no immediate sync. |
| `:1337,1663` | Scoring `Fimg_` | H2D image array, generally >4 KiB; excluded | Per phase; kernel input. |
| `:1350,1664` | `corr_img` | H2D image array, generally >4 KiB; excluded | Per phase; kernel input. |
| `:1755-56` | `FPCMasks[exp_iclass].jobOrigin/jobExtent` | H2D each descriptor, runtime size/type; expected small | 2 per active class (one class here); kernel setup; async, class-stream ordering. |
| `:1812` | `AllEulers` | H2D orientation array, ordinarily >4 KiB | Once; kernel input. |
| `:1814` | `FinePassWeights.rot_id` | H2D integer array, `count*sizeof(index)` | Once; comment says `FIXME this is not used`; candidate dead copy subject to reader check. |
| `:1815-16` | `rot_idx`, `trans_idx` | H2D integer arrays, significant-entry count ×4 B each | Once each; kernel inputs; async source lifetime applies. |
| `:1926` | Fine weights `cpToHost` | D2H `XFLOAT[count]`, tiny iff count≤1023 | Once; host weighted-sum/map reads; await before access. |
| `:1947` | Fine-pass minimum reduction | D2H reduction scalar, ~4 B | Conditional once; host sets `op.min_diff2`. |
| `:2043,2046-47` | `pdfs`, `pdf_orientation`, `pdf_orientation_zeros` | H2D small arrays when orientation count small | Once each per weight conversion; kernels consume. |
| `:2094,2113,2121,2126` | `PassWeights.weights.cpToHost` and unity correction | D2H `XFLOAT[count]` (tiny only ≤1023); H2D unity is 4 B | Conditional branches, not all additive. Host reads weights; CUDA `:2111` H2D is followed by host copy; stream-0 vs AccPtr stream ordering risk. `setAccValueAt` at :2125 syncs. |
| `:2144` | Pass-weight argmax | D2H index/value result (few bytes) | Conditional once; host selects maximum. |
| `:2241-42` | `pdf_offset_zeros`, `pdf_offset` | H2D offset arrays, O(translations), typically <4 KiB | Once each; kernel inputs. |
| `:2350` | Coarse cumulative terminal value | D2H `getAccValueAt`, 4 B | Conditional once; immediate stream sync; host needs total. |
| `:2353` | Coarse threshold search | Helper `findThresholdIdxInCumulativeSum` (`acc_helper_functions.h:191-229`), may read back index | Conditional once; host needs threshold index before next step; synchronization required. |
| `:2384` | Coarse sorted threshold weight | D2H `getAccValueAt`, 4 B | Conditional once; immediate stream sync; host needs weight. |
| `:2387` | Coarse argmax | D2H pair/result, few bytes | Conditional once; host decision. |
| `:2407,2411` | `Mcoarse_significant.cpToHost` | D2H mask array, small only when ≤1023 bytes | Branch alternatives; host consumes mask after completion. |
| `:2414` | `unsorted_ipart.cpToHost` | D2H weights, `count*4` (tiny iff count≤1023) | Conditional; host reads values; must await. |
| `:2545` | SOM per-class sum reduction | D2H scalar, ~4 B | Once per active class in SOM; host records class sum. |
| `:2550` | `PassWeights.weights.cpToHost` | D2H weights, `count*4` | Once in this branch; host pointer shared with `Mweight`, await before host consumption. |
| `:2579,2599,2609` | Fine cumulative/threshold scalar gets | Three distinct 4 B D2H `getAccValueAt` calls, last only fallback | Conditional; each immediately syncs; host requires values. |
| `:2598` | Fine threshold search | Helper may transfer result index | Conditional once; host requires index. |
| `:2602` | Fine argmax | D2H result pair, few bytes | Conditional once; host decision. |
| `:2818-19` | `bundleSWS`, `oo_otrans` | H2D arrays; runtime size | Once per setup; kernel inputs; async. |
| `:2887-88` | posterior/threshold weighted-sum arrays | D2H arrays, potentially small | Once each; host maximization/update reads; wait before access. |
| `:3089` | Finalization translation list | H2D `XFLOAT[3*translation_num]`, 108/252 B | Once per image (`sp.nr_images`); kernel input; async. |
| `:3124` | `Fimgs` | H2D `XFLOAT[4*image_size]`, typically >4 KiB | Per image; excluded from tiny tally. |
| `:3172,3191` | CTF and inverse-noise images | H2D `XFLOAT[image_size]` each, typically >4 KiB | Per image; excluded. |
| `:3308` | Euler matrices | H2D `XFLOAT[9*orientation_num]`; tiny only ≤113 orientations | Once per active class; async class-stream input. |
| `:3328` | sorted weights | H2D orientation×translation weights, typically >4 KiB | Once; kernel input. |
| `:3513,3518,3528` | `wdiff2s.cpToHost` | D2H `(2*nr_classes+1)*image_size` XFLOAT; generally >4 KiB | One backend branch; CUDA joins class streams, copies then synchronizes per-thread stream; host consumes sums. |
| `:3521` | `op.min_diff2` direct read | D2H `double[1]`, 8 B | Once CUDA path; blocking `cudaMemcpy`. |

The CUB helper result transfers are implementation sites at `cuda_utils_cub.cuh:53,89,125,157,189`; they are reached through optimizer reduction calls above (e.g. `:1473`, `:1947`, `:2144`, `:2387`, `:2545`, `:2602`). Their internal small result copies should be counted in addition to bulk array copies, not double-counted as independent wrapper events. `getAccValueAt` and `setAccValueAt` transfer exactly one element and sync as described above.

Excluded as not recurring per-particle E-step: preprocessing calls `:483-770`, projector initialization, debug checks, allocator guards, unrelated utilities/autopicker. The direct scalar H2D/D2H and backend-specific branches are included only when their conditions execute.

## Measured-count reconciliation

| Direction | Measured tiny copies/pass | Inventory accounting | Residual |
|---|---:|---|---|
| H2D | ~22 | Static definitely-small sites include translation upload(s), two mask descriptors/class, fine index arrays, PDF/offset arrays, and conditional 4 B unity write. The precise number varies by coarse/fine/finalization path and active branch. | Exact 22 cannot be attributed from source alone: runtime AccPtr lengths, per-image count and branch mix are not supplied; no trace call-stack mapping. |
| D2H | ~15 | Explicit scalar `getAccValueAt` calls (4 B each), threshold/reduction results, plus any significant/pass-weight arrays whose runtime count remains ≤1023 elements. | Exact 15 not established because CUB result fields and conditional/alternative paths, and runtime lengths, are unresolved from call sites alone. |

These totals must not be obtained by adding mutually exclusive branches. The residual is the difference between profiler aggregate and source-resolvable dynamic event counts, not an assumption that the transfers are absent.

## Packing and removal candidates

| Candidate | Estimated calls saved/pass | Correctness risks |
|---|---:|---|
| Pack translation vectors with compatible small per-particle parameters or pass them as kernel arguments (`:1335,1661,3089`) | 1 per eliminated duplicate upload; up to 2-3 in paths where separate setups upload same values | Values may differ by phase/image; async pageable host staging cannot be overwritten early; preserve class/default stream ordering. |
| One aligned per-particle parameter upload for mask origin/extent + PDF/offset arrays (`:1755-56,2043-47,2241-42`) | Up to 6 calls for one active class; packing groups can remove about 3-4 | Preserve element types, alignment, offsets and consumer stream dependencies; staging lifetime through DMA. |
| Batch cumulative terminal, threshold index/weight and argmax/min/sum outputs into result block | Roughly 4-7 tiny D2H calls saved in adaptive paths | Host decision still requires a synchronization boundary; producers must precede batch read on same stream or use events; initialize fields for inactive branches. |
| Keep threshold/argmax decision on device and return only final compact decision | Up to 4-7 scalar reads replaced by one result read | Must preserve threshold, tie-breaking and numeric behavior; host control flow may require restructuring. |
| Remove `FinePassWeights.rot_id` upload (`:1814`) | 1 H2D | Comment marks unused; confirm all direct/indirect kernel readers absent across CUDA paths before removal. |

Top expected savings are batching adaptive scalar readbacks and packing the small parameter/index arrays; exact per-pass gains need profiler call-stack attribution. Main hazards: pageable source reuse before async completion, producer/consumer ordering across class and per-thread streams, and immediate host decisions currently enforced by `getAccValueAt` synchronization. Do not combine the blocking `:3521` scalar blindly with async transfers without establishing stream ordering.
