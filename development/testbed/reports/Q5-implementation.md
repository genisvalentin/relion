# Q5 implementation report — remove per-particle host↔GPU syncs/copies in the CUDA E-step

Branch `wp/Q5-syncs` (worktree `/opt/relion-opt-tools/testbed/src/wt/Q5`), base `opt/integration` @ `14b1c7e6`.
Build `/opt/relion-opt-tools/testbed/builds/Q5-bench` (Benchmarking, CUDA arch 89, CachedAlloc=ON, `--default-stream per-thread`).
Reference build `/opt/relion-opt-tools/testbed/builds/INT-bench` (same base, read-only).

## Final commit SHA

`aa1667db` — "Q5-6a: remove dead D2H of FinePassWeights.weights"

Commit series (each item separate, in order):

| SHA | item | summary |
|---|---|---|
| `e4fedc9f` | Q5-1 | remove 25 redundant same-stream `cudaStreamSynchronize` |
| `e10a2266` | Q5-2 | replace 8 cross-stream PT↔classStream sync pairs with event fork/join |
| `b57c4436` | Q5-4 | keep reduction scalars on device (no host D2H + sync) |
| `aa1667db` | Q5-6a | remove dead D2H of `FinePassWeights.weights` |

## What changed (file:line)

All line numbers are against the base tree (`opt/integration`).

### Q5-1 `e4fedc9f` — 25 same-stream syncs deleted
- `src/acc/utilities_impl.h` :390, 453, 455, 466, 473 — `temp.streamSync()`, `transformer1.reals/fouriers.streamSync()` in `TranslateAndNormCorrect`/`normalizeAndTransformImage`.
- `src/acc/acc_helper_functions_impl.h` :2253, 2260 — `windowFourierTransform2` init + D2D-copy syncs (restructured the `#ifdef` so HIP keeps its syncs).
- `src/acc/acc_ml_optimiser_impl.h` (AMOI) :649, 654, 676, 716, 758, 1440, 2187, 2214, 2335, 2375, 2749, 3156-3158, 3854 — soft-mask sums, cosineFilter, spectrumAndXi2, FinePassWeights/Mweight init, pdf_offset, sort pre-sync, arrayOverThreshold pre-sync, bundleSWS, idle store CS+PT pair.
- Hygiene: `src/acc/utilities.h` :640 `powerClass` now passes its `stream` argument to the kernel launch (was default stream 0).

### Q5-2 `e10a2266` — event fork/join (16 syncs removed)
- `src/acc/cuda/cuda_ml_optimiser.h` :84-85, 111-126, 132-137 — add `cudaEvent_t evFork; std::vector<cudaEvent_t> evJoin;` members, `forkToClassStreams()`/`joinFromClassStreams()` helpers, destructor destroys events.
- `src/acc/cuda/cuda_ml_optimiser.cu` :242-249 (`resetData`) — `cudaEventCreateWithFlags(..., cudaEventDisableTiming)` for `evFork` + `evJoin[nr_classes]`.
- `src/acc/acc_ml_optimiser_impl.h` — 4 fork sites (coarse diff2 :1305-1307, fine diff2 :1758-1760, fine convert :2363-2365, store wavg/BP :3266-3268) and 4 join sites (:1372-1374, :1847-1849, :2451-2453, :3450-3452) replaced with `forkToClassStreams`/`joinFromClassStreams`. HIP/SYCL branches untouched.

### Q5-4 `b57c4436` — reduction scalars stay on device (5 syncs removed)
- `src/acc/cuda/cuda_ml_optimiser.h` — new `struct DevScalars { XFLOAT mask_sum, mask_sum_bg, min_c, max_c; double min_diff2; }`; per-thread `DevScalars *devScalars` member, `cudaMalloc`'d in `resetData()`, freed in dtor.
- `src/acc/cuda/cuda_utils_cub.cuh` — new `sumToDevice`/`minToDevice`/`maxToDevice` writing to a caller device pointer with **event-deferred temp free** (`markReadyEvent` + `doFreeWhenReady`; the immediate `free()` was an async use-after-free that crashed, fixed during bring-up).
- `src/acc/utilities.h` — `AccUtilities::sumToDevice/minToDevice/maxToDevice` wrappers; `kernel_weights_exponent_coarse` takes `const double*`; new `kernel_exponentiate_ptr`.
- `src/acc/utilities_impl.h` :557-634 — `cosineFilter` takes `const XFLOAT* d_sum, d_sum_bg`; `kernel_exponentiate_weights_fine` takes `const double* min_diff2`.
- `src/acc/cuda/cuda_kernels/helper.cuh`/`.cu` — `cuda_kernel_cosineFilter` computes `bg = (XFLOAT)__ddiv_rn((double)sum_bg,(double)sum)` (matches host `(RFLOAT)a/(RFLOAT)b`); `cuda_kernel_weights_exponent_coarse` / `cuda_kernel_exponentiate_weights_fine` read `(T)(*min_diff2)`; new `cuda_kernel_exponentiate_ptr`, `cuda_kernel_set_min_diff2`, `cuda_kernel_update_min_diff2_byval`.
- `src/acc/acc_ml_optimiser_impl.h` :652-653 (soft-mask sums → `sumToDevice`), :1408 + :1882 (coarse/fine min → `minToDevice` + set_min_diff2), :2201 (coarse max → `maxToDevice` + `kernel_exponentiate_ptr`), :2423 (min_diff2 `+= 50 - weights_max` → device kernel after the join), :3455 (one `cudaMemcpy` fetch of `min_diff2` before the dLL computation). All CUDA-only paths are `#ifdef _CUDA_ENABLED`; non-CUDA backends keep the host path.
- **Fine max (row 47) deliberately left on the host** (`getMaxOnDevice` → `weights_max`): it feeds the class-stream `kernel_exponentiate` and the min_diff2 update, so a device version needs a cross-stream max reduction + fork; not done to keep the change low-risk. Net effect: 5 of the 6 planned reduction syncs removed.

### Q5-6a `aa1667db` — dead D2H
- `src/acc/acc_ml_optimiser_impl.h` :3916 — `FinePassWeights.weights.cpToHost()` after `getAllSquaredDifferencesFine` deleted (host copy is overwritten by the store-phase `PassWeights.weights.cpToHost()` before any read).

## Measured E-step timings (interleaved INT-bench vs Q5-bench, median of 3)

`expectation` seconds. INT = base build, Q5 = this branch. HOST_LOADAVG < 6 for all runs.

| regime | j8 INT | j8 Q5 | j8 Δ | j4 INT | j4 Q5 | j4 Δ |
|---|---|---|---|---|---|---|
| L5 (host-bound) | 2.404 (iqr 0.039) | 2.372 (iqr 0.043) | **+1.3%** | 2.959 (0.047) | 3.074 (0.133) | −3.7% |
| L4 (host-bound) | 1.453 (0.021) | 1.384 (0.049) | **+5.0%** | 1.640 (0.026) | 1.605 (0.079) | +2.2% |
| G3 (GPU-bound) | 7.908 (0.086) | 7.810 (0.105) | +1.3% | 7.797 (0.151) | 7.827 (0.031) | −0.4% |

G2 (j8, single-run sanity): INT 0.996 s → Q5 0.974 s.

Interpretation: small positive trend on the host-bound regimes (L4 +5.0% at j8 is the clearest); G3 does not regress. The L5 j4 −3.7% and G3 j4 −0.4% are within run-to-run noise (the shared host was busy with other agents compiling/profiling; IQRs above). These are API-overhead removals only — the large host-bound wins in the plan (Q5-3 pinned memory, Q5-9 persistent workspace) are **not** implemented, so only ~1-5% is expected.

## nsys per-particle counts (L5, 1000 particles, j8)

| metric | INT (baseline) | Q5 (after) | Δ |
|---|---|---|---|
| `cudaStreamSynchronize` | 63.0 | **17.0** | −46 |
| `cudaMemcpyAsync` | 61.0 | 55.0 | −6 |
| `cudaEventRecord` | 72.0 | 80.0 | +8 |
| `cudaEventCreate` | 0.11 | 0.13 | ~0 |
| H2D memcpy (kind 1) | 35.1 | 35.1 | 0 |
| D2H memcpy (kind 2) | 24.0 | 19.0 | −5 |

The −46 syncs matches the plan tally exactly: 25 (Q5-1) + 16 (Q5-2) + 5 (Q5-4; the 6th planned sync, fine max, was left on host). Kernel span ~2.2 s, GPU busy fraction ~55-58% both before and after (unchanged, as expected — no arithmetic/kernel changes). `+8` event records = 8 fork/join events from Q5-2 (the 5 reduction `markReadyEvent`s replace the 5 removed `val` AccPtr events, net 0).

## Correctness vs thresholds

`compare_runs.py` vs the fixed INT-bench base for each regime (all four, j8). Poses and `NrOfSignificantSamples` are bitwise-identical (0.000° geodesic, shift 0.000 Å); pmax/loglik deltas are within the baseline repeat noise floor.

| regime | ang max (°) | shift max (Å) | Δpmax max | Δloglik max | map max voxel rel diff | threshold (dpmax/dloglik/map_fsc_min) |
|---|---|---|---|---|---|---|
| G2 | 0.000 | 0.000 | — | 0.000115 | 3.67e-07 | 0.001 / 0.05 / 0.9999 ✓ |
| G3 | 0.000 | 0.000 | 0.000121 | 0.000466 | 2.06e-06 | ✓ |
| L4 | 0.000 | 0.000 | 0.000121 | 0.000976 | 2.46e-06 | ✓ |
| L5 | 0.000 | 0.000 | 0.000346 | 0.1 (floor) | 8.38e-06 | 0.001 / 0.15 / 0.9999 ✓ |

All regimes stay within `fixtures/thresholds_pad1.json` `exact_thresholds` (map FSC effectively 1.0, pmax ~1e-4, loglik ≤ noise floor).

## Not done (and why)

- **Q5-5 (fused significance finalisation)** — not implemented. Requires new kernels (threshold/final fusion, `cudaMemsetAsync` idx, device-pointer `arrayOverThreshold`, dropping the unused coarse ArgMax). Effort: M. Time-constrained; left for a follow-up.
- **Q5-6 b–f (index arrays, duplicate Fimg_/corr_img, trans_xyz cache, priors, Euler reuse)** — not implemented. Only the trivial (a) dead-D2H was done. These need `AccPtr::cpToDevice(n)`/bundle/hoisting work.
- **Q5-8 (batch remaining transfers / one end-of-particle sync)** — not implemented. The 17 remaining syncs are: filter count, coarse significance + `Mcoarse_significant`, power spectrum, fine significance, end-of-particle (wdiff2s), plus the two keep syncs at UI:476 (D1/D2 Fimg) and the CC-branch/helical/SYCL-only syncs that don't run in this regime.
- **Q5-3 (pinned host arena)** and **Q5-9 (persistent device workspace)** — not implemented. These are the large host-bound wins (24 implicit host-blocking D2H + 70 events/79 allocator locks). Q5-3 requires a `pinned_arena.h` + `AccPtr` threading plus a sync in the helical+noise-mask path (§5.3 of the inventory); Q5-9 requires a per-thread `ParticleWorkspace`.

## Issues encountered

1. **patch/write_file tools report spurious "Post-write verification failed"** but the writes actually persist — verified via `git diff`/`sed` each time.
2. **`read_file` returns empty for every file** in this environment — used `sed`/`grep`/`cat` instead.
3. **Q5-4 first build crashed** (illegal memory access): the cub `*ToDevice` wrappers freed the temp buffer immediately while the async reduction was still running → use-after-free. Fixed by switching to `markReadyEvent` + `doFreeWhenReady` (event-deferred free), matching the existing `sortOnDevice` pattern.
4. **Non-template `__global__` kernels in a header** caused multiple-definition link errors — moved the two 1-thread helper kernels' definitions from `helper.cuh` to `helper.cu` (declarations stay in the header).
