# K1b — projection-library cache for the global (exhaustive) coarse diff2

Branch `wp/K1b-projlib` (worktree `src/wt/K1b`, based on `opt/int2` ac37b9d8). Commit `a2873e4d`.
Build `builds/K1b-bench` (Benchmarking, CUDA 13.2, sm_89). Reference: `builds/INT2-bench` (opt/int2 = K1 tiled kernel, no library).

## Idea
In global (exhaustive) coarse searches every particle of a class evaluates the SAME coarse orientation
set within an iteration (same HEALPix grid + same per-iteration random perturbation, `sampling.random_perturbation`
is a per-iteration scalar). The raw projected reference `ref[o,p]=(re,im)` (before the per-particle
`sqrt(corr/2)` scaling) is therefore identical for all particles and can be projected ONCE per class and
iteration and reused. The existing register-tiled v3 kernel (`diff2_coarse_v3_kernel`) is extended to read
`ref[o,p]` from a global-memory library (o-major) instead of doing the texture interpolation.

## How to use
* `RELION_D2C_PROJLIB=0|1|2` — 0 = off (K1 tiled kernel, original behaviour), 1 = FP32 library (exact), 2 = FP16 library.
* Falls back fp32 -> fp16 -> off automatically based on `cudaMemGetInfo` (keeps 200 MB headroom), so the
  MPS-shared 8 GB GPU never OOMs.
* Enabled only for exhaustive searches: `orientational_prior_mode == NOPRIOR` && no skip-align / skip-rotate /
  tilt-only / helical / tomo && single body. Local searches (L4/L5, `PRIOR_ROTTILT_PSI`) keep the original kernel.
* The cache lives in `MlDeviceBundle` (one entry per class), which RELION recreates every iteration, so the
  library is invalidated correctly on every new iteration / new reference / new coarse size / perturbation.
  Build-once is thread-safe across the OpenMP particle threads (per-class mutex + CUDA event; consumers wait
  on the event). Key = (O, P, img geometry, model texture handle).

## Correctness
FP32 library is bit-identical to the K1 tiled kernel (same `project3D_bf` arithmetic, same fp-scaling, same
summation order) and passes the exact thresholds (`fixtures/thresholds_pad1.json`, vs `runs/baseline-noise-pad1`):
| regime | ang p95 / frac>1deg | shift max | dpmax | dloglik max | map FSC min | verdict |
|---|---|---|---|---|---|---|
| G3 | 0 / 0 | 0 | 1.21e-4 | 4.72e-4 | 1.0000 | PASS |
| G2 | 0 / 0 | 0 | 3.2e-5  | 7.6e-5 | 1.0000 | PASS |
| L4 | 0 / 0 | 0 | 1.18e-4 | 9.77e-4 | 1.0000 | PASS |
| L5 | 0 / 0 | 0 | 4.08e-4 | 0.100 (thr 0.15) | 1.0000 | PASS |

FP16 (honest, approximate) G3 vs baseline: ang median 0, p95 0, **max 179.9 deg (1/1000 particles flips)**,
frac>1deg 0.001; dpmax 1.21e-4, dloglik 4.87e-4, map max voxel rel diff 0.7%; Ratio NrOfSignificantSamples
mean 0.9995 (coarse significant set shrinks by ~0.05%).

D2C_CHECK diff2 deviation vs the original kernel (sub200 G3, all values; RELION_D2C_CHECK=1):
| mode | max_abs | max_rel | mean_abs | max_abs(d2-min, sig) |
|---|---|---|---|---|
| fp32 | 1.71e-3 | 8.9e-7 | 1.9e-4 | 1.34e-3 |
| fp16 | 3.64e-2 | 2.2e-5 | 4.3e-3 | 1.99e-2 |

(fp32 matches the K1 kernel's own summation-order deviation exactly — the library is bit-equivalent.)

## Timing (sub1000, j8, --pad 1, interleaved, >=3 reps, medians; load < 6)
### Kernel time (sub200, nsys, ms/particle)
| | projlib=0 (projection) | projlib=1 fp32 | projlib=2 fp16 |
|---|---|---|---|
| G3 diff2_coarse_v3_kernel | 3.401 | 2.999 (1.13x) | 2.703 (1.26x) |

### E-step (expectation timer, s)
| regime | INT2-bench | K1b p0 | K1b fp32 | K1b fp16 | speedup (INT2 -> fp16) |
|---|---|---|---|---|---|
| G3 | 5.032 | 5.005 | 4.609 (1.09x) | 4.251 (1.18x) | 1.18x |
| G2 | 0.831 | 0.830 | 0.811 (1.02x) | — | ~1.0x (host-bound) |
| L4 | — | — | (disabled) | — | — |
| L5 | 1.19 (task) | — | (disabled) | — | — |

G3 is the only regime where the coarse pass is projection-bound; there the library removes the texture
interpolation (18.8 Gproj/s -> direct DRAM read) and the kernel drops from 3.40 ms to 3.00 ms (fp32, DRAM-bound
~183 GB/s) / 2.70 ms (fp16, now bound by the FMA + shared-memory pipeline). G2 (O=4608) is host-bound so the
kernel gain is invisible; L4/L5 are local searches where the library is correctly disabled.

## Full benchmark (L3, RELION_D2C_PROJLIB=1, 5 ranks MPS)
wall 136.9 s (reference 137.0 s), exit 0, final_res 3.747 A. Projlib activates in the global iterations
(O~9168, P=1860, 130 MB fp32/class, free ~3.0 GB) but **gives no wall-clock gain**: the L3 global phase is
healpix order 2 (host-bound, like G2), not order 3. Acceptance metrics all pass:
| metric | this run | baseline (accept) | verdict |
|---|---|---|---|
| masked FSC 0.143 | 3.0185 A | 3.009 (+-0.02) | PASS |
| masked FSC 0.5 | 3.4860 A | 3.495 (+-0.02) | PASS |
| meanFSC[60:120] | 0.50037 | >= 0.4923 | PASS |

## Conclusion
The projection library is a correct, switchable speedup for the heaviest (order-3+) global coarse search:
1.13x kernel / 1.09x E-step exact in FP32, 1.26x kernel / 1.18x E-step in FP16 (with 1/1000 angular flips).
It does not move the L3 auto-refine benchmark because that benchmark's global phase stays at healpix order 2
(host-bound). The kernel is now at its FMA/shared-memory floor; further G3 gains would need to cut the FMA/shared
work (e.g. expanded-form diff2 with the |ref|^2 precomputed in the library, or half2 shared-memory tiles), not
the projection.

## Commands
```
# build
cd builds/K1b-bench && nice -n 10 make -j8 refine refine_mpi
# correctness / timing (interleaved)
RELION_D2C_PROJLIB=1 RELION_BIN=$PWD/builds/K1b-bench/bin OUTDIR=... NTHREADS=8 ./gpu_lock.sh bash fixtures/regimes/G3.sh
python3 tools/compare_runs.py runs/baseline-noise-pad1/G3/rep1/run_it001_data.star <new>/run_it001_data.star --sym C1 --mapA ... --mapB ... --json out.json
# kernel times
nsys profile -t cuda -o X ... ; nsys export --type sqlite X.nsys-rep ; python3 tools/nsys_summary.py X.sqlite
# full benchmark
tools/mps.sh start && export CUDA_MPS_PIPE_DIRECTORY=/tmp/mps && NRANKS=5 NTHREADS=4 \
  EXTRA_FLAGS='--maximum_angular_sampling 0.5 --auto_resol_angles --maxsig 100' RELION_D2C_PROJLIB=1 \
  RELION_BIN=$PWD/builds/K1b-bench/bin OUTDIR=$PWD/runs/K1b/L3 ./gpu_lock.sh bash fixtures/L3.sh; tools/mps.sh stop
python3 tools/l3_summary.py runs/K1b/L3.log runs/K1b/L3 ; tools/postproc.sh runs/K1b/L3 ; python3 tools/fsc_metrics.py runs/K1b/L3
```
