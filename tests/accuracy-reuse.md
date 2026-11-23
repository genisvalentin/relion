# T1 nominal projection reuse

`RELION_T1_ACCURACY_REUSE=1` opts in on the MPI accuracy-estimation rank (rank 1).
Unset or any other value uses the original recomputation path. The single-process
optimiser, tomography, multi-image particles, non-2D data and non-3D references
continue to recompute. Each eligible particle/class/body lazily keeps a raw
nominal projection and, if needed, one CTF-weighted nominal projection. Neither
buffer survives the particle's work. `Projector::project` reads the input matrix
and projector data and writes only the provided projection; the Fourier shift
reads its input and writes a separate output (including the zero-shift copy).
The shifted projection uses the raw nominal grid **before** CTF multiplication.
The SNR and orientability histogram use the weighted grids when CTF is enabled.

## Same-input check

`RELION_T1_ACCURACY_VERIFY=1` is for validation only. Rank 1 runs the estimator
both ways against the same metadata, projectors and noise model before anything
is broadcast. It runs the selected variant last. The diagnostic compares byte
fingerprints in particle order: per-probe raw and scored F1/F2, probe mode and
error steps, ordered SNR and threshold decision, final per-particle errors and
histograms, normalized per-class/body histograms and errors, and final global
estimates. It also counts probes and actual nominal projection calls. Do not
enable this extra work for timing.

Use `run_fixed_stage_profile.py --variant audit-no-ctf` and `--variant audit-ctf`
with the candidate `--build` and fresh, distinct `--output` directories. These
use one iteration of 3D classification on beta-gal `sub200.star` to exercise
angle and shift probes before reference updates, independently with and
without `--ctf`. Run `check_accuracy_reuse.py NO_CTF_LOG CTF_LOG` to require
both successful jobs, actual crossings, and one nominal projection per
particle instead of one per probe.

## End-to-end

Build `refine_mpi` in a dedicated Benchmarking build (`CUDA_ARCH=89`,
`CMAKE_CUDA_COMPILER=/opt/cuda/current/bin/nvcc`,
`CUDAToolkit_ROOT=/opt/cuda/current`, `GUI=OFF`). Require a successful build
and `cuobjdump --list-elf` evidence of sm_89 cubins. Keep the executable pinned
by SHA-256. In the testbed hold `/tmp/relion-opt-build-or-bench.lock` for the
build and each timed job; nest `gpu_lock.sh` for GPU work.

Run `run_fixed_stage_profile.py` with `--variant control` and `--variant reuse`
on that executable, each in a fresh `--output`. They read the exact flags from
the pinned C1 optimizer STAR, changing only the output prefix, and use a private
nonexistent MPS pipe with three ranks and four threads. Require `EXIT_CODE 0`
and the final class map, both final unfiltered half-maps and final data STAR.
Summarize `accuracy_compute` using `report_fixed_stage_profile.py`. Postprocess
both maps with testbed `tools/postproc.sh` (same mask and options), then use
`tools/fsc_metrics.py --gate CONTROL REUSE` to check both corrected masked FSC
crossings. One A/B pair is a qualification and timing screen, not a repeatable
end-to-end speed estimate.
