# I17: Accelerated image construction without host array copies

Base: `opt/int2` at `ac37b9d83430d4f4ade8265adea1c06aa3f90c16`. Candidate: `wp/I17-image-ref` at `db4c1775446d1cf32900738ecfe0eeafce2b26c5`. The only production change is `src/acc/data_types.h:44`: accept the source array by `const&` and keep the same `x/y/z`, full `nzyxdim` and accelerator factory initialization. No source buffer alias or lifetime dependency is introduced; the constructor never stores the reference. The unrelated `setSize(MultidimArray)` overload remains untouched.

## Call-site audit

All three live constructor calls are in `getFourierTransformsAndCtfs` (`src/acc/acc_ml_optimiser_impl.h:364,427,428`): `RandomImage(img(), ptrFactory)`, `d_img(img.data, ptrFactory)`, and `d_rec_img(img.data, ptrFactory)`. Both spellings provide an lvalue to the same host array (`src/image.h:1130`). All three constructs sit in the per-image loop and are outside the mask/reconstruction branches that consume them. They formerly invoked the `MultidimArray` copy constructor, which delegates to copy assignment and copies the full payload. The template consumers elsewhere take already-constructed accelerated images; they do not call the changed overload. Helical re-upload's later `d_img.setHost(img())` is outside the constructor and is not changed.

## Focused RED/GREEN

`image_copy_test.cpp` invokes the actual header constructor twice (mutable and const RFLOAT lvalues, XFLOAT output) with the same populated rectangular stack. It checks the dimensions, full stack size, and absence of allocated or borrowed storage. A GNU ld `memcpy` wrapper counts only transfers whose source is that stack's buffer. RED: 2 calls, 37,536 bytes, exit 1. GREEN: 0 calls, 0 bytes, exit 0. This counts host copies in the constructor, not elapsed time or copies from other stages. Commands, from the testbed root:

```sh
bash runs/I17-image-ref/copy_test.sh "$PWD/src/wt/INT2" "$PWD/runs/I17-image-ref/test-red"
bash runs/I17-image-ref/copy_test.sh "$PWD/src/wt/I17-image-ref" "$PWD/runs/I17-image-ref/test-green"
```

## Native CUDA comparison

Host disassembly of `getFourierTransformsAndCtfs<MlOptimiserCuda>` in the actual timed binaries showed three calls to the by-value `Image` overload, each immediately preceded by a `MultidimArray` copy constructor, on baseline. Candidate kept all three image constructor calls, now passing the array by `const&`, and none of the three copy constructor calls. See `production-{baseline,candidate}-calls.log`. The compiler-generated flags and defines match after source/install path normalization (`build-flags.log`).

`build_and_validate.sh` builds native `sm_89` `refine` and `refine_mpi` under the shared build/benchmark lock in `builds/I17-image-ref`; reference binaries are read-only. The existing `builds/INT2-bench` native `relion_refine` is the baseline (same source base and precision; CUDA 13.2.86). Candidate uses the active CUDA toolkit path and omits CMake's download of model weights for unrelated tools. Benchmarking compiler flags are held fixed. `validate.sh` verifies both `relion_refine` binaries contain native `sm_89` cubins and logs their hashes. It runs the unmodified G3/L5 scripts (sub1000, --j 4, one rank, pad 1, zero mask, default kernel modes), one warmup and three interleaved repeats per binary and regime. Each GPU run takes `gpu_lock.sh` inside the shared build/benchmark lock. `summarize.py` compares command arguments except binary and output paths, applies the existing `fixtures/thresholds_pad1.json`, and writes full metrics to `summary.json` and pair JSONs. These one-iteration fixtures do not cover MPI runtime, alternate helical/noise masks, 3D input or full refinement.

## Measured results

One warmup per binary/regime (excluded); measured times below are rep1, rep2, rep3, in seconds.

| Fixture | Timer | Baseline samples | Candidate samples | Baseline median (IQR) | Candidate median (IQR) |
|---|---|---|---|---:|---:|
| G3 | expectation | 5.182, 5.222, 5.242 | 5.202, 5.181, 5.194 | 5.222 (0.0300) | 5.194 (0.0105) |
| G3 | maximization | 0.521, 0.520, 0.526 | 0.526, 0.521, 0.517 | 0.521 (0.0030) | 0.521 (0.0045) |
| G3 | wall | 8.457, 8.421, 8.498 | 8.478, 8.436, 8.442 | 8.457 (0.0385) | 8.442 (0.0210) |
| L5 | expectation | 1.291, 1.289, 1.294 | 1.258, 1.276, 1.281 | 1.291 (0.0025) | 1.276 (0.0115) |
| L5 | maximization | 0.576, 0.558, 0.567 | 0.573, 0.579, 0.568 | 0.567 (0.0090) | 0.573 (0.0055) |
| L5 | wall | 4.528, 4.564, 4.552 | 4.548, 4.534, 4.486 | 4.552 (0.0180) | 4.534 (0.0310) |

All six paired comparisons and twelve within-binary controls passed the existing pad-1 gate with 1,000 matched particles each. Poses, X/Y origins and significant counts were identical at serialized STAR precision. Whole STARs and maps were not byte-identical; the worst paired probability and likelihood deltas match the corresponding baseline-vs-baseline maxima.

| Fixture | Worst abs Δ Pmax | Worst abs Δ log likelihood | Min map FSC |
|---|---:|---:|---:|
| G3 | 0.000123 | 0.000488 | 0.999999993833 |
| L5 | 0.000612 | 0.100000 | 0.999999999304 |

Timed host 1-minute loads were 3.40–6.38; SM clock, temperature and power are logged per run. The small median differences and three repeats do not establish an end-to-end speedup. Native build retained existing CUB deprecation warnings.
