# Q2 CUDA diff2 loop bounds

- Source: `wp/Q2-diff2-ceil` at `5bbf5c86`, based on `opt/int2` `ac37b9d8`. Only production file changed: `src/acc/cuda/cuda_kernels/diff2.cuh`; standalone arithmetic regression: `tests/cuda_diff2_pass_count.cu`.
- Keep `ceilfracf` in `cuda_device_utils.cuh` and its non-diff2 uses unchanged; notably soft-mask code uses the old count in block-to-pixel mapping. No K1, wavg, helper, HIP, or CPU code changed.

## Loop audit

- Legacy coarse Euler prefetch directly bounds lane-strided loads by the number of Euler elements. The new coarse pixel loop visits only subtiles with `init_pixel < image_size`. At each full block boundary it still populates valid image/correlation slots; the subtile projection guard and accumulation break still protect all tail reads, so no stale slots are consumed. Removed iterations never added a term. The two existing per-tile barriers stay on all active subtiles, and no shared data is read after the loop. Unsigned offsets accommodate the final increment and lane offsets at signed `INT_MAX` (all CUDA blocks ≤1024 lanes).
- Fine and CC use quotient plus nonzero remainder, rather than adding a stride and rounding a size. The pass count is uniform, guards still cover tail lanes, and the reduction trees and arithmetic order are unchanged. Non-CC fine needs a uniform barrier on the zero-pass path to separate initialization from reduction; both CC kernels already synchronize initialization. CC fine's pixel index is unsigned to match its size; instantiated block widths are powers of two and the final padded lane index fits in 32 bits even at `UINT_MAX`.
- A zero-size CC image retains the original zero-normalization behavior; Q2 does not introduce a new result for undefined zero-energy correlation.

## Build and checks

Built `builds/Q2-diff2-ceil/bin/relion_refine` with CUDA 13.2.86 `/opt/cuda/current/bin/nvcc`, `CUDAToolkit_ROOT=/opt/cuda/current`, `CUDA_ARCH=89`, `Benchmarking`, and matching generated CUDA flags vs `INT2-bench` (only source/install paths and compiler pathname differ, with both compiler paths resolving to the same toolkit). `build.log` ends `BUILD_EXIT=0`; `q2-cubins.txt` and `int2-cubins.txt` each list six native `sm_89` images; `binary-sha256.txt` pins the binaries.

`pass_count_red.log` calls the old device helper on the same cases and fails 9/16; `pass_count_green.log` runs the new production helper and passes 16/16, covering zero, one, tails, exact multiples and `INT_MAX`/`UINT_MAX`. Native CPU extraction of the unchanged legacy arithmetic also produces the expected RED (`pass_count_native_red.log`).

## Reproduction artifacts

From `/opt/relion-opt-tools/testbed`: `bash runs/Q2-diff2-ceil/replay.sh` and `bash runs/Q2-diff2-ceil/bench.sh` create fresh subdirectories and refuse to overwrite prior outputs; use fresh copies of this artifact directory for reruns. Both obtain the shared build/bench lock before invoking `gpu_lock.sh`. `replay.sh` reads the existing G3/L5 captures without modifying them; `exact_diff2.cu` invokes the actual old/new kernel templates with identical synthetic texture inputs at P=0, 512, 513 and 544 (CC excludes zero). `bench.sh` uses existing pad-1, K=1, sub1000 regime flags with `--j 4`, interleaves binaries after warm-ups, and uses the separate runtime shim only for untimed launch/argument capture. `score.py` verifies parity against the pad-1 gates and aggregates run timings and launch counts.
