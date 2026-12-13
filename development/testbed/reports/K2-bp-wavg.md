# K2 — CUDA back-projection (`backproject3D`) and weighted average (`wavg`) kernels

**Branch / commit:** `wp/K2-bp-wavg` @ `d21609cc` (on `opt/integration` 14b1c7e6), worktree `src/wt/K2`
**Build:** `builds/K2-bench` (Benchmarking, CUDA_ARCH=89, CachedAlloc=ON). An incremental `make` confirms it is up to date with `d21609cc`.
**Baseline:** `builds/INT-bench` (same code base, `opt/integration`).
**A/B in the same binary:** `RELION_BP_IMPL=orig` / `RELION_WAVG_IMPL=orig` select the original kernels (`0` also works). If either variable is set, the choice is printed once to stderr. With neither set, the new tiled kernels run (the default).

## Diagnosis
nsys grid sizes from the INT-bench runs:

| regime | grid (blocks) per BP/wavg launch, median [min–max] | block size |
|---|---|---|
| L5 | 8 [8–40] | BP 128, wavg 256 |
| L4 | 8 [8–32] | BP 128, wavg 256 |
| G3 | 16 [8–48] | BP 128, wavg 256 |

Both original kernels launch **one block per fine orientation**, and that one block loops over every image pixel. A particle has only 8–48 fine orientations, so each launch runs 8–48 blocks on a 24-SM GPU. Most SMs sit idle, and the resident ones are latency bound. The original kernels also:
- loop over all `translation_num` weights for every pixel, although only a few pass `significant_weight`;
- run the full translation/sincos loop for orientations that have no significant sample at all;
- (BP only) test the `max_r` sphere only after the translation loop.

Atomic throughput was not the limit.

## Change (commit d21609cc)
Files: `src/acc/cuda/cuda_kernels/BP.cuh`, `src/acc/cuda/cuda_kernels/wavg.cuh`, `src/acc/utilities.h` (wavg launch), `src/acc/acc_helper_functions_impl.h` (BP launch), and the new `src/acc/acc_kernel_impl_select.h` (env switch and limits).

- New `cuda_kernel_backproject3D_tiled<CTF_PREMULTIPLIED,128>` covers the REF3D, non-SGD path. New `cuda_kernel_wavg_tiled<REFCTF,REF3D,128>` covers 2D data with a 3D or 2D reference.
- Both use grid = (ceil(pixels/128), orientation_num) with one thread per pixel.
- **Translation compaction:** at block start, warp 0 uses a ballot to compact the orientation's significant translations into shared memory, as (w/weight_norm, tx, ty). The order stays ascending in itrans, so each per-(orientation, pixel) sum uses the same expressions in the same order as the original.
- Blocks whose orientation has no significant translation exit immediately. The original only added exact zeros for these.
- BP rejects pixels outside the `max_r` sphere before the translation loop. The test does not depend on the weights, so this does not change results.
- The scatter is the same: 24 trilinear float atomics (BP) and 3 per-pixel atomics (wavg). Results differ from the original only in the order of the global atomic additions.
- **Fallback to the original kernels** happens for:
  - DATA3D (subtomo) data;
  - SGD/grad paths;
  - 2D backprojection;
  - more than 65535 orientations (gridDim.y limit) or more than 4000 translations (shared-memory limit).
- HIP, SYCL and CPU paths are untouched.

## Kernel time (nsys, `-t cuda`, j8, 1000 particles, one profiled run per configuration)
µs per particle is the summed kernel time divided by 1000 launches. `k2orig` is the same K2 binary with `RELION_BP_IMPL=orig RELION_WAVG_IMPL=orig`.

| regime | kernel | INT-bench | K2 orig (env) | K2 tiled | speedup vs INT |
|---|---|---|---|---|---|
| L5 | backproject3D | 658.6 | 666.5 | 29.1 | 22.6× |
| L5 | wavg | 338.1 | 343.2 | 7.7 | 43.9× |
| L4 | backproject3D | 324.9 | 328.6 | 17.3 | 18.8× |
| L4 | wavg | 161.5 | 168.1 | 5.4 | 29.9× |
| G3 | backproject3D | 247.7 | 250.6 | 19.6 | 12.6× |
| G3 | wavg | 138.4 | 138.6 | 8.6 | 16.1× |

- Median per-launch times (L5): BP 618→26.6 µs, wavg 303→6.2 µs.
- The tiled launches use 856 blocks at L5, 400 at L4 and 384 at G3 (medians).
- Combined BP+wavg GPU time per particle: L5 0.997→0.037 ms; L4 0.486→0.023 ms; G3 0.386→0.028 ms.
- GPU busy fraction (union of kernel intervals over the kernel span) fell from 54% to 44% at L5 and from 44% to 41% at L4. The E-step is now even more host-bound.
- Load average at profiling time was 15.8 for the int_L5 profile (my build was running) and 7.5 for int_L4. Use those profiles for kernel times and grid shapes only, not for E-step timing.

## E-step timing (interleaved INT / K2 / K2-orig, `NTHREADS=8`, `gpu_lock.sh`, all runs HOST_LOADAVG < 6)
Each round runs INT, K2 and K2-orig back to back. There were two campaigns: `runs/K2/timing1` (L5, L4 and G3, 5 rounds) and `runs/K2/timing2` (L5 and L4, 5 rounds). E is the `expectation` timer in seconds.

| regime | n | INT median (IQR) | K2 tiled median (IQR) | K2 orig-env median (IQR) | K2 vs INT |
|---|---|---|---|---|---|
| L5 | 10 | 2.503 (0.074) | **2.157** (0.063) | 2.428 (0.076) | **−13.8 %** |
| L4 | 10 | 1.474 (0.082) | **1.334** (0.084) | 1.515 (0.109) | **−9.5 %** |
| G3 | 5 | 7.972 (0.275) | 8.007 (0.235) | 7.920 (0.061) | +0.4 % (no measurable change) |

- L5: all 10 K2 runs are faster than all 10 INT runs. L4: the distributions barely touch (INT minimum 1.427 s against a K2 maximum of 1.439 s); 9 of 10 K2 runs are below the INT minimum.
- G3 is dominated by `diff2_coarse` (about 0.86 ms/particle at L5 too). Its BP+wavg saving of about 0.36 ms of GPU time per particle stays inside the run-to-run noise.
- M-step medians are unchanged: L5 0.589 vs 0.575 s; L4 0.544 vs 0.556 s.
- Stage timers (`RELION_STAGE_TIMERS=1`, L5, one run each) show `storeWeightedSums` summed over threads dropping from 2.42 to 1.23 s (wall) and from 2.23 to 1.11 s (CPU). The CPU time falls because threads spent it spinning in stream syncs while waiting on the long kernels. The remaining ~1.2 ms per particle is host work, for example `precalculateShiftedImagesCtfsAndInvSigma2s`, which is redone at store time. `getFourierTransformsAndCtfs`, at about 7 ms per particle summed, is the largest stage.

## Correctness (exact thresholds, `fixtures/thresholds_pad1.json`)
Metrics come from `tools/compare_runs.py` on `run_it001_data.star` and `run_it001_class001.mrc`, using rep-1 outputs from `runs/K2/timing1`. The gate is `runs/K2/check.py`. It also checks the max relative difference of `rlnSigma2Noise` in `run_it001_model.star`, which is the output of wavg; this check is informational.

| regime | pair | ang p95 / frac>1° / shift max | dpmax absmax | dloglik absmax | map FSC min | sigma2 rel | gate |
|---|---|---|---|---|---|---|---|
| L5 | INT vs K2 | 0 / 0 / 0 | 2.72e-4 | 0.1 | 0.9999999993 | 5.0e-7 | PASS |
| L5 | INT vs INT (floor) | 0 / 0 / 0 | 6.10e-4 | 0.1 | 0.9999999993 | 3.0e-7 | PASS |
| L4 | INT vs K2 | 0 / 0 / 0 | 1.67e-4 | 9.8e-4 | 0.9999999984 | 4.6e-7 | PASS |
| L4 | INT vs INT (floor) | 0 / 0 / 0 | 2.15e-4 | 9.8e-4 | 0.9999999983 | 4.6e-7 | PASS |
| G3 | INT vs K2 | 0 / 0 / 0 | 1.21e-4 | 4.4e-4 | 0.9999999939 | 4.1e-7 | PASS |
| G3 | INT vs INT (floor) | 0 / 0 / 0 | 1.23e-4 | 4.7e-4 | 0.9999999938 | 4.1e-7 | PASS |

- Thresholds: dpmax ≤ 1e-3; dloglik ≤ 0.15 (L5) or 0.05 (L4/G3); FSC ≥ 0.9999. K2-vs-INT differences are at the baseline-vs-baseline noise floor.
- INT vs K2-orig and K2 vs K2 pairs also pass for all three regimes.
- In the nsys runs, the L5 map max abs voxel difference between K2 and INT is 3.7e-7.
- **2D classification spot check**, to cover the `wavg_tiled<REF3D=false>` path: `--K 5 --iter 1 --psi_step 12`, run with K2 tiled and twice with `RELION_WAVG_IMPL=orig` (`runs/K2/c2d`). In both comparisons the class-image correlation is 1.0000000000, class assignments and psi agree on 1000/1000 particles, and the sigma2 relative difference is ≤ 4.9e-7.
  - tiled vs orig: max abs pixel diff 5.4e-6, dpmax 6e-5.
  - orig vs orig: max abs pixel diff 2.5e-6, dpmax 4e-5.

## Commands
```
# build
cd builds/K2-bench && PATH=/opt/cuda/current/bin:$PATH cmake ../../src/wt/K2 -DCMAKE_BUILD_TYPE=Benchmarking -DCUDA=ON -DCUDA_ARCH=89 -DCachedAlloc=ON -DGUI=OFF -DFORCE_OWN_FFTW=OFF -DCMAKE_CUDA_COMPILER=/usr/local/cuda-13.2/bin/nvcc -DCMAKE_INSTALL_PREFIX=/opt/relion-opt-tools/testbed/install/K2-bench && nice -n 10 make -j8 refine refine_mpi
# nsys kernel profiles: runs/K2/prof_int.sh <build> <tag> <regime>  (summaries: runs/K2/shapes.py, tools/nsys_summary.py)
runs/K2/prof_int.sh K2-bench k2v1 L5
RELION_BP_IMPL=orig RELION_WAVG_IMPL=orig runs/K2/prof_int.sh K2-bench k2orig L5
# interleaved timing (INT / K2 / K2 orig-env), results.txt = regime cfg rep loadavg E M wall rc
TAG=timing1 REPS=5 runs/K2/timing.sh ; TAG=timing2 REPS=5 REGIMES="L5 L4" runs/K2/timing.sh
python3 runs/K2/summ.py runs/K2/timing_all.txt
# correctness
python3 tools/compare_runs.py A/run_it001_data.star B/run_it001_data.star --sym C1 --mapA A/run_it001_class001.mrc --mapB B/run_it001_class001.mrc --json out.json
python3 runs/K2/check.py out.json L5 A B
```

## Deviations and limitations
- The baseline is INT-bench measured at j8 in this session. The `timing` medians in `thresholds_pad1.json` are from opt/base at j4 and are not directly comparable.
- Kernel times come from one nsys run per configuration. Per-launch kernel times are stable: medians with the INT build and K2 orig-env agree within 1–3 %.
- ncu is not permitted, so no counter-based analysis (achieved occupancy, L2 atomic throughput) was done.
- At L5 the tiled BP issues about 24 atomics per in-sphere (orientation, pixel), and its remaining 29 µs per particle is probably atomic and launch-wave bound. Further BP/wavg work (warp-level voxel pre-reduction, sharing translation phases across orientations, fusing wavg+BP) could save at most ~0.04 ms per particle of GPU time, below E-step noise, so it was not pursued.
- Not tested: DATA3D (subtomo), SGD/grad, and multi-body. Those paths still use the original kernels.
- Block sizes were not swept; 128 was used for both kernels.
- The next E-step gains are host-side, outside this work package: `getFourierTransformsAndCtfs`, and `precalculateShiftedImagesCtfsAndInvSigma2s` in `storeWeightedSums`.
