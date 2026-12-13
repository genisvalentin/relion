# K1 — faster coarse-pass diff2 kernel (`cuda_kernel_diff2_coarse`) on RTX 2000 Ada (sm_89)

Branch `wp/K1-diff2coarse` (worktree `src/wt/K1`, based on `opt/integration` 14b1c7e6).
Commits: `3a497ab6` (WIP: tiled kernel + env switches), `1b74b07d` (v3 kernel, float2 model texture, rounding fix; **final**).
Build: `builds/K1-bench` (Benchmarking, CUDA 13.2, sm_89, CachedAlloc=ON). Reference: `builds/INT-bench`.

## How to use
* New kernel is **on by default** (`RELION_D2C_IMPL=1`). `RELION_D2C_IMPL=0` gives the original kernel in the same binary
  (and skips building the extra float2 texture). `RELION_D2C_IMPL=2` = expanded-square formulation (slower, see below).
* Applies to 3D reference + 2D data, non-CC (`--firstiter_cc` / `do_always_cc` and 2D/3D-data paths keep the original code).
* Debug/tuning knobs: `RELION_D2C_CHECK=1` (also runs the original kernel on a copy and prints diff2 deviation stats at exit;
  slow), `RELION_D2C_CFG=<n>` (tile configuration), `RELION_D2C_KSPLIT=<n>`, `RELION_D2C_TEX2=0` (disable float2 texture),
  `RELION_D2C_VERBOSE=1` (prints O/T/P and projector sizes), `RELION_D2C_DBG` (tuning only: runs a partial kernel on a scratch buffer
  and then the original kernel).

## What was found
Measured problem sizes (RELION_D2C_VERBOSE): the task's assumptions (9216 orientations, 37/9 translations) do not hold here.

| regime | O per particle | T | P (coarse pixels) | model (texture) |
|---|---|---|---|---|
| G3 | 36864 (768 dirs x 48 psi) | 21 | 1860 | 39x77x77 |
| G2 | 4608 | 21 | 480 | 25x49x49 |
| L5 | e.g. 44, 48 (mean 46) | 21 | 13612 | 83x165x165 |
| L4 | e.g. 52, 56 (mean 53) | 21 | 6384 | 57x113x113 |

* **G3 is projection (texture) bound, not FMA bound.** With the first tiled kernel, skipping the FMA loop left 5.2 ms of 6 ms
  (projection only), skipping the projection left 2.1 ms (RELION_D2C_DBG runs, sub200, nsys). The original kernel is in the same
  regime. sincosf (idea 1) and thread mapping (idea 2) alone therefore gave ~nothing on G3 (v1: 5.8-6.1 ms vs 5.3-6.0 ms).
* **Local searches (L4/L5) waste the original kernel**: it handles `orientation_num % 128` orientations with a
  1-orientation-per-block kernel; with ~50 orientations per particle *all* of them go through that path (40 regs, 128 threads,
  each block recomputes sincosf for every pixel/translation).
* Projection micro-benchmark (`l1bench/k1_proj.cu`, G3 geometry, random volume, 68.6 M projections): 2 float textures
  16-24 Gproj/s, **one float2 texture 23-31 Gproj/s** (1.3-1.4x); larger blocks over fewer orientations (better texture-cache
  locality: 48 consecutive orientations = all psi of one direction share one central slice) help; branch-free Hermitian
  handling (2 instead of 4 predicated TEX) gave no measurable gain on its own. float2 linear filtering was checked to be
  **bitwise identical** to two float fetches (0 mismatches out of 68.6 M and 745 M samples).

## Final kernel (v3, `src/acc/cuda/cuda_kernels/diff2_coarse_tiled.cuh`)
* `prep_kernel`: per particle-image and class, the T translated images, pre-scaled by s_p = sqrt(corr_p/2), are written once to a
  scratch buffer (accurate sincosf, same arithmetic as `translatePixel`) together with a pixel-coordinate table; scratch allocated
  per class through the caching allocator in `getAllSquaredDifferencesCoarse`.
* Main kernel: block = 48 orientations x 21 translations, 384 threads = 8 pixel groups x 48 threads; each thread a 3 x 7
  register tile (o x t), so every projected value is reused 7x and every image value 3x from registers. Inner loop is the direct
  form `(s*ref - s*img_t)^2` = 2 FSUB + 2 FFMA per (o,t,p). Translations beyond 21 are tiled over gridDim.z,
  orientations tail is handled with bounds checks (one launch), pixels are additionally split over gridDim.y (atomicAdd), so
  50-orientation local searches still fill the GPU.
* Software pipelining: each thread owns one fixed orientation (rotation coefficients in registers) and issues its texture fetches
  for super-chunk n+1 before the FMA loop of super-chunk n; double-buffered shared memory, one barrier per super-chunk;
  group partial sums are reduced in shared memory.
* Projection uses a float2 (re,im) copy of the model (`AccProjector::mdlCplx`, built in `initMdl` when RELION_D2C_IMPL != 0;
  costs 8 bytes x model voxels extra GPU memory per projector) -> 1 texture fetch per projection.
* Projection coordinates use explicit `__fmaf_rn/__fmul_rn` in the order of the original kernel's SASS. Without this the compiler
  contracted differently in v3, which (because r2 is truncated to int and texture weights are quantised) changed a few diff2
  values by up to 0.34 (max rel 9e-4) in G2; with the explicit order deviations are at FP-reordering level (table below).

Configurations tried (sub200 G3, nsys, ms/particle of the coarse kernel; original 5.2-6.0 on the same subset, it drifts with GPU
temperature): v1 tiled 64x40/128 thr 6.95; 128x21/96 thr 5.8-6.2; 48x21/448 thr with in-block pixel groups 4.87, +float2
texture 4.39; pipelined (dynamic mapping) 4.11; **v3 3.50**; expanded form (IMPL=2) with v3 4.64 (more registers/shared memory,
lower occupancy; the FMA saving does not pay because projection dominates).

## Results (sub1000, j8, --pad 1)
### Kernel time (nsys, coarse diff2 kernels incl. prep kernel, ms per particle; one profiled run each)
| regime | INT-bench | K1 IMPL=0 (orig) | **K1 IMPL=1** | K1 IMPL=2 | speedup (INT -> IMPL=1) |
|---|---|---|---|---|---|
| G3 | 5.850 | 5.992 | **3.645** (prep 0.012) | 4.585 | 1.60x |
| L5 | 0.884 | 0.870 | **0.099** (prep 0.031) | 0.125 | 8.9x |
| G2 | 0.186 | 0.183 | **0.131** (prep 0.008) | 0.185 | 1.42x |
| L4 | 0.442 | 0.460 | **0.068** (prep 0.019) | 0.083 | 6.5x |

Share of all GPU kernel time: G3 86% -> 84%; L5 42% -> 7%; G2 30% -> 25%; L4 39% -> 9%.

Achieved FP32 rate, counting 6 flop per (orientation, translation, pixel) (2 sub + 2 FMA, direct form) for both kernels, vs
measured peak 6.93 TFLOP/s (projections not counted):

| regime | (o,t,p) per particle | INT-bench | K1 IMPL=1 |
|---|---|---|---|
| G3 | 1.44e9 | 1.48 TFLOP/s (21%) | 2.37 TFLOP/s (34%) |
| G2 | 4.64e7 | 1.50 (22%) | 2.13 (31%) |
| L5 | 1.33e7 | 0.09 (1.3%) | 0.80 (12%) |
| L4 | 7.05e6 | 0.10 (1.4%) | 0.62 (9%) |

G3 projection rate in the final kernel: 68.6 M projections / 3.645 ms = 18.8 Gproj/s (micro-benchmark projection-only ceiling with
float2 texture ~31 Gproj/s), so G3 remains bound by texture projection + its overlap with the FMA work.

### E-step (expectation timer, s), interleaved INT / K1 IMPL=1 / K1 IMPL=0, 3 repeats after a warm-up; median [min-max]
| regime | INT-bench | K1 IMPL=1 | K1 IMPL=0 | speedup (INT -> IMPL=1) |
|---|---|---|---|---|
| G3 | 7.889 [7.817-7.964] | **5.176** [5.138-5.294] | 7.953 [7.890-7.955] | 1.52x |
| L5 | 2.399 [2.398-2.406] | **2.106** [2.096-2.177] | 2.385 [2.357-2.429] | 1.14x |
| G2 | 0.988 [0.955-0.996] | **0.964** [0.945-0.975] | 0.965 [0.960-0.971] | 1.02x (within noise) |
| L4 | 1.417 [1.414-1.477] | **1.298** [1.274-1.352] | 1.437 [1.420-1.445] | 1.09x |

HOST_LOADAVG during timed runs: 2.2-4.5 (all < 6). IMPL=0 in the K1 binary matches INT-bench (the extra float2 texture is not
built then). G2 is host-bound (kernel gain 0.055 ms/particle is invisible in the E-step); L4/L5 E-step gains are smaller than the
kernel gains because the coarse kernel was only ~40% of GPU time there and the E-step is partly host-bound.

### Correctness
compare_runs vs INT-bench rep1 (`runs/K1/final/cmp_*.json`), exact thresholds from `fixtures/thresholds_pad1.json`:

| regime | run | ang p95 | frac>1deg | shift max (A) | |dpmax| max | |dloglik| max | map FSC min | verdict |
|---|---|---|---|---|---|---|---|---|
| G3 | K1 IMPL=1 | 0 | 0 | 0 | 1.21e-4 | 4.87e-4 | 1.0000000 | PASS |
| G3 | INT rep2 (noise) | 0 | 0 | 0 | 1.25e-4 | 2.44e-4 | 1.0000000 | PASS |
| L5 | K1 IMPL=1 | 0 | 0 | 0 | 2.44e-4 | 0.100 | 1.0000000 | PASS |
| L5 | INT rep2 (noise) | 0 | 0 | 0 | 4.03e-4 | 0.100 | 1.0000000 | PASS |
| G2 | K1 IMPL=1 | 0 | 0 | 0 | 3.1e-5 | 9.9e-5 | 1.0000000 | PASS |
| G2 | INT rep2 (noise) | 0 | 0 | 0 | 3.8e-5 | 7.4e-5 | 1.0000000 | PASS |
| L4 | K1 IMPL=1 | 0 | 0 | 0 | 2.15e-4 | 9.77e-4 | 1.0000000 | PASS |
| L4 | INT rep2 (noise) | 0 | 0 | 0 | 1.22e-4 | 9.76e-4 | 1.0000000 | PASS |

(K1 IMPL=0 also passes everywhere. IMPL=2, from the nsys runs: G3 dpmax 1.2e-4 / dloglik 4.7e-4, L5 6.1e-4 / 0.100,
G2 3.2e-5 / 6.7e-5, L4 1.4e-4 / 9.8e-4, FSC min >= 0.99999998: also within exact thresholds.)

Captured-value check (RELION_D2C_CHECK=1: original kernel and new kernel on identical inputs, all 1000 particles, all diff2 values):

| regime | IMPL | values | max abs | max rel | mean abs | max |d(diff2-min)| for diff2-min<30 |
|---|---|---|---|---|---|---|
| G3 | 1 | 7.7e8 | 1.7e-3 | 9.3e-7 | 1.9e-4 | 1.1e-3 |
| G3 | 2 | 7.7e8 | 1.5e-3 | 8.7e-7 | 1.9e-4 | 9.8e-4 |
| L5 | 1 | 9.7e5 | 1.5e-2 | 1.3e-6 | 2.4e-3 | 1.6e-2 |
| L5 | 2 | 9.7e5 | 2.1e-2 | 2.1e-6 | 3.5e-3 | 1.5e-2 |
| L4 | 1 | 1.1e6 | 5.9e-3 | 1.0e-6 | 8.2e-4 | 5.4e-3 |
| G2 | 1 | 9.7e7 | 3.7e-4 | 5.8e-7 | 3.3e-5 | 3.1e-4 |

(diff2 magnitudes up to 2427 (G3) / 12259 (L5); max rel ~1e-6 = float summation-order level. The expanded form shows no
cancellation problem at these sizes because diff2 is dominated by the |img|^2 term.) The original-vs-original deviation was not
measured separately with this tool.

## Commands
```
# build
cd builds/K1-bench && nice -n 10 make -j6 refine refine_mpi
# final measurement script (nsys per regime + interleaved timing):  runs/K1/final_runs.sh  -> runs/K1/final_runs.log, runs/K1/final/
# kernel summary from nsys sqlite:  python3 runs/K1/d2c_nsys.py X.sqlite 1000
# tuning sweeps (sub200, nsys):  runs/K1/sweep.sh <R> K1 IMPL:CFG:DBG:KSPLIT ...; runs/K1/sumsweep.sh '<glob>'
# captured-value check:  RELION_D2C_CHECK=1 runs/K1/run1.sh K1 G3 chk_G3   (stats line D2C_CHECK in the log)
# projection micro-benchmark: l1bench/k1_proj.cu (nvcc -O3 -arch=sm_89)
python3 tools/compare_runs.py <INT>/run_it001_data.star <K1>/run_it001_data.star --sym C1 --mapA ... --mapB ... --json out.json
```

## Caveats / next steps
* Kernel times are from one nsys run per configuration (nsys itself adds overhead to E-step, not to kernel durations).
* Extra GPU memory: one float2 copy of each 3D projector model (8 B/voxel; e.g. ~68 MB for a 129x257x257 model). Not tested
  with `--pad 2` full-size models on the 8 GB GPU, and not tested with multiple classes (K>1) or helical/tomo data (code paths:
  scratch per class slice; per-class prep on the class stream).
* The configuration was tuned for T=21 on this GPU (T<=9 uses a 48x9 tile, untested on real data here). Other tile configs
  (v1 kernel, RELION_D2C_CFG 0-23) remain selectable.
* Remaining headroom on G3 is in the projection: using the float2 texture also in the fine-pass / backprojection-side kernels
  and decoupling projection from the FMA loop further (e.g. warp specialisation) would be the next steps. The prep kernel for
  L5 (0.031 ms/particle, 13612 px x 21 translations with sincosf) is now 30% of the L5 coarse time and could be parallelised
  over translations.
* Expanded formulation (IMPL=2) is slower than the direct form here and is not recommended.
