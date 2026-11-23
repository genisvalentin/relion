# T1: fixed-stage MPI profiling

`RELION_FIXED_STAGE_PROFILE=/absolute/output/prefix` enables rank-local trace
files `prefix.rank{0,1,2}.tsv`. Unset/empty means no clocks, recording or
output. The coordinator thread records `steady_clock` nanoseconds in memory and
flushes after the existing final MPI barrier. No MPI/CUDA work or synchronization
is added; device work durations are not CUDA kernel timings. The instrumentation
starts at the first iteration-entry barrier and ends after the last iteration's
tail, excluding initialization, iterate setup, wrap-up, and trace output.

## Reproduce the CUDA n3 benchmark

Build from this isolated worktree using the testbed build lock; use installed
CUDA and the same build mode as `INT2-bench` (`Benchmarking`, `CUDA_ARCH=89`,
`GUI=OFF`). Save configure/build output with the literal `BUILD_EXIT=0` marker
in `builds/T1-fixed-profile/build-native.log` and verify `cuobjdump --list-elf`
contains `sm_89`. From `/opt/relion-opt-tools/testbed`:

```sh
scripts=src/wt/T1-fixed-profile/tests
project=/workspace/projects/RELION-opt/benchmark-dataset/PrecalculatedResults
flock /tmp/relion-opt-build-or-bench.lock ./gpu_lock.sh \
  python3 "$scripts/run_fixed_stage_profile.py" "$PWD" "$project" \
  >runs/T1-fixed-profile/L3.log 2>&1
python3 "$scripts/report_fixed_stage_profile.py" \
  runs/T1-fixed-profile/L3/fixed runs/T1-fixed-profile/L3.log \
  >runs/T1-fixed-profile/stages.json
```

The runner inherits C1 arguments from the saved optimizer STAR, changes only
`--o`, uses `mpirun -n 3`, and isolates the MPS pipe. Refuse an existing
`runs/T1-fixed-profile/L3` directory (keep prior runs intact). The analyzer is
specific to the C1 CUDA n3 fixture: it checks exit and convergence, exact stage
sequences and nested counts by rank/iteration (including the final joined pass),
same hostname and Linux time namespace, and that all ranks entered each measured
world barrier before any rank exited. It fails closed on multi-host or on kernels
that don't expose `/proc/self/ns/time`. Clock metadata and barrier causality
are not a multi-host clock synchronization mechanism.

## Interpret the profile

* **`frontier_ns`: additive wall partition**, based on the latest stage end
  across ranks, minus the previous frontier. The first boundary uses the earliest
  initial entry. Each subsequent iteration starts from the previous iteration's
  last finish (avoids double-counting rank skew across the entry barrier). Stages
  on different ranks may overlap; this is a completion-boundary attribution,
  not an MPI critical dependency graph. Boundary advances at barriers generally
  exclude imbalance already charged to preceding work.
* **`nested_union_ns`: independent detail, not additive with the partition.**
  Union intervals for each child label across ranks before totaling iterations.
  E.g. two overlapping half-map FFTs count once, but this union is not the
  savings achievable by speeding up the FFT. `window_inverse_fft` directly wraps
  inverse FFT execution only; plan/alloc (`setReal`), windowing, normalization
  and gridding correction are outside it. For this fixture the direct
  (skip-gridding) path is selected; other modes are not validated.
* **`local_ns_by_rank`: diagnostic**. Never sum follower columns to get job wall
  time. Job header wait, payload receive (including buffer preparation), and
  result send are measured separately from `expectationSomeParticles`. These are
  coordinator wall spans and may overlap work on other ranks, not pure wire
  latency. `device_drain` also includes final synchronization, model retrieval
  and cleanup. `accuracy_compute` is the rank-1 estimate, not the whole protocol.
* `max_reconstruction_phase` includes setup/SSNR and final half-map file reads
  and writes. Its `backproject_reconstruct` child is the actual call; the final
  `unfiltered_map_write` is a separate child. Iteration output and temporary
  reconstruction-input writes are separate top-level stages. I/O intervals
  measure host calls, not storage durability. `post_max_processing` groups
  masking/resolution update and minor control/synchronization; this fixture has
  no optional unmasked reference write there. Some communication is inseparable
  from high-level stages (e.g. FSC/join and model/parameter exchange).
* Keep the existing Benchmarking timers; they aggregate `gettimeofday` elapsed
  durations and only follower 1 prints the iteration report. They cannot provide
  aligned interval accounting. The pre-existing C1 nsys CUDA activity does not
  substitute for the stage boundaries, and wall minus E-step is not FFT time.
