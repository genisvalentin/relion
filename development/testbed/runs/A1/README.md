# A1 CUDA FP32 coarse diff2 tracer

Source `wp/A1-fp32` at `89060e49`, based on `ac37b9d8`. Enable with `RELION_A1_FP32=1`. The tracer only replaces default K1 direct-mode scoring for supported CUDA FP32 coarse non-CC 2D-data/3D-ref inputs. It stages raw Fourier pixels and separate reference-norm, image-norm and cross coefficients without CTF/scale division; the legacy `abs(CTF) > 1e-8` branch and both score offsets (`Bt[t]` and `highres_Xi2 / 2`) are retained. GPU computations are FP32; host coefficient construction uses source precision at the cutoff. Fine, CC and ineligible modes use legacy dispatch. No scientific flags or box sizes changed.

## Reproduce

From `/opt/relion-opt-tools/testbed`:

```bash
set -o pipefail
T=$PWD
S=$T/src/wt/A1-fp32
B=$T/builds/A1-fp32
R=$T/runs/A1
cmake -S "$S" -B "$B" -DCMAKE_BUILD_TYPE=Benchmarking -DCUDA=ON \
  -DCUDA_ARCH=89 -DCMAKE_CUDA_COMPILER=/opt/cuda/current/bin/nvcc \
  -DCUDAToolkit_ROOT=/opt/cuda/current -DGUI=OFF -DCachedAlloc=ON \
  -DBUILD_TESTS=ON -DFETCH_WEIGHTS=OFF \
  -DRELION_NVCC_FLAGS_BENCHMARKING='--default-stream per-thread -Xcompiler -fopenmp  -DTIMING -DCUDA_BENCHMARK'
cmake --build "$B" --parallel 8 --target refine diff2_coarse_a1_test 2>&1 | tee "$R/build.log"
ctest --test-dir "$B" --output-on-failure
python3 -m pip install --target "$R/pydeps" numpy  # existing tools/compare_runs.py only
bash "$R/validate.sh"                            # gpu_lock.sh for every invocation
PYTHONPATH="$R/pydeps" python3 "$R/summarize.py"    # checks thresholds_pad1.json
bash "$R/run_controls.sh"                        # legacy CTF test and expanded-mode guard
```

`validate.sh` checks for the refine target success marker in `build.log`. Native sm_89 cubin and the A1 preparation specialization were verified with `cuobjdump`. The production-linked coefficient test failed before implementation (`tdd-red.log`) and then passed (`ctest`). The unmodified Catch2 suite target failed to compile with this glibc's dynamic `SIGSTKSZ`; `run_controls.sh` built and ran the same test with Catch2's `CATCH_CONFIG_NO_POSIX_SIGNALS` for the test executable only. No production build flag was changed for this workaround.

## Results

- Live same-input check on `sub200`: `RELION_A1_CHECK=16` compares to the actual K1 direct path with identical textures, Euler arrays, translations and score seed. G3: 12,386,304 scores, max abs 0.00134277, max relative 7.51144e-7; L5: 15,792 scores, max abs 0.0126953, max relative 1.24277e-6. No nonfinite scores. Near-minimum relative-to-min max abs: 0.000732422 (G3), 0.00488281 (L5). This is live diagnostic coverage, not offline replay; `wp/L1-capture` was not used or changed.
- L2 `sub1000`, `--pad 1`, `--j 4`, G3/L5, off vs on in the same binary, one warmup and three interleaved repeats per variant. All six matched 1000 particles and passed `thresholds_pad1.json`. Angles, shifts and significant-sample counts agreed. Worst max absolute Pmax/log-likelihood deltas: G3 0.000121/0.000487; L5 0.000416/0.1. Worst min map FSC: G3 0.99999999385; L5 0.99999999939.
- Median expectation seconds (IQR), K1 direct → A1: G3 5.192 (0.029) → 6.069 (0.070), +16.9%; L5 1.283 (0.049) → 1.355 (0.0155), +5.6%. No speedup. Median wall seconds: 8.389 → 9.315 (G3); 4.582 → 4.640 (L5). GPU clocks, temperatures, power and host load retained per run. No kernel-time or L3 claim.
- Explicit K1 expanded (`RELION_D2C_IMPL=2`) stayed selected with A1 requested: no A1 diagnostic, 200 matched L5 particles, zero pose/shift differences, FSC above the pad-1 gate.

Raw artifacts: `configure.log`, `build*.log`, `tdd-*.log`, `validate.log`, `metrics.log`, `summary.json`, `controls.log`, `G3/`, `L5/`.
