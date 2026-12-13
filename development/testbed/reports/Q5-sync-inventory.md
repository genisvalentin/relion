# Q5 — Per-particle host↔GPU synchronisation and small-copy inventory (CUDA E-step, local-search auto-refine)

Source: `/opt/relion-opt-tools/testbed/src/relion` (RELION 5.1.1, afdd816 + build fixes, HEAD `7fcce363`).
Method: code reading only (nothing built or run). All line numbers refer to that tree.

Regime: single-class 3D auto-refine, local searches (HEALPix order 5), 2D images, 1 image per particle, CTF on, `--norm --scale`, `--pad 1`, adaptive oversampling 1, no helical, no multibody, no CC (`--firstiter_cc` off), `--zero_mask` (see §0.3), CachedAlloc=ON, built with `--default-stream per-thread` (`cmake/BuildTypes.cmake:6`).

Abbreviations: **AMOI** = `src/acc/acc_ml_optimiser_impl.h`, **UI** = `src/acc/utilities_impl.h`, **CUB** = `src/acc/cuda/cuda_utils_cub.cuh`, **AHF** = `src/acc/acc_helper_functions.h`, **AHFI** = `src/acc/acc_helper_functions_impl.h`, **PTR** = `src/acc/acc_ptr.h`, **CA** = `src/acc/cuda/custom_allocator.cuh`, **PP** = `src/acc/acc_projector_plan_impl.h`, **AMO** = `src/acc/acc_ml_optimiser.h`. **PT** = `cudaStreamPerThread`; **CS** = `accMLO->classStreams[iclass]` (here only `classStreams[0]`).

---

## 0. Summary of findings

### 0.1 The code-derived counts match the nsys counts

| per particle | from code (this report) | nsys (measured) |
|---|---|---|
| `cudaStreamSynchronize` | **63** (§1.1) | 63 |
| `cudaMemcpyAsync` | **59** = 33 H2D + 24 D2H + 2 D2D (§1.2, §1.3) | 59 (H2D ≈35, D2H ≈24) |
| D2H bytes | 28·S + O(W) ≈ 0.46 MB at C=180 (§1.2) | 0.45 MB |
| H2D bytes | 270 KB + 48·S + ≈1.1 KB·N_fo (§2) | 1.09 MB |
| `cudaEventCreate`/Record/Destroy | **70** deferred frees (§1.5) | 72 |
| cub reductions returning a host value | 8 (2 Sum, 2 Min, 2 Max, 2 ArgMax), plus 1 DeviceSelect count (§1.4) | ≈8 |

Because the counts match exactly, the inventory below should be complete for this regime.

### 0.2 Structural facts that drive everything else

1. **Every host buffer is pageable.** `AccPtr::hostAlloc()` and the sized constructors use `posix_memalign` (PTR:147, 162, 498). No file in `src/` calls `cudaHostAlloc`, `cudaMallocHost` or `cudaHostRegister` (grep).
   - A `cudaMemcpyAsync` from device into pageable memory returns only after the copy has finished, so all 24 D2H copies block the host like a stream sync, on top of the 63 explicit syncs.
   - H2D copies from pageable memory are staged through a driver bounce buffer (an extra CPU memcpy of about 1.1 MB per particle), and the driver may synchronise with the stream.
2. **Two streams with no implicit ordering between them.**
   - All `AccPtr`s use PT: `AccPtrFactory ptrFactory(allocator, cudaStreamPerThread)` at `cuda_ml_optimiser.cu:283`, and `transformer1` at `cuda_ml_optimiser.h:113`.
   - The diff2, weight, wavg and backprojection kernels run on `classStreams[iclass]`. Those streams are created with `cudaStreamCreate` (`cuda_ml_optimiser.cu:244`): they are blocking streams, which synchronise only with the *legacy* stream, never with PT.
   - So every PT→CS hand-over is done with a host-side `cudaStreamSynchronize` pair (CS loop + PT). That accounts for 16 of the 63 syncs.
3. **Device memory: one `CudaCustomAllocator` per device, shared by all host threads** (`cuda_ml_optimiser.cu:151`, `cuda_ml_optimiser.h:124`).
   - Every `alloc()` takes the global OMP lock and walks the whole allocation list, calling `cudaEventQuery` on each pending free (CA:490-492, 152-181).
   - Every `AccPtr::freeDevice()` creates and records a new event (PTR:1307-1308 → CA:101-102); `_free()` destroys it later (CA:371).
   - Per particle this means 70 device allocations with deferred, event-backed frees, plus 9 cub temp-storage allocations freed immediately: 79 allocator lock round-trips.
   - With CachedAlloc=OFF each of these 79 becomes a real `cudaMalloc`/`cudaFree` (CA:585, 420).
4. **Most syncs are redundant.** 25 of the 63 are same-stream syncs with no host consumer, and 16 are cross-stream joins that an event can replace. The data the host actually needs is about a dozen scalars per particle, plus three arrays: `Mcoarse_significant` (1.3 KB), the per-shell `wdiff2s` sums and the power spectrum.
5. **The large H2D volume is mostly image-sized Fourier arrays, not index arrays.** About 72 % of the 1.1 MB/particle is `48·S` bytes of image-sized arrays:
   - Fimg / corr_img uploaded twice, once for coarse and once for fine. When `image_coarse_size == image_current_size` the two uploads are bitwise identical.
   - Store-phase Fimgs / ctfs / Minvsigma2s.
   - The masked and unmasked Fourier images are computed on the GPU, copied D2H (`2·8·S`) and then uploaded again three times.

### 0.3 Notation and dimensions used for sizes

| symbol | meaning | value used |
|---|---|---|
| B | full box | 256 → real image B² = 65 536 px |
| C | `image_current_size` | 200 as specified (the measured D2H bytes imply **C ≈ 178–180**, see §2) |
| S | complex pixels of the current-size half-transform, (C/2+1)·C | 20 200 at C=200; 16 380 at C=180 |
| Cc | `image_coarse_size` | equal to C in this regime (ml_optimiser.cpp:5783-5797: coarse_res = (1.875°/360)·π·D/1.2 is finer than the current resolution) |
| N_co | coarse orientations with non-zero prior (`sp.nr_dir·sp.nr_psi`) | 145 |
| T_c, T_f | coarse / fine translations | 9 / 36 |
| N_cw | coarse weights = N_co·T_c | 1 305 |
| N_fo | `FineProjectionData.orientationNumAllClasses` = 8 × (#coarse orientations with ≥1 significant sample) | ≤ 1 160 (upper bound); 80–400 for 10–50 significant orientations |
| D | fine `dataSize` = N_fo·T_f | ≤ 41 760 |
| W | significant fine samples (`newDataSize`) ≈ 32 × #significant coarse samples | 320–3 200 |
| XFLOAT | float; index arrays are `size_t` (8 B) | |

`--zero_mask` assumption: the measured 63 syncs match the zero-mask path exactly. With noise masking (`!do_zero_mask`) the per-particle cost changes as follows:
- **Removed:** AMOI:649-655 (2 cub sums, 4 syncs).
- **Added:** `makeNoiseImage` (UI:241-293), which costs:
  - 1 H2D, `NoiseSpectra` (UI:257);
  - 1 sync (UI:258);
  - a 2048-state `curand_init` kernel every particle (UI:262);
  - 3 more device allocations.

---

## 1. Inventory (per particle, in execution order)

Disposition column = which change in §3 removes it (Q5-n), or **KEEP** if the host really consumes the result.

### 1.1 `cudaStreamSynchronize` points (63)

| # | file:line | call | stream | what it waits for | host consumes? | disposition |
|---|---|---|---|---|---|---|
| **getFourierTransformsAndCtfs** | | | | | | |
| 1 | UI:390 | `temp.streamSync()` (TranslateAndNormCorrect) | PT | H2D of raw image (UI:389) | no; same-stream kernels follow, and the pageable source has already been staged | Q5-1 |
| 2 | UI:453 | `transformer1.reals.streamSync()` (normalizeAndTransformImage, call AMOI:521, unmasked) | PT | D2D copy UI:445 + centerFFT | no | Q5-1 |
| 3 | UI:455 | `fouriers.streamSync()` | PT | cuFFT R2C (stream set at cuda_fft.h:284) | no | Q5-1 |
| 4 | UI:466 | `fouriers.streamSync()` | PT | `multiply` scale kernel UI:458 | no | Q5-1 |
| 5 | AHFI:2253 | `cudaStreamSynchronize(d_out.getStream())` (windowFourierTransform2) | PT | `deviceInitComplexValue` AHFI:2251 | no | Q5-1 |
| 6 | UI:473 | `fouriers.streamSync()` | PT | window kernel | no | Q5-1 |
| 7 | UI:476 | `d_Fimg.streamSync()` | PT | D2H of unmasked Fimg (UI:475) | yes: builds `op.Fimg_nomask` (AMOI:539-543), but only to upload it again in store (AMOI:3047-3051) | KEEP (Q5-10 removes it) |
| 8–12 | UI:453, 455, 466; AHFI:2253; UI:473 | same five syncs for the masked image (call AMOI:689) | PT | as 2–6 | no | Q5-1 |
| 13 | UI:476 | `d_Fimg.streamSync()` | PT | D2H of masked Fimg | yes: `op.Fimg` (AMOI:860-865), re-uploaded three times later | KEEP (Q5-10) |
| 14 | AMOI:649 | `softMaskSum.streamSync()` | PT | softMaskBackgroundValue kernel | no | Q5-1 |
| 15 | CUB:190 | `getSumOnDevice(softMaskSum_bg)` (AMOI:652) | PT | cub Sum + D2H of 4 B | only as `bg_val`, a kernel argument of cosineFilter (AMOI:662-669) | Q5-4 |
| 16 | CUB:190 | `getSumOnDevice(softMaskSum)` (AMOI:653) | PT | as 15 | as 15 | Q5-4 |
| 17 | AMOI:654 | `softMaskSum.streamSync()` | PT | nothing new | no | Q5-1 |
| 18 | AMOI:676 | `cudaStreamSynchronize(PT)` after cosineFilter | PT | cosineFilter | no | Q5-1 |
| 19 | AMOI:716 | `spectrumAndXi2.streamSync()` | PT | `accInit` | no | Q5-1 |
| 20 | AMOI:758 | `spectrumAndXi2.streamSync()` | PT | powerClass kernel | no; the D2H follows on the same stream | Q5-1 |
| 21 | AMOI:760 | `spectrumAndXi2.streamSync()` | PT | D2H AMOI:759 | yes: `op.highres_Xi2_img` is a kernel argument (AMOI:1295, diff2-fine AHFI:1861ff); `op.power_img` is used at AMOI:3515 | KEEP (deferrable, §3 note) |
| **accDoExpectationOneParticle** | | | | | | |
| 22 | AMOI:3854 | `Mweight.streamSync()` | PT | `deviceInitValue` AMOI:3851 | no; row 24 covers the cross-stream use | Q5-1 |
| **getAllSquaredDifferencesCoarse** | | | | | | |
| 23 | AMOI:1306 | `cudaStreamSynchronize(classStreams[i])` (loop at 1305) | CS | previous work on CS (nothing new) | no | Q5-2 |
| 24 | AMOI:1307 | `cudaStreamSynchronize(PT)` | PT | makes the PT H2D (1271, 1273, 1286), `allWeights` init/add (1163, 1291) and projector-plan Euler kernel (PP:303-406) visible to the CS diff2 | no; cross-stream dependency only | Q5-2 (event) |
| 25 | AMOI:1373 | sync CS (loop 1372) | CS | diff2_coarse + mapAllWeightsToMweights | no; cross-stream to the PT getMin | Q5-2 |
| 26 | AMOI:1374 | sync PT | PT | — | no | Q5-2 |
| 27 | CUB:158 | `getMinOnDevice(allWeights)` (AMOI:1408) | PT | cub Min + D2H of 4 B | `op.min_diff2`: kernel argument (AMOI:2196); host needs it only at AMOI:3575 (dLL) | Q5-4 |
| **convertAllSquaredDifferencesToWeights, coarse (ipass 0)** | | | | | | |
| 28 | AMOI:2187 | `pdf_offset.streamSync()` | PT | H2D 2175-2176 | no | Q5-1 |
| 29 | CUB:126 | `getMaxOnDevice(ipartMweight)` (AMOI:2201) | PT | cub Max + D2H | only `50 - weights_max`, a kernel argument (AMOI:2208) | Q5-4 |
| 30 | AMOI:2214 | `cudaStreamSynchronize(PT)` | PT | kernel_exponentiate | no; the filter follows on PT | Q5-1 |
| 31 | CUB:324 | `filterOnDevice` count (AMOI:2241) | PT | cub DeviceSelect + D2H | yes: `filteredSize` sizes `sorted`/`cumulative_sum` (2260-2268) and is cub's `num_items` | KEEP |
| 32 | PTR:1129 | `getAccValueAt` → `op.sum_weight` (AMOI:2275) | PT | D2H 4 B | only to form the threshold argument | Q5-5 |
| 33 | AHF:212 | `findThresholdIdxInCumulativeSum` (AMOI:2278) | PT | kernel + D2H 8 B | thresholdIdx → nr_significant (metadata AMOI:2321) | Q5-5 |
| 34 | PTR:1129 | `getAccValueAt` → significant_weight (AMOI:2309) | PT | D2H 4 B | only as the arrayOverThreshold kernel argument (2336) | Q5-5 |
| 35 | CUB:54 | `getArgMaxOnDevice(unsorted_ipart)` (AMOI:2312) | PT | cub ArgMax + D2H 8 B | **result unused** when adaptive_oversampling≠0: `op.max_weight` is reset at 1988 and overwritten at 2530; `coarseIdx` is read only at 2868 when adaptive_oversampling==0 | Q5-5 (drop) |
| 36 | AMOI:2335 | `cudaStreamSynchronize(PT)` | PT | nothing new (row 35 already synced) | no | Q5-1 |
| 37 | AMOI:2338 | `cudaStreamSynchronize(PT)` | PT | D2H `Mcoarse_significant` (2337) | yes: `generateProjectionSetupFine` (AHFI:291) and `makeJobsForDiff2Fine` (AHFI:58) read it on the host | KEEP (becomes the single coarse sync) |
| **getAllSquaredDifferencesFine** | | | | | | |
| 38 | AMOI:1440 | `FinePassWeights.weights.streamSync()` | PT | init 1439 | no | Q5-1 |
| 39 | AMOI:1759 | sync CS (loop 1758) | CS | — | no | Q5-2 |
| 40 | AMOI:1760 | sync PT | PT | makes H2D 1596-1599, 1690-1691, 1747, 1749-1751 and init 1439 visible to CS | no | Q5-2 |
| 41 | AMOI:1848 | sync CS (loop 1847) | CS | diff2_fine | no | Q5-2 |
| 42 | AMOI:1849 | sync PT | PT | — | no | Q5-2 |
| 43 | CUB:158 | `getMinOnDevice(FinePassWeights.weights)` (AMOI:1882) | PT | cub Min + D2H | `op.min_diff2`: kernel argument (2412) + dLL | Q5-4 |
| **convert, fine (ipass 1)** | | | | | | |
| 44 | AMOI:2364 | sync CS (loop 2363) | CS | — | no | Q5-2 |
| 45 | AMOI:2365 | sync PT | PT | makes `pdf_*` (1977-1978, 2175-2176) visible to the CS exponentiate | no | Q5-2 |
| 46 | AMOI:2375 | `pdf_offset.streamSync()` | PT | already covered by 45 | no | Q5-1 |
| 47 | CUB:126 | `getMaxOnDevice(thisClassPassWeights.weights)` (AMOI:2422) | **CS** (slice stream set at 2404) | cub Max + D2H | `50 - weights_max` (kernel argument at 2441) and `op.min_diff2 += …` (2445) | Q5-4 |
| 48 | AMOI:2452 | sync CS (loop 2451) | CS | kernel_exponentiate | no | Q5-2 |
| 49 | AMOI:2453 | sync PT | PT | — | no | Q5-2 |
| 50 | AMOI:2481 | `cudaStreamSynchronize(PT)` | PT | D2H weights (2475) | only the store map (AMOI:3251-3253) | KEEP as the single fine sync (Q5-5); Q5-7 removes the D2H |
| 51 | PTR:1129 | `getAccValueAt` → `op.sum_weight` (2504) | PT | D2H 4 B | yes (wavg/BP/collect arguments, pmax, dLL) | Q5-5 (batched) |
| 52 | AHF:212 | findThreshold (2523) | PT | kernel + D2H | only to obtain significant_weight | Q5-5 |
| 53 | PTR:1129 | `getAccValueAt` → significant weight (2524) | PT | D2H | yes (kernel arguments 2785, 3411) | Q5-5 (batched) |
| 54 | CUB:54 | `getArgMaxOnDevice(PassWeights.weights)` (2527) | PT | cub ArgMax + D2H | yes (fineIdx and max_weight → metadata, pmax) | Q5-5 (batched) |
| **storeWeightedSums** | | | | | | |
| 55 | AMOI:2749 | `cudaStreamSynchronize(PT)` | PT | H2D bundleSWS / oo_otrans | no | Q5-1 |
| 56 | AMOI:2820 | `cudaStreamSynchronize(PT)` | PT | D2H p_weights / p_thr (2814-2815) | yes, but nothing needs the host loop (2822-2855) before the end of the function | Q5-8 (merge with row 63) |
| 57 | AMOI:3157 | sync CS (loop 3156) | CS | nothing pending (CS is idle since row 48) | no | Q5-1 |
| 58 | AMOI:3158 | sync PT | PT | — | no | Q5-1 |
| 59 | AMOI:3267 | sync CS (loop 3266) | CS | — | no | Q5-2 |
| 60 | AMOI:3268 | sync PT | PT | makes trans_xyz 3016, Fimgs 3051, ctfs 3099, Minvsigma2s 3118, wdiff2s init 3136 and sorted_weights 3258 visible to CS wavg/BP | no | Q5-2 |
| 61 | AMOI:3451 | sync CS (loop 3450) | CS | wavg (writes wdiff2s) + backproject | no | Q5-2 |
| 62 | AMOI:3452 | sync PT | PT | — | no | Q5-2 |
| 63 | AMOI:3455 | `cudaStreamSynchronize(PT)` | PT | D2H wdiff2s (3454) | yes (sigma2_noise, norm and scale sums, 3468-3494) | KEEP (end-of-particle sync) |

Tally:

| disposition | rows | syncs |
|---|---|---|
| Q5-1 | 1–6, 8–12, 14, 17–20, 22, 28, 30, 36, 38, 46, 55, 57, 58 | 25 |
| Q5-2 | 23–26, 39–42, 44, 45, 48, 49, 59–62 | 16 |
| Q5-4 | 15, 16, 27, 29, 43, 47 | 6 |
| Q5-5 | 32–35, 51–54 | 8 |
| Q5-8 | 56 | 1 |
| KEEP | 7, 13, 21, 31, 37, 50, 63 | 7 (Q5-10 later removes 7 and 13) |

Note that `DEBUG_HANDLE_ERROR(x)` expands to `(x)` in release builds (`cuda_settings.h:44`), so all the "debug" syncs still execute.

### 1.2 D2H copies (24) and D2D copies (2)

All D2H destinations are pageable (posix_memalign or the stack), so each one also blocks the host until it completes.

| # | file:line | data | bytes / particle (C=200) | host consumer | needed? | disposition |
|---|---|---|---|---|---|---|
| D1 | UI:475 (via AMOI:521) | unmasked `d_Fimg` (current size) | 8·S = 161 600 | demodulatePhase/divideByMtf (AMOI:539-540) → `op.Fimg_nomask` → re-uploaded as store `Fimgs` (3047-3051) | only as a round trip | Q5-10 |
| D2 | UI:475 (via AMOI:689) | masked `d_Fimg` | 161 600 | `op.Fimg` → coarse/fine `Fimg_`, store `Fimgs` | only as a round trip | Q5-10 |
| D3, D4 | CUB:189 (AMOI:652, 653) | soft-mask sums | 4 + 4 | `bg_val` kernel argument | no | Q5-4 |
| D5 | AMOI:759 | `spectrumAndXi2` | (B/2+2)·4 = 520 | `op.power_img`, `op.highres_Xi2_img` | yes | KEEP |
| D6 | CUB:157 (AMOI:1408) | coarse min diff2 | 4 | kernel argument + dLL | dLL only, at the end | Q5-4 |
| D7 | CUB:125 (AMOI:2201) | coarse max weight | 4 | kernel argument | no | Q5-4 |
| D8 | CUB:323 (AMOI:2241) | filter count | 4 | allocation size / cub `num_items` | yes | KEEP |
| D9 | PTR:1128 (AMOI:2275) | cumsum[n-1] | 4 | threshold | no | Q5-5 |
| D10 | AHF:211 (AMOI:2278) | threshold idx | 8 | nr_significant | batchable | Q5-5 |
| D11 | PTR:1128 (AMOI:2309) | sorted[idx] | 4 | arrayOverThreshold argument | no | Q5-5 |
| D12 | CUB:53 (AMOI:2312) | coarse ArgMax pair | 8 | **unused** (see row 35) | no | Q5-5 |
| D13 | AMOI:2337 | `Mcoarse_significant` (bool) | N_cw = 1 305 | fine projection setup / job making | yes | KEEP |
| D14 | AMOI:3916 | `FinePassWeights.weights` (size W after 1876) | 4·W = 1.3–12.8 KB | **none**: overwritten by D17 before any host read | no (dead) | Q5-6a |
| D15 | CUB:157 (AMOI:1882) | fine min diff2 | 4 | kernel argument + dLL | end only | Q5-4 |
| D16 | CUB:125 (AMOI:2422) | fine max (per class) | 4 | kernel argument + min_diff2 adjustment | no | Q5-4 |
| D17 | AMOI:2475 | `PassWeights.weights` | 4·W | store host scatter (3251-3253) only | not if the scatter runs on the device | Q5-7 |
| D18 | PTR:1128 (2504) | sum_weight | 4 | yes | batch | Q5-5 |
| D19 | AHF:211 (2523) | threshold idx | 8 | no | — | Q5-5 |
| D20 | PTR:1128 (2524) | significant_weight | 4 | yes | batch | Q5-5 |
| D21 | CUB:53 (2527) | fine ArgMax pair | 8 | yes | batch | Q5-5 |
| D22 | AMOI:2814 | `p_weights` | 4·nBlk (nBlk = collect jobs ≤ N_fo) | wsum_pdf_direction, sumw_group, pdf_class | yes | Q5-8 (merge) |
| D23 | AMOI:2815 | `p_thr_wsum_prior_offsetxyz_class` | 16·nBlk | sigma2_offset (+2D priors) | yes | Q5-8 (merge) |
| D24 | AMOI:3454 | `wdiff2s` (AA, XA, sum) | (2K+1)·S·4 = 12·S = 242 400 | per-shell reductions 3468-3494 | yes (or reduce on the device; not bitwise, §3 note) | KEEP |
| X1, X2 | UI:445 → PTR:960 | D2D `d_img → transformer1.reals` (calls AMOI:521, 689) | B²·4 = 262 144 each | device only | avoidable by writing the translate output straight into `transformer1.reals` | minor |

Total D2H ≈ 2·8S + 12S + O(W) = **28·S** ≈ 566 KB at C=200, or **459 KB at C=180**. The measured 0.45 MB/particle therefore pins C ≈ 178–180 (§2).

### 1.3 H2D copies (33)

All sources are pageable. N = see the notation table.

| # | file:line | data | bytes / particle | could be avoided / computed on device? | disposition |
|---|---|---|---|---|---|
| H1 | UI:389 | raw image `temp` (host double→float, UI:386-387) | B²·4 = 262 144 | No; this is the input. It can be async/pinned (and with `--preread_images` the float source could be uploaded directly, skipping the float→double→float round trip of AMOI:262-266 + UI:386) | Q5-3 |
| H2–H5 | PP:271, 277, 282, 284 | coarse plan `iorientclasses` (8·N_co = 1 160), `alphas`/`betas`/`gammas` (4·N_co = 580 each) | 2 900 | small; bundle them | Q5-8b |
| H6 | AMOI:1271 | coarse `trans_xyz` | 3·T_c·4 = 108 | constant per (iteration, optics group) | Q5-6d |
| H7 | AMOI:1273 | coarse `Fimg_` = Fimg/(scale·ctf) | 8·S = 161 600 | yes: derive from the device `d_Fimg` | Q5-10 |
| H8 | AMOI:1286 | coarse `corr_img` = Minvsigma2·ctf²·scale² | 4·S = 80 800 | yes: derive from the per-shell σ² + ctf | Q5-10 |
| H9–H11 | AMOI:1977, 2175, 2176 | `pdfs` (double, 8·N_co = 1 160), `pdf_offset_zeros` (9), `pdf_offset` (36) | 1 205 | bundle | Q5-8e |
| H12 | AHF:204 | `idx` init (`putOnDevice`) | 8 | `cudaMemsetAsync` | Q5-5 |
| H13 | AMOI:1596 | fine `trans_xyz` | 3·T_f·4 = 432 | per-iteration constant | Q5-6d |
| H14 | AMOI:1598 | fine `Fimg_` | 8·S = 161 600 | **bitwise duplicate of H7** when `image_coarse_size==image_current_size` and `strict_highres_exp<=0` | Q5-6c |
| H15 | AMOI:1599 | fine `corr_img` | 4·S = 80 800 | **duplicate of H8** under the same condition (`do_ctf_invsig` is false, ml_optimiser.cpp:6842) | Q5-6c |
| H16, H17 | AMOI:1690, 1691 | `jobOrigin`, `jobExtent` (size_t) | 8·k each (k ≤ W) | bundle | Q5-8c |
| H18 | AMOI:1747 | `AllEulers` (host-generated, AHFI:198-262) | 36·N_fo (41 760 @1160) | bundle; keep for store | Q5-8c |
| H19–H21 | AMOI:1749, 1750, 1751 | `rot_id`, `rot_idx`, `trans_idx` (size_t), **full D elements**, of which only W are used (`setDataSize(newDataSize)` happens later, at 1876) | 3·8·D = 1 002 240 @N_fo=1160; 69–346 KB at N_fo 80–400 | upload only W elements, as one copy | Q5-6b |
| H22–H24 | AMOI:1977, 2175, 2176 (fine pass) | `pdfs`, `pdf_offset_zeros`, `pdf_offset` | 1 205 | **identical to H9–H11** (same idir/ipsi/itrans/priors/old_offset) | Q5-6e |
| H25 | AHF:204 | `idx` init (fine) | 8 | memset | Q5-5 |
| H26 | AMOI:2743 | `bundleSWS` (whole allocated size 16·N_fo, not the packed size) | 16·N_fo | bundle with H27 | Q5-8d |
| H27 | AMOI:2744 | `oo_otrans` | 4·4·T_f·K = 576 | — | Q5-8d |
| H28 | AMOI:3016 | store `trans_xyz` | 432 | **bitwise duplicate of H13** (same formula and oversampling) | Q5-6d |
| H29 | AMOI:3051 | `Fimgs` (masked + unmasked, re/im) | 16·S = 323 200 | yes: both images already existed on the device (D1/D2) | Q5-10 |
| H30 | AMOI:3099 | `ctfs` = local_Fctf·part_scale | 4·S = 80 800 | derive on the device from one Fctf upload | Q5-10 |
| H31 | AMOI:3118 | `Minvsigma2s` | 4·S = 80 800 | derive on the device from the per-shell σ² (≤ C/2+1 values) + Mresol (cached per optics group) | Q5-10 |
| H32 | AMOI:3238 | store `eulers` | 36·N_fo | **duplicate of H18** (same ProjectionData slice, same MBL/MBR, 1 image) | Q5-6f |
| H33 | AMOI:3258 | `sorted_weights` (host scatter 3248-3253) | 4·T_f·N_fo = 144·N_fo (167 040 @1160) | scatter on the device from the resident weights / rot_idx / trans_idx | Q5-7 |

### 1.4 cub calls (all in CUB, called from AMOI)

| call | AMOI line | host result? | sync | temp storage | output alloc / free | disposition |
|---|---|---|---|---|---|---|
| `getSumOnDevice` ×2 | 652, 653 | yes (4 B each) | CUB:190 | `allocator->alloc` CUB:185, freed immediately CUB:192 | `val` AccPtr CUB:176-177 → event at free | Q5-4 (output to device) |
| `getMinOnDevice` (coarse) | 1408 | yes | CUB:158 | CUB:153 / 160 | CUB:144-145 | Q5-4 |
| `getMaxOnDevice` (coarse) | 2201 | yes | CUB:126 | CUB:121 / 128 | CUB:112-113 | Q5-4 |
| `filterOnDevice` (DeviceSelect::If) | 2241 | yes (count) | CUB:324 | CUB:319 / 326 | CUB:311-312 | KEEP |
| `sortOnDevice` (RadixSort) | 2270 | no | — | CUB:217, deferred free with event CUB:221-222 | — | Q5-9 (persistent temp) |
| `scanOnDevice` (InclusiveSum) | 2271 | no | — | CUB:350, event CUB:354-355 | — | Q5-9 |
| `getArgMaxOnDevice` (coarse) | 2312 | yes (unused) | CUB:54 | CUB:49 / 56 | CUB:40-41 | Q5-5 (drop) |
| `getMinOnDevice` (fine) | 1882 | yes | CUB:158 | | | Q5-4 |
| `getMaxOnDevice` (fine, per class) | 2422 | yes | CUB:126 (CS) | | | Q5-4 |
| `sortOnDevice` / `scanOnDevice` (fine) | 2498, 2499 | no | — | events | — | Q5-9 |
| `getArgMaxOnDevice` (fine) | 2527 | yes | CUB:54 | | | Q5-5 (result to device, batched D2H) |

Numerics note: min, max and argmax are exact and order-independent, and Sum/Scan/Sort keep the same cub calls, so redirecting their *outputs* to device memory is bitwise neutral.

### 1.5 Event creation (deferred frees): 70 per particle

Mechanism:
- `AccPtr::freeDevice()` calls `alloc->markReadyEvent(stream)` (PTR:1307-1308), which runs `cudaEventCreate` + `cudaEventRecord` (CA:101-102, timing events, i.e. not `DisableTiming`).
- The record is reclaimed by `cudaEventQuery` in `_freeReadyAllocs` on a later `alloc()` (CA:165), then `cudaEventDestroy` (CA:371).
- The sort/scan temp buffers do the same explicitly (CUB:221, 354).

| stage | device allocations freed with an event (file:line of the allocation) | count |
|---|---|---|
| getFourierTransformsAndCtfs | `d_img` AMOI:427; `temp` UI:384; `d_Fimg` UI:465 ×2; `softMaskSum`, `softMaskSum_bg` AMOI:630-631; Sum `val` CUB:177 ×2; `spectrumAndXi2` AMOI:714 | 9 |
| accDoExpectationOneParticle | `Mweight` AMOI:3850; `FinePassWeights` ×5 (AMO:385-393 via AMOI:3901); `bundleSWS` AMOI:3940 | 7 |
| coarse diff2 | plan `iorientclasses` PP:271, `eulers` PP:274, `alphas`/`betas`/`gammas` PP:277, 282, 284; `allWeights` AMOI:1161; `Fimg_`, `trans_xyz`, `corr_img` AMOI:1187-1189; Min `val` CUB:145 | 10 |
| coarse convert | `pdf_orientation`, `_zeros`, `pdf_offset`, `_zeros`, `pdfs` AMOI:1948-1959; Max `val`; `filtered` 2235; `num_selected_out` CUB:312; `sorted`, `cumulative_sum` 2267-2268; sort temp; scan temp; `idx` AHF:201-204; ArgMax `max_pair` CUB:41; `Mcoarse_significant` 2327 | 15 |
| fine diff2 | `Fimg_`, `trans_xyz`, `corr_img` 1487-1489; `AllEulers` 1610; `jobOrigin`, `jobExtent` 1688-1689 (freed when packed into bundleSWS, PTR:1584); Min `val` | 7 |
| fine convert | 5 × `pdf_*`; Max `val`; `sorted`, `cumulative_sum` 2495-2496; sort temp; scan temp; `idx`; ArgMax pair | 12 |
| storeWeightedSums | `oo_otrans` 2648; `p_weights`, `p_thr…` 2762-2763; `trans_xyz` 2958; `Fimgs` 3041; `ctfs` 3086; `Minvsigma2s` 3109; `wdiff2s` 3135; `sorted_weights` 3147; `eulers[iclass]` 3237 | 10 |
| **total** | | **70** (nsys: 72) |

On top of these, 9 cub temp buffers are allocated and freed without an event (Sum ×2, Min ×2, Max ×2, ArgMax ×2, Select ×1). That gives **79 `CudaCustomAllocator::alloc()` calls per particle**, each taking the device-global lock (CA:490) and scanning the full list.

---

## 2. Large H2D buffers: where the ~1.1 MB/particle comes from

Byte model built from §1.3: **H2D = 269 KB + 48·S + 1 096·N_fo + 16·k** bytes per particle.

| component | rows | bytes | C=200 (S=20 200) | C=180 (S=16 380) | pageable? | could be on device? |
|---|---|---|---|---|---|---|
| raw image | H1 | 4·B² | 262 KB | 262 KB | yes (`temp`, posix_memalign) | no (input), but can be async and prefetched |
| coarse Fimg_ + corr_img | H7, H8 | 12·S | 242 KB | 197 KB | yes | yes: Fimg already lives on the device as `d_Fimg` before D2; corr_img = f(σ²(shell), ctf, scale) |
| fine Fimg_ + corr_img | H14, H15 | 12·S | 242 KB | 197 KB | yes | bitwise duplicate of the coarse pair (Cc = C) → reuse |
| store Fimgs | H29 | 16·S | 323 KB | 262 KB | yes | yes (D1 + D2 round trip) |
| store ctfs + Minvsigma2s | H30, H31 | 8·S | 162 KB | 131 KB | yes | yes (derive from Fctf + per-shell σ²) |
| index arrays rot_id / rot_idx / trans_idx | H19–H21 | 24·36·N_fo = 864·N_fo | up to 1.0 MB @N_fo=1160 | — | yes | upload W instead of D elements (24·W) |
| sorted_weights | H33 | 144·N_fo | up to 167 KB | — | yes | scatter on the device |
| Euler matrices ×2 | H18, H32 | 72·N_fo | up to 84 KB | — | yes | one upload (or build on the device from rot/tilt/psi) |
| everything else | H2–H6, H9–H13, H16, H17, H22–H28 | ≈7 KB + 16·N_fo + 16·k | | | yes | bundle |

**Calibration against nsys:**
- D2H is 28·S + O(W). The measured 0.45 MB gives S ≈ 16 000, i.e. **C ≈ 178–180**, not 200.
- With C = 180, the fixed H2D is 269 KB + 786 KB = 1 055 KB. The measured 1.09 MB then leaves only about 35 KB for the N_fo-dependent terms, so **N_fo is about 30** (roughly 4 significant coarse directions, as expected for a converged local search).
- So in this dataset about 96 % of the H2D volume is the raw image plus image-sized Fourier arrays. The orientation and index arrays are negligible here, but they become dominant (≈1.2 MB) when many coarse orientations are significant (early local iterations, or the 1 160-orientation upper bound).

**Pinned or pageable:** every source is pageable (PTR:147/162/498). The two image-sized D2H copies and wdiff2s (D1, D2, D24) also land in pageable memory, so they are synchronous.

**What can be computed on the device instead of copied:**
- **CTF image.** Computed on the host (`ctf.getFftwImage`, AMOI:838, double, full 129×256 grid) and then windowed (ml_optimiser.cpp:6881). It reaches the device three times, folded into corr_img (H8, H15) and ctfs (H30).
  - Minimum change: upload `local_Fctf` once (8·S as double, or 4·S as float) and derive corr_img, ctfs and Fimg_ on the device (Q5-10).
  - Full device CTF: a kernel taking the ~10 CTF scalars would also remove the host `getFftwImage` cost. It is not bitwise (device vs glibc `sincos`, ≤1 ulp in double, which almost never changes the float result; well within 1e-6). It would have to reproduce `ctf_premultiplied` (AMOI:842-848), `do_ctf_padding`, `intact_ctf_first_peak`, `ctf_phase_flipped` and the even-Zernike aberrations. Recommended only after Q5-10.
- **Projections.** No per-particle projection data is uploaded: the reference volume is uploaded once per iteration (`projectors[].initMdl`, cuda_ml_optimiser.cu:127), and the kernels project on the fly.
  - Coarse Euler matrices are already built on the device from alphas/betas/gammas (PP:303-406).
  - Fine/store Euler matrices are built on the host (`generateEulerMatrices`, AHFI:198-262, with a 3×3 inverse per orientation) and uploaded twice (H18, H32). They could be built on the device from rot/tilt/psi (12 B instead of 36 B per orientation), but this is not bitwise: `Matrix2D::inv()` order and libm. Low value.
- **Fimg.** Computed on the device (cuFFT + window), copied down (D1, D2), modified on the host only by `demodulatePhase` and `divideByMtf` (AMOI:539-540, 860-861; these are no-ops unless odd Zernike terms or an MTF are set), windowed and scaled, then uploaded three times (H7, H14, H29). This is the largest avoidable round trip: 2·8·S down plus 24·S up ≈ 0.95 MB at C=200 (Q5-10).
- **Translation matrices (`trans_xyz`).** Depend only on `sampling.translations_*`, `my_pixel_size` and `image_full_size[optics_group]` (no tomo/helical), so they are constant per iteration. Computed and uploaded three times per particle (H6, H13, H28), where H13 and H28 are identical. Cache them per thread (Q5-6d).
- **Minvsigma2.** `1/(sigma2_fudge·σ²[remap(ires)])` with `ires = Mresol[n]` (ml_optimiser.cpp:6892-6900). Only ≤ C/2+1 distinct values per optics group and iteration. Upload the per-shell table plus the Mresol map once per iteration and expand on the device (H8/H15/H31 → 0). Bitwise reproducible if the device computes `1./(fudge*sigma2)` in double with `__ddiv_rn`/`__dmul_rn`, then casts exactly as the host does.

---

## 3. Prioritised change list (top 10)

Ordering: removed syncs per unit of risk and effort.
- Q5-1 and Q5-2 are deletions or mechanical replacements.
- Q5-3 is the prerequisite that makes the removals pay off. With pageable host memory, every remaining D2H is still a host-blocking point.
- Q5-4 to Q5-8 keep results on the device and batch what the host needs.
- Q5-9 removes allocator and event traffic.
- Q5-10 is the structural "image stays on the GPU" change.

"Δ" means the per-particle change for this regime (K=1).

### Q5-1: Delete 25 redundant same-stream syncs. Δ −25 syncs. Numerics: bitwise. Effort: XS

**Delete:**
- UI:390, 453, 455, 466, 473 (rows 1–4, 6, 8–10, 12)
- AHFI:2253 (rows 5, 11); the same-stream sync at AHFI:2260 can go too
- AMOI:649, 654, 676, 716, 758, 1440, 2187, 2214, 2335, 2375, 2749
- AMOI:3156-3158 loop + PT (rows 57, 58)
- AMOI:3854

**Why it is safe:**
- Every buffer involved is an `AccPtr` on PT (`ptrFactory` from cuda_ml_optimiser.cu:283; `transformer1` on PT, cuda_ml_optimiser.h:113; cuFFT plans bound to PT, cuda_fft.h:284/289). The consumer of each synced result is either a later PT operation or nothing.
- Host buffers that feed an H2D copy are pageable today, so the copy has already been staged when `cudaMemcpyAsync` returns. Once Q5-3 is in, pinned buffers live in a per-particle arena that is only reset after the final sync (row 63).
- Device frees are deferred through events recorded on the owning PT stream (PTR:1307-1308), so they stay correctly ordered without host syncs.

**Hygiene in the same patch:**
- `powerClass` (utilities.h:640) ignores its `stream` parameter and launches on stream 0. That is PT only because of `--default-stream per-thread`; pass `stream` explicitly.
- The same applies to `cuda_kernel_initRND`/`RND*` (UI:262, 270, 279) and `cuda_kernel_collect2jobs` (AHFI:2036, 2136).

### Q5-2: Replace the 8 PT↔CS host-sync pairs with event fork/join (or alias CS=PT when K=1). Δ −16 syncs. Numerics: bitwise. Effort: S

**Option A (K=1, simplest).** In `MlOptimiserCuda::resetData()` (cuda_ml_optimiser.cu:242-244):
- if `nr_classes == 1`, set `classStreams[0] = cudaStreamPerThread` instead of calling `cudaStreamCreate`;
- guard the destructor (cuda_ml_optimiser.h:134-136): `if (classStreams[i] != NULL && classStreams[i] != cudaStreamPerThread)`.

All 8 pairs then become same-stream syncs and are deleted.

**Option B (general K).** Add two persistent members to `MlOptimiserCuda`, created once in `resetData()` with `cudaEventCreateWithFlags(..., cudaEventDisableTiming)`: `cudaEvent_t evFork; std::vector<cudaEvent_t> evJoin(nr_classes)`. Then:

```cpp
// fork: PT work -> visible to every class stream
cudaEventRecord(m->evFork, cudaStreamPerThread);
for (k = sp.iclass_min; k <= sp.iclass_max; k++)
    cudaStreamWaitEvent(m->classStreams[k], m->evFork, 0);

// join: class-stream work -> visible to PT
for (k = sp.iclass_min; k <= sp.iclass_max; k++) {
    cudaEventRecord(m->evJoin[k], m->classStreams[k]);
    cudaStreamWaitEvent(cudaStreamPerThread, m->evJoin[k], 0);
}
```

| replace with | AMOI lines |
|---|---|
| fork | 1305-1307, 1758-1760, 2363-2365, 3266-3268 |
| join | 1372-1374, 1847-1849, 2451-2453, 3450-3452 |

Keep the HIP and SYCL branches as they are.

**Lifetime check.** Buffers owned by PT `AccPtr`s but read by CS kernels are freed only after a join point, so their PT-recorded ready events follow the CS work:
- `Fimg_`, `corr_img`, `trans_xyz`, `allWeights`, `AllEulers`, `jobOrigin`/`jobExtent`, `pdf_*`, `Fimgs`, `ctfs`, `Minvsigma2s`, `wdiff2s`, `sorted_weights`;
- coarse `projectorPlans` (freed at the end of `getAllSquaredDifferencesCoarse`, after the 1372-1374 join);
- store `eulers[iclass]`, which already uses CS (setStream at 3205).

The comment at AMOI:3260 ("necessary for multiple ranks on the same GPU") is not a reason to keep the host syncs. Streams are per process, and an event join gives the same ordering inside the process.

### Q5-3: Per-thread pinned host arena for all transfer buffers. Δ 0 explicit syncs, but removes 24 implicit host-blocking D2H and ~1.5 MB/particle of driver staging memcpy. Numerics: bitwise. Effort: M

Without this, Q5-1/Q5-2 only shave off API overhead: each kept D2H (into pageable memory) still blocks until the GPU queue drains.

**Implementation.** A new `src/acc/cuda/pinned_arena.h`:

```cpp
class PinnedArena {
    char *base = nullptr;
    size_t cap = 0, off = 0;
public:
    void reserve(size_t b) {
        if (b > cap) {
            if (base) cudaFreeHost(base);
            HANDLE_ERROR(cudaHostAlloc((void**)&base, b, cudaHostAllocPortable));
            cap = b;
        }
        off = 0;
    }
    void* get(size_t b) {
        size_t a = (off + 255) & ~size_t(255);
        if (a + b > cap) return nullptr;   // fall back to posix_memalign
        off = a + b;
        return base + a;
    }
    void reset() { off = 0; }
};
```

- Add `PinnedArena *arena` to `AccPtrFactory` (PTR:1629ff) and to `AccPtr`, propagated by `make()`.
- In `AccPtr::hostAlloc()` (PTR:467-501): if `arena` is set and `arena->get()` succeeds, use that pointer with `doFreeHost = false`; otherwise keep `posix_memalign`.
- One arena per `MlOptimiserCuda` (one per host thread).
- Call `reserve()` at the start of `accDoExpectationOneParticle` for the worst case of the iteration:
  - 4·B² + 60·S·4 + (36 + 16 + 144 + 72)·N_fo,max + 5·8·D_max;
  - ≈ 4–5 MB at B=256, C=200, N_fo,max = 1 160;
  - reserve 8 MB and grow when needed.
- Call `reset()` at the end of the function, after `storeWeightedSums` returns. All host reads have finished by then, because row 63 is a sync.
- Also put the getAccValueAt/argmax/scalar return slots into one pinned `ParticleResults` struct (used by Q5-4/Q5-5/Q5-8).

**Risk.** Code that silently relies on pageable D2H being synchronous breaks once its buffer is pinned. In this regime every `cpToHost()` is followed by a sync before the host reads (AMOI:759/760, 2337/2338, 2475/2481, 2814-2815/2820, 3454/3455, UI:475/476). The exception is the helical + noise-mask path, AMOI:593-596 (`RandomImage.cpToHost(); RandomImage.getHost(Mnoise)` with no sync), which needs a `streamSync()` added.

### Q5-4: Keep the six reduction scalars on the device. Δ −6 syncs, −6 D2H, −6 events, −12 allocator calls. Numerics: bitwise. Effort: S

**New wrappers in CUB**, writing into caller-provided device memory, with persistent temp storage (Q5-9) and no host copy:

```cpp
template<typename T>
void minToDevice(AccPtr<T>& in, T* d_out, void* d_tmp, size_t tmpBytes, cudaStream_t s) {
    cub::DeviceReduce::Min(d_tmp, tmpBytes, ~in, d_out, in.getSize(), s);
}
// ...and the same pattern for Max and Sum
```

Per-thread persistent device struct:

```cpp
struct DevScalars {
    XFLOAT mask_sum, mask_sum_bg, min_c, max_c, max_f[K];
    double min_diff2;
};
```

| site | change |
|---|---|
| AMOI:652-653 (`bg_val`) | Two `sumToDevice` calls. Give `cosineFilter`/`cuda_kernel_cosineFilter` (UI:562-587) a `const XFLOAT* d_sum, const XFLOAT* d_sum_bg`. Each block computes `XFLOAT bg = (XFLOAT)(__ddiv_rn((double)*d_sum_bg, (double)*d_sum))`, the same rounding sequence as the host `(RFLOAT)a/(RFLOAT)b` → XFLOAT. |
| AMOI:1408 (coarse min) | `minToDevice(allWeights, &d->min_c)`, then a 1-thread kernel sets `d->min_diff2 = (double)d->min_c`. `kernel_weights_exponent_coarse` (utilities.h:1545-1560; kernel in cuda_kernels) takes `const double* d_min_diff2` and uses `(XFLOAT)*d_min_diff2`, exactly as the host does with `(XFLOAT)op.min_diff2` (AMOI:2196). |
| AMOI:2201 (coarse max) | `maxToDevice(ipartMweight, &d->max_c)`. Add `cuda_kernel_exponentiate(T* a, const T* d_max, size_t n)`, which computes `T add = (T)50 - *d_max` (float subtraction, as the host `50 - weights_max`). |
| AMOI:1882 (fine min) | as the coarse min. |
| AMOI:2422 (fine max per class) | Write to `d->max_f[k]`. A 1-thread kernel computes `wmax = max_k`, then applies `d->min_diff2 += (double)((XFLOAT)50 - wmax)` (host: float expression added to a double, AMOI:2445). `kernel_exponentiate` reads `wmax` from the device. **Order:** `kernel_exponentiate_weights_fine` (2406) must read `min_diff2` *before* the update, as it does now: same stream, enqueue order kept. |

`op.min_diff2` is needed on the host only for dLL (AMOI:3575) and for error messages. Fetch it in the end-of-particle batch (Q5-8a).

### Q5-5: One fused significance finalisation per pass, and drop the unused coarse ArgMax. Δ −8 syncs, −6 D2H, −2 H2D, −4 events. Numerics: bitwise. Effort: M

**Coarse pass (AMOI:2275-2338).** After the unchanged filter/sort/scan (2241, 2270-2271), enqueue on PT:
1. `k_thr<<<1,1>>>(cumsum, n, one_minus_af /*double, computed on the host as 1 - adaptive_fraction*/, &d->sum_w, &d->thr)`, with `d->sum_w = cumsum[n-1]; d->thr = (XFLOAT)__dmul_rn(one_minus_af, (double)cumsum[n-1]);`. This is identical to the host `(1 - adaptive_fraction) * op.sum_weight` (RFLOAT) converted to `T` at AHF:191.
2. `cudaMemsetAsync(&d->idx, 0, 8)` replaces the H2D at AHF:202-204. `cuda_kernel_find_threshold_idx_in_cumulative` (AHF:205) is changed to read `*d_thr` instead of a by-value threshold.
3. `k_final<<<1,1>>>(sorted, n, max_signif, &d->idx, &d->nsig, &d->sigw)` mirrors AMOI:2281-2309: `nsig = n - idx`; clamp to `maximum_significants` and recompute `idx`; `sigw = sorted[idx]`.
4. `arrayOverThreshold` (AHF:157-167): a variant reading `*d_sigw`.
5. **Skip** `getArgMaxOnDevice(unsorted_ipart)` (2312) when `adaptive_oversampling != 0`:
   - `op.max_index.coarseIdx` is only read by `coarseIndexToCoarseIndices` (2868, taken only when adaptive_oversampling == 0);
   - `op.max_weight` is reset at 1988 and overwritten at 2530.
6. One pinned D2H of `{sum_w, idx, nsig, sigw}` (24 B) plus the existing `Mcoarse_significant` D2H (2337), then the existing sync (2338).

The host error checks (`nsig == 0` → dumps, 2283-2300) run after that sync.

**Fine pass (2502-2530).** Same threshold and final kernels. The argmax goes to the device (`cub::DeviceReduce::ArgMax` into `&d->amax`). Then one D2H of `{sum_w, sigw, amax}` and the existing sync at 2481, which now covers 2504, 2523, 2524 and 2527. The `op.sum_weight == 0` check moves after the sync.

**Remaining.** The `filterOnDevice` count (row 31) stays: cub's RadixSort and Scan need a host-side `num_items`. Sorting the unfiltered array would change the scan's tile association, which is not bitwise.

### Q5-6: Remove dead and duplicate transfers. Δ −1 D2H, −11 H2D, −11 events; up to −1.2 MB H2D when N_fo is large. Numerics: bitwise. Effort: S–M

- **(a) Dead D2H.** Delete AMOI:3916 (`FinePassWeights.weights.cpToHost()`). The host copy is overwritten at 2475 before any host read.
- **(b) Index arrays (H19–H21).**
  - Add `AccPtr::cpToDevice(size_t n)` (copy the first `n` elements) and upload `newDataSize` elements instead of `D`. `setDataSize(newDataSize)` only happens at 1876, after the uploads at 1749-1751.
  - Better: give `IndexedDataArray` (AMO:296-422) one contiguous host+device allocation for `rot_id | rot_idx | trans_idx` with pitch `D`, and copy all three with a single `cudaMemcpy2DAsync(dst, D*8, src, D*8, W*8, 3, H2D, PT)`.
  - Bytes go from 24·D to 24·W (1.0 MB → 77 KB at N_fo=1160, W=3200), 3 copies → 1, and 2 allocations fewer.
  - Optional: `uint32_t` indices halve this again, but that needs kernel signature changes (AHFI:1813ff).
- **(c) Fine Fimg_/corr_img = coarse (H14, H15).**
  - Applies when `image_coarse_size[og] == image_current_size[og] && strict_highres_exp <= 0`. Then `exp_current_image_size` is identical at AMOI:1247-1248 and 1559, and `precalculateShiftedImagesCtfsAndInvSigma2s` does not touch `local_Fctf`/`local_Minvsigma2` (ml_optimiser.cpp:6842).
  - Hoist `Fimg_`, `corr_img` (AMOI:1178-1189) into a per-particle `ParticleDeviceCtx` passed to both diff2 functions. In the fine function skip 1561-1581, 1591, 1598, 1599.
  - Saves 12·S bytes. Log both sizes once per iteration to confirm the condition holds.
- **(d) `trans_xyz` cache (H6, H13, H28).**
  - Compute coarse (T_c) and fine (T_f) arrays once per `(iter, optics_group)` per thread into persistent device buffers, invalidated when `baseMLO->iter` or `sampling` changes.
  - Valid when `!is_tomo && !(do_helical_refine && !ignore_helical_symmetry)`; otherwise keep the current code.
  - The store array (3009-3011) is bitwise identical to the fine one (1550-1552).
- **(e) Priors (H22–H24).**
  - `pdf_orientation`/`_zeros` (1958-1978) and `pdf_offset`/`_zeros` (2095-2176) depend only on idir/ipsi/itrans, priors and `old_offset`, all unchanged between passes.
  - Compute them in the coarse pass and keep them in the `ParticleDeviceCtx`. The fine pass skips 1933-1983 and 2093-2178 (non-CC branch only).
- **(f) Store Euler matrices (H32).**
  - The store builds the same matrices as the fine pass (same `thisClassProjectionData`, MBL/MBR, `generateEulerMatrices(...,true,...)`; with `nr_images == 1`).
  - Keep `AllEulers` (1605-1610) in the context. In storeWS use `~eulers_fine[iclass]` (the device sub-pointers already set by `pack`, PTR:1586) and skip 3204-3238.

### Q5-7: Scatter `sorted_weights` on the device. Δ −1 D2H, −1 H2D (144·N_fo B), no host loop. Numerics: bitwise. Effort: S

Replace the host loop AMOI:3248-3253 and the H2D at 3258. Make `sorted_weights` device-only (`accAlloc`) and, per class, on PT:

```cpp
deviceInitValue<XFLOAT>(sorted_weights, std::numeric_limits<XFLOAT>::lowest());

__global__ void k_scatter(const XFLOAT* w, const size_t* rot_idx, const size_t* trans_idx,
                          size_t n, size_t tnum, XFLOAT* out) {
    size_t i = blockIdx.x * blockDim.x + threadIdx.x;
    if (i < n) out[rot_idx[i] * tnum + trans_idx[i]] = w[i];
}

k_scatter<<<(W_c + 255) / 256, 256, 0, PT>>>(~cw.weights, ~cw.rot_idx, ~cw.trans_idx,
                                             cw.weights.getSize(), translation_num,
                                             &(~sorted_weights)[classPos]);
```

where `cw = IndexedDataArray(FinePassWeights, FPCMasks[iclass])`.

- The (rot_idx, trans_idx) pairs are unique, so the scatter is race-free and bitwise.
- Then delete `PassWeights.weights.cpToHost()` (AMOI:2475). Nothing else reads the host weights: collect2jobs uses device data, 2833 reads `rot_id` and 2529 reads `ihidden_overs`, and both stay host-resident.
- The device `rot_idx`/`trans_idx` must contain all W entries. That holds today (full D upload) and after Q5-6b.

### Q5-8: Batch the remaining transfers; one end-of-particle sync. Δ −1 sync, −9 H2D, −1 D2H, −9 events. Numerics: bitwise. Effort: S

- **(a) End-of-particle batch.**
  - Allocate `p_weights` and `p_thr_wsum_prior_offsetxyz_class` (AMOI:2759-2763) as one `AccPtr` of 5·nBlk.
  - Move the host loop 2822-2855 (it only touches `thr_*` locals) after the `wdiff2s` sync at 3455, and delete 2820.
  - Enqueue `DevScalars.min_diff2` (Q5-4) in the same batch.
  - Result: 3 D2H copies, one sync.
- **(b) Coarse projector plan.** In `AccProjectorPlan::setup` (PP:131-147, 267-284), pack `iorientclasses`, `alphas`, `betas`, `gammas` into one `AccPtrBundle` (host+device) and do one `cpToDevice`. Also fix the oversize allocation at PP:131-133: `nr_dir*nr_psi*nr_oversampled_rot*9` elements for a per-orientation scalar array.
- **(c) Fine-pass bundle.** `jobOrigin`/`jobExtent` (1690-1691), `AllEulers` (1747) and the index block (Q5-6b) become one `AccPtrBundle` and one copy. The commented-out `bundleD2` (AMOI:1679-1680, 1746, 3909-3911) shows this was the intended design.
- **(d) Store bundle.** Pack `oo_otrans` into `bundleSWS` (2743-2744) and size `bundleSWS` to the packed size, not 2·N_fo·8.
- **(e) Coarse priors.** `pdfs` + `pdf_offset` + `pdf_offset_zeros` (1977, 2175-2176) go into one bundle.

### Q5-9: Per-thread persistent device workspace (no per-particle allocator calls or events). Δ −70 event create/record/destroy, −79 allocator lock round-trips per particle. Numerics: bitwise. Effort: M

**Workspace.** Add a `ParticleWorkspace` to `MlOptimiserCuda`:
- Once per iteration, take one slab per thread from `CudaCustomAllocator` (memory stays in the device pool), sized for the iteration's maxima (≈ 4–6 MB per thread at B=256, C=200, N_fo,max=1160).
- Bump-allocate sub-buffers per particle and reset at particle end.
- **Persistent:** `d_img`, `temp`, `d_Fimg`, `softMaskSum(_bg)`, `spectrumAndXi2`, `Mweight`, `allWeights`, `Fimg_`/`corr_img`, `trans_xyz`, the plan arrays, `pdf_*`, `filtered`/`sorted`/`cumsum` (coarse and fine), `FinePassWeights` ×5, `AllEulers`, job arrays, `bundleSWS`, `oo_otrans`, `p_*`, `Fimgs`, `ctfs`, `Minvsigma2s`, `wdiff2s`, `sorted_weights`, `DevScalars`.
- **One cub temp buffer:** query `temp_storage_bytes` for Sum/Min/Max/ArgMax/Select/RadixSort/InclusiveSum at `N = D_max` once and allocate the maximum.

**Why reuse is safe without events.** After Q5-2, all of a particle's device work is ordered on PT, or joined back to PT, before the particle ends. So the next particle's writes are stream-ordered after the previous particle's reads. Only the shared projector and backprojector volumes are touched by several threads, and they are unchanged.

**API.** `AccPtr::setDevicePtr()` already exists (PTR:1468), and `doFreeDevice` stays false, so no `freeDevice()` and no `markReadyEvent`.

**Caveat (measured).** A per-device event pool alone gave no measurable E-step gain (`relion-cuda-workflows` notes). The value here is removing the device-global lock (CA:490), the O(list) `_freeReadyAllocs` walk with `cudaEventQuery` on every `alloc()`, and all `cudaEventCreate` and context-lock traffic together. It matters most at `--j ≥ 4`, and with CachedAlloc=OFF (79 `cudaMalloc`/`cudaFree` per particle → 0).

### Q5-10: Device-resident image pipeline (no Fimg round trip; derive CTF products on the device). Δ −2 syncs, −2 D2H, −4 H2D (net), ≈ −0.8 MB/particle at C=200. Numerics: bitwise if implemented with explicit `_rn` intrinsics in the host's operation order, otherwise ≤1 float ulp (≈6e-8 rel). Effort: L

**Keep the images on the device.**
- In `normalizeAndTransformImage` (UI:438-484), keep `d_Fimg` (masked and unmasked) in the `ParticleDeviceCtx` and skip the D2H and conversion at UI:475-482.
- Host `op.Fimg`/`op.Fimg_nomask` are still needed only for helical, multibody, CC (`sqrtXi2`) and subtomo. Keep the current path behind `if (needHostFimg)`.

**Port the host-side image corrections.** Move `demodulatePhase`/`divideByMtf` (AMOI:539-540, 860-861) to an elementwise kernel. Cache the per-optics-group phase/MTF arrays (double) on the device once per iteration. When `obsModel` has no odd Zernike terms and no MTF, both are identity and can be skipped.

**Upload the CTF once.** Upload `op.local_Fctf[0]` once (double, 8·S; or compute it on the device, §2) plus the per-shell σ² and Mresol tables (once per iteration). Then derive on the device, replicating the host expressions bit for bit:

| array | host expression | device version |
|---|---|---|
| `Fimg_` (coarse/fine, AMOI:1252-1268) | `pc = (float)(1.0/scale)`, then `pc = (float)((double)pc / ctf)` if \|ctf\|>1e-8 and `refs_are_ctf_corrected`; `out = (float)((double)Fimg * (double)pc)` | `__ddiv_rn`, `__dmul_rn` |
| `corr_img` (AHFI:176-195) | `(float)Minv`, then `(float)((double)c * (ctf*ctf))`, then `c * (s*s)` in float | `__fmul_rn` for the float step |
| store `Fimgs` (3043-3049) | casts of the device images | casts |
| `ctfs` (3090-3091) | `(float)ctf * part_scale` | same |
| `Minvsigma2s` (3111-3113) | `(float)local_Minvsigma2` with the origin term from AMOI:2587 | same |

**Removed:** D1, D2 and H7, H8, H29, H30, H31. **Added:** 1 Fctf upload. Rows 7 and 13 (UI:476) disappear.

Compile these kernels without FMA contraction (`--fmad=false` for the file, or explicit intrinsics) to stay bitwise.

### Cumulative effect (K=1; bytes at C=180, N_fo≈30 as calibrated)

| after | syncs | H2D | D2H | events | allocator calls | H2D bytes | D2H bytes |
|---|---|---|---|---|---|---|---|
| baseline | 63 | 33 | 24 (all host-blocking) | 70 | 79 | 1.09 MB | 0.46 MB |
| Q5-1 | 38 | 33 | 24 | 70 | 79 | = | = |
| Q5-2 | 22 | 33 | 24 | 70 | 79 | = | = |
| Q5-3 | 22 explicit, 0 implicit | 33 | 24 (async) | 70 | 79 | = (no staging memcpy) | = |
| Q5-4 | 16 | 33 | 18 | 64 | 67 | = | = |
| Q5-5 | 8 | 31 | 12 | 60 | 61 | = | = |
| Q5-6 | 8 | 20 | 11 | 49 | 50 | 0.86 MB (−197 KB −idx) | 0.46 MB |
| Q5-7 | 8 | 19 | 10 | 49 | 50 | −144·N_fo | −4·W |
| Q5-8 | 7 | 10 | 9 | 40 | 41 | ≈0.85 MB | 0.46 MB |
| Q5-9 | 7 | 10 | 9 | **0** | **0** | = | = |
| Q5-10 | **5** | **6** | **7** | 0 | 0 | ≈0.43 MB (262 KB image + 131 KB Fctf) | ≈0.20 MB (wdiff2s) |

At N_fo = 1 160 the Q5-6b/Q5-7 savings add another ≈1.1 MB/particle H2D.

**The 5 remaining syncs:**
- filter count (CUB:324);
- coarse significance + `Mcoarse_significant` (AMOI:2338);
- power spectrum (AMOI:760);
- fine significance (AMOI:2481);
- end of particle (AMOI:3455).

**Optional extra savings (not in the top 10):**
- **Defer AMOI:760.** Pass `highres_Xi2` to the `add` (AMOI:1291) and diff2-fine kernels by device pointer, and move `power_img` to the end batch: −1 sync.
- **Reduce `wdiff2s` per shell on the device:** −12·S D2H. Not bitwise, because the host accumulates `exp_wsum_norm_correction` and the AA/XA sums as running sums over all `j` (AMOI:3472-3493). Expect ~1e-15 relative (double reassociation), within tolerance but not bitwise.
- **Double-buffered prefetch of the next particle's raw image (H1)** into pinned memory.
- **CUDA Graph** capture of the fixed GFTCTF kernel chain.

**Expected wall-time effect.** Not measured. In the local regime GPU kernels are busy only 26 % of the E-step wall (1.42 of 3.2 ms/particle at `--j 4`). Today each host thread blocks about 87 times per particle (63 syncs + 24 synchronous D2H). With roughly 5–20 µs of exposed latency per blocking point, Q5-1…Q5-5 plus Q5-3 should recover about 0.4–1.5 ms per particle per thread of host stall. The real gain must be measured with `RELION_STAGE_TIMERS=1` (wall vs CPU per stage) and nsys at `--j` 4, 8 and 12.

---

## 4. Per-particle allocations that can move to per-thread persistent buffers

### 4.1 Device memory

- **CachedAlloc=ON (default).** No `cudaMalloc`/`cudaFree` happens per particle.
  - cuFFT plans and `transformer1` buffers are persistent: `CudaFFT::setSize` returns early for an unchanged size (cuda_fft.h:143).
  - The projector and backprojector volumes are set up per iteration (cuda_ml_optimiser.cu:116-143).
  - But there are **79 `CudaCustomAllocator::alloc()` calls per particle**: the 70 event-freed buffers of §1.5 plus 9 immediately freed cub temps. Each one:
    - takes the device-global OMP lock (CA:490, 617);
    - runs `_freeReadyAllocs()`, which walks the whole list and calls `cudaEventQuery` on every pending free, restarting the walk after each free (CA:152-181);
    - on free, issues `cudaEventCreate` + `cudaEventRecord` (CA:101-102) and later `cudaEventDestroy` (CA:371).
- **CachedAlloc=OFF** (`-DCUDA_NO_CUSTOM_ALLOCATION`, CMakeLists.txt:280-283; `_setup` sets `cache=false` when totalSize==0, CA:443-449). The same 79 calls become real `cudaMalloc` (CA:585) and `cudaFree` (CA:420) per particle.

**Persistent sizing for Q5-9** (per thread, per iteration). Sub-buffers come from one slab:

| buffer(s) | size | at B=256, C=200 |
|---|---|---|
| `d_img`, `temp` | 4·B² each | 2×262 KB |
| `d_Fimg` (masked + unmasked) | 2×8·S | 323 KB |
| `Fimg_` + `corr_img` | 12·S | 242 KB |
| `Fimgs` + `ctfs` + `Minvsigma2s` | 24·S | 485 KB |
| `wdiff2s` | (2K+1)·4·S | 242 KB |
| `Mweight` + `allWeights` + coarse filtered/sorted/cumsum | 5·4·N_cw | 26 KB |
| `FinePassWeights` | (4 + 4·8)·D_max | 1.5 MB at N_fo,max=1160 |
| fine sorted/cumsum | 2·4·D_max | 334 KB |
| `sorted_weights` | 4·D_max | 167 KB |
| `AllEulers` | 36·N_fo,max | 42 KB |
| jobs | 16·D_max | 668 KB, or 16·W_max if trimmed |
| `bundleSWS` + `oo_otrans` + `p_*` | small | — |
| `pdf_*` (N_co), plan arrays (≈ 50·N_co) | small | — |
| `DevScalars` | small | — |
| cub temp | max over the 7 algorithms at N = D_max | — |
| **total** | | ≈ 4.5–6 MB per thread |

`D_max = nr_dir·nr_psi·8·T_f` is known at the start of the particle (or use the global upper bound `NrDirections·NrPsi·8·T_f` for the iteration).

**Noise-mask path only.** `RandomStates` is 2048 `curandState` ≈ 96 KB (UI:254-255), plus `NoiseSpectra` (UI:245-246) and `RandomImage` (AMOI:369), all allocated per particle.
- Hoist the allocations.
- Keep `cuda_kernel_initRND(seed)` per particle: the seed is `random_seed + part_id` (AMOI:373), which reproducibility requires.

### 4.2 Host memory (pageable `posix_memalign`/`new`, per particle per thread)

| site | size (C=200; N_fo=1160 where relevant) | fix |
|---|---|---|
| `AccDataTypes::Image(MultidimArray<T1> img, …)` **takes the image by value** (data_types.h:44), called at AMOI:361, 424, 425 | 3 deep copies of 8·B² = 3×512 KB | pass by `const MultidimArray<T1>&` |
| `d_img.allAlloc()` + `allInit(0)` (AMOI:427-428): host half used only for helical/tomo | 262 KB malloc + memset | `accAlloc()` / `accInit(0)` when `!is_helical_segment && !is_tomo` |
| `temp` (UI:383-384) | 262 KB | arena (Q5-3) |
| `d_Fimg` host (UI:464-465) ×2 | 2×162 KB | arena, or gone with Q5-10 |
| coarse plan host arrays (PP:131-147): `alphas`/`betas`/`gammas` sized **×9 too large**, then 5 `resizeHostCopy` reallocations (PP:267-284) | ≈ 25 KB + reallocs | size correctly; arena |
| coarse/fine `Fimg_`/`trans_xyz`/`corr_img` host (AMOI:1187-1189, 1487-1489) | 2×242 KB | arena; fine copy gone with Q5-6c |
| `FinePassWeights.host_alloc_all()` (AMO:368-380 via AMOI:3901) | 36·D = 1.5 MB | arena |
| `jobOrigin`/`jobExtent` host (AHFI:40-45), sized `orientation_num·translation_num` although only k ≤ W entries are used | 2×334 KB | arena, sized W |
| `AllEulers` + per-class `eulers` (AMOI:1610, 1709-1710) | 2×42 KB | arena |
| `bundleSWS` (AMOI:3939-3940) | 19 KB | packed size, arena |
| store `oo_otrans`, `p_*`, `trans_xyz`, `Fimgs`, `ctfs`, `Minvsigma2s`, `wdiff2s`, `sorted_weights`, `eulers` (AMOI:2646-3237) | ≈ 1.2 MB | arena |
| `MultidimArray` temporaries: `windowFourierTransform` copies at AMOI:1249-1250, 1560-1561, 3027-3029 (16·S each, doubles); `op.Fctf` (8·129·256 = 264 KB) | ≈ 1.3 MB | reuse per-thread scratch |
| `OptimisationParamters op` built at AMOI:3690 and **never used** (shadowed at 3730) | small | delete |

In total about 6–8 MB of malloc/free per particle per thread at these dimensions, on 4–16 threads. glibc's arena and mmap-threshold handling of these sizes adds page-fault and lock traffic. This host-side cost is separate from the CUDA API cost but has the same fix (Q5-3 arena plus persistent scratch).

---

## 5. Other findings (correctness and hygiene) noticed while reading

1. **Uninitialised read.** AMOI:1994 declares `XFLOAT my_significant_weight;`. The coarse non-CC branch never assigns it (2309 assigns a different local, `significant_weight`), yet AMOI:2540 stores it into `op.significant_weight`. This is harmless today, because 1995 resets the value at the start of the fine pass, but it is undefined behaviour. Initialise it, or assign `significant_weight` to it.
2. **Default-stream launches** that rely on `--default-stream per-thread`: `powerClass` (utilities.h:640) ignores its `stream` argument; also UI:262, 270, 279 and AHFI:2036, 2136; and the CC branch at AMOI:2042, 2045 (`cudaMemsetAsync`/`cudaMemcpyAsync` on stream 0). Built without that nvcc flag, each of these would hit the legacy stream and serialise the whole device.
3. **Helical + noise-mask path** (AMOI:593-596) reads `RandomImage`'s host copy after `cpToHost()` with no sync. It is correct only because the destination is pageable (Q5-3 risk).
4. **Index uploads at AMOI:1749-1751** copy the allocated size D rather than the used size W (§1.3). The `// FIXME this is not used` comment on `rot_id` is out of date: `rot_id` is used by `kernel_exponentiate_weights_fine` (AMOI:2415).
5. **AMOI:3260 comment** ("These syncs are necessary (for multiple ranks on the same GPU)") gives a wrong reason. Host syncs on per-process streams do not order work across processes.

---

## 6. How to verify each step (no change to the science)

1. **API counts with nsys.** Profile with `nsys profile -t cuda,nvtx,osrt` on the 1000-particle local-search fixture at `--j 4`.
   - Check `cudaStreamSynchronize`, `cudaMemcpyAsync` (split by kind) and `cudaEventCreate` per particle against the "after" column of the cumulative table.
   - The baseline must reproduce 63 / 59 / ≈70.
2. **Bitwise E-step check.** Run one iteration (`--continue` from the same `_optimiser.star`, `--iter` +1) for baseline and branch. Compare the per-particle E-step outputs in `_data.star`: `rlnAngleRot/Tilt/Psi`, `rlnOriginX/YAngst`, `rlnMaxValueProbDistribution`, `rlnNrOfSignificantSamples`, `rlnLogLikeliContribution`, `rlnNormCorrection`.
   - Q5-1…Q5-9 change no arithmetic, so poses, `NrOfSignificantSamples` and pmax should be bitwise equal.
   - `NormCorrection` and dLL depend on `wdiff2s`, which wavg accumulates on the GPU and may not be deterministic run to run. Accept them within the measured baseline-vs-baseline spread, which should be ≤1e-6 relative.
   - Maps (backprojection atomics) must be compared against the baseline noise floor, not bitwise.
3. **Q5-10.** Additionally dump `Fimg_`, `corr_img`, `ctfs`, `Minvsigma2s` for 100 particles from both paths (device copy vs host-built) and require `memcmp == 0`. Fall back to ≤1 ulp only if FMA contraction cannot be avoided.
4. **Timing.** Use `RELION_STAGE_TIMERS=1` (wall vs thread-CPU per stage, `src/acc/acc_stage_timer.h`), median of 3 runs after a warm-up, at `--j` 4, 8, 12 and 16. Report the E-step wall per particle and the GPU busy fraction (target: well above the current 26 %).
