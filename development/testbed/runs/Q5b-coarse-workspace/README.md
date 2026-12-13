# Q5b / Q5-9: CUDA worker-local tiled coarse diff2 scratch

- Base `ac37b9d83430d4f4ade8265adea1c06aa3f90c16`; source `wp/Q5b-coarse-workspace` commit `32ed43c2306754eb9df8f931b33774e10d4a349f`. Worktree `src/wt/Q5b-coarse-workspace`.
- Enable with `RELION_Q5_COARSE_WORKSPACE=1`; unset/other values preserve the per-particle allocation. Applies only to tiled CUDA FP32 coarse non-CC, 2D data/3D reference dispatch. No kernel arithmetic, pinned host memory, CUB, A2 or other Q5b work changed.
- `builds/Q5b-coarse-workspace/bin/relion_refine`: SHA-256 `395dd340e979a6e342aa8bb5aeca97380551ecfefa63bd0e4123fcb822a9a1cc`; CUDA 13.2, native `sm_89` confirmed by `cuobjdump` (`native-arch.log`). `relion_refine_mpi` also built, not run.

## Lifetime and ordering

`MlOptimiserCuda` exists once per logical expectation worker per iteration in both non-MPI and MPI paths. Each worker binds its device and dispatches the same `accDoExpectationOneParticle`. `getAllSquaredDifferencesCoarse` takes one device slab and hands class-relative slices to `runDiff2KernelCoarse`. The existing PT→class fork precedes class consumers, and class→PT join follows every image before the next fork or downstream work, including multiple images/bodies, changing active class offsets/stride and debug/check dispatch. The existing downstream host waits (including weighted-sums collection at `acc_ml_optimiser_impl.h:2864`) drain the coarse consumers before a logical worker can be scheduled on a different host thread in the next OpenMP region. The host-serial angular-accuracy gate (`RELION_ACC_SERIAL`) does not change the CUDA fork/join path. Check and tuning-debug keep their existing temporary buffers, same-stream launches, and synchronization; none retains a scratch pointer after the join.

A worker retains at most **4 MiB**, lazy-allocated outside the shared allocator from CUDA device headroom; reserve scales with the worker count. Slices pad the class stride to `alignof(float2)`, not the kernel layout. Equal/smaller requests take no new allocation, event, or synchronization. Growth synchronizes the already joined PT stream, then frees the old slab before allocating the larger one. Over-cap requests use the original transient path without discarding a smaller retained slab; CUDA OOM disables further reuse for that worker and also falls back. At teardown only owners of a slab synchronize their class streams and free on the owning device before class stream destruction, then restore the caller's device. The original multi-class transient layout is unchanged (including its odd-stride alignment limitation); the retained path pads its stride. No multi-class refinement, multi-GPU device switch, MPI runtime, or forced CUDA OOM was exercised. Fixed-shape single-class benchmark runs do not exercise growth; the focused test does.

## Verification

- TDD: the first GPU test ran with an explicit baseline-no-retention adapter and failed at `initial.ptr` (`tdd-red.log`); no implementation was present. The provisional 2 MiB cap then failed a test against the **real** CUDA implementation for the observed L5 geometry (`tdd-cap-red.log`). Final production-linked CUDA CTest: 2/2 passed (`tdd-green-final.log`); explicit unset opt-out also passed. Real CUDA stress used two nonblocking streams with 128 rounds of interleaved fork/join, remapped slices, varying odd strides, isolated owners, growth to the cap, over-cap rejection, and destruction with pending class work. Compute Sanitizer reported 0 errors (`memcheck-final.log`). Legacy CTF test passed (1/1) with the test-only Catch2 dynamic-`SIGSTKSZ` workaround from A1 (`legacy-ctf.log`).
- Untimed Nsight SQLite: `L5`, `T=21`, `P=13,612`, `1` class, aligned scratch **2,395,832 B**. Replaying the live reuse assertion on the previous integration binary failed as expected (`trace-baseline-red-replay.log`). Same-binary gate off/on each ran exactly 1,000 tiled prep kernels across four workers. On: four scratch-sized allocations on the four launch threads and four matching frees, versus zero such raw allocations off. Total event records decreased from **81,014 to 80,014** (one per particle); existing PT sync count stayed at 17,000, with four class-stream teardown syncs added. This counts records, not event creation: the base already pools deferred-free events. See `trace-summary.json` and `trace/{initial-base,off,on}/cuda.{nsys-rep,sqlite}`.
- Same-binary G3/L5, pad 1, sub1000, one rank, `--j 4`, one warmup and three interleaved repeats per mode under `gpu_lock.sh`. Command lines were identical except output path. All six paired comparisons and all 12 within-mode comparisons passed `fixtures/thresholds_pad1.json` with 1,000 matched particles each. Angles, X/Y origins and significant counts matched bitwise at serialized STAR precision in every pair. Whole STARs and maps were not byte-identical. Norm correction max absolute difference 1e-6 in both modes' comparisons; dLL max relative difference 2.18e-8 (G3) and 9.43e-7 (L5). Raw metrics, including row differences, are in `summary.json` and `{G3,L5}/comparisons/`.
- Same-flag L5 controls passed with the host-serial angular-accuracy gate requested, legacy coarse override (`RELION_D2C_IMPL=0`), expanded coarse/check (`RELION_D2C_IMPL=2 RELION_D2C_CHECK=1`), and tuning-debug recursion (`RELION_D2C_DBG=1`). Expanded-check ran 1,000 comparisons in both modes. `controls.log` and `L5/{serial,legacy,expanded_check,tuning_debug}/` contain results.

| Fixture | Pairing | Worst abs Δ Pmax | Worst abs Δ dLL | Min map FSC |
|---|---|---:|---:|---:|
| G3 | off/on | 0.000122 | 0.000487 | 0.999999993786 |
| G3 | off/off | 0.000122 | 0.000488 | 0.999999993845 |
| L5 | off/on | 0.000451 | 0.100000 | 0.999999999230 |
| L5 | off/off | 0.000612 | 0.100000 | 0.999999999265 |

Expectation median (IQR) seconds off → on: G3 **5.222 (0.0190) → 5.190 (0.0095)**, −0.6%; L5 **1.327 (0.0255) → 1.294 (0.0265)**, −2.5%. Median wall G3 8.432 → 8.401 s; L5 4.505 → 4.559 s. These small samples do not establish an end-to-end speedup. Timed host 1-minute loads 1.45–2.20, with per-run load and GPU clock/temp/power retained. Existing CUB deprecation warnings remain; no production build flags were changed relative to A1's recipe.

## Reproduce from `/opt/relion-opt-tools/testbed`

```bash
T=$PWD
S=$T/src/wt/Q5b-coarse-workspace
B=$T/builds/Q5b-coarse-workspace
R=$T/runs/Q5b-coarse-workspace
cmake -S "$S" -B "$B" -DCMAKE_BUILD_TYPE=Benchmarking -DCUDA=ON \
  -DCUDA_ARCH=89 -DCMAKE_CUDA_COMPILER=/opt/cuda/current/bin/nvcc \
  -DCUDAToolkit_ROOT=/opt/cuda/current -DGUI=OFF -DCachedAlloc=ON \
  -DBUILD_TESTS=ON -DFETCH_WEIGHTS=OFF \
  -DRELION_NVCC_FLAGS_BENCHMARKING='--default-stream per-thread -Xcompiler -fopenmp  -DTIMING -DCUDA_BENCHMARK'
cmake --build "$B" --parallel 8 --target coarse_diff2_workspace_test refine > "$R/build.log" 2>&1 && \
  printf 'BUILD_EXIT=0\n' >> "$R/build.log"
"$T/gpu_lock.sh" ctest --test-dir "$B" --output-on-failure
"$T/gpu_lock.sh" env RELION_Q5_COARSE_WORKSPACE=1 /opt/cuda/current/bin/compute-sanitizer \
  --tool memcheck --error-exitcode 1 "$B/bin/coarse_diff2_workspace_test"
bash "$R/validate.sh"
bash "$R/validate.sh" controls
OPENBLAS_NUM_THREADS=1 OMP_NUM_THREADS=1 python3 "$R/summarize.py"  # needs NumPy
# For new traces choose a fresh output label or move the existing trace dirs aside.
bash "$R/trace.sh" Q5b-coarse-workspace off 0
bash "$R/trace.sh" Q5b-coarse-workspace on 1
python3 "$R/trace_summary.py"
```
