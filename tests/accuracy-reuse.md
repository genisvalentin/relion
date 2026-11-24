# T1 nominal projection reuse

`RELION_T1_ACCURACY_REUSE` defaults on within the qualified MPI accuracy-estimation rank (rank 1) path. Set `RELION_T1_ACCURACY_REUSE=0` to restore the original recomputation path. The single-process
optimiser, tomography, multi-image particles, non-2D data and non-3D references
continue to recompute. Each eligible particle/class/body lazily keeps a raw
nominal projection and, if needed, one CTF-weighted nominal projection. Neither
buffer survives the particle's work. `Projector::project` reads the input matrix
and projector data and writes only the provided projection; the Fourier shift
reads its input and writes a separate output (including the zero-shift copy).
The shifted projection uses the raw nominal grid **before** CTF multiplication.
The SNR and orientability histogram use the weighted grids when CTF is enabled.

## End-to-end

Build `refine_mpi` in a dedicated Benchmarking build (`CUDA_ARCH=89`,
`CMAKE_CUDA_COMPILER=/opt/cuda/current/bin/nvcc`,
`CUDAToolkit_ROOT=/opt/cuda/current`, `GUI=OFF`). Require a successful build
and `cuobjdump --list-elf` evidence of sm_89 cubins. Keep the executable pinned
by SHA-256. In the testbed hold `/tmp/relion-opt-build-or-bench.lock` for the
build and each timed job; nest `gpu_lock.sh` for GPU work.

Run `run_fixed_stage_profile.py` with `RELION_T1_ACCURACY_REUSE=0` and the default-on path
on that executable, each in a fresh `--output`. They read the exact flags from
the pinned C1 optimizer STAR, changing only the output prefix, and use a private
nonexistent MPS pipe with three ranks and four threads. Require `EXIT_CODE 0`
and the final class map, both final unfiltered half-maps and final data STAR.
Summarize `accuracy_compute` using `report_fixed_stage_profile.py`. Postprocess
both maps with testbed `tools/postproc.sh` (same mask and options), then use
`tools/fsc_metrics.py --gate CONTROL REUSE` to check both corrected masked FSC
crossings. One A/B pair is a qualification and timing screen, not a repeatable
end-to-end speed estimate.
