# Q5 CUDA 2D Fourier readback pilot

`RELION_Q5_FOURIER_READBACK=pageable` retains one aligned pageable host buffer;
`=pinned` uses `cudaMallocHost`. Unset, `transient`, and unrecognized values
retain the original transient pageable allocation. The retained slot belongs to
one invocation of `MlOptimiserCuda::doThreadExpectationSomeParticles`, after
worker device selection, and grows only on demand. Its hard limit is 2 MiB;
`RELION_Q5_FOURIER_READBACK_CAP_BYTES` may lower it (zero disables reuse).
Unsupported geometry, over-cap requests, and recoverable allocation failures
use the original host allocation before enqueue. None of the retained buffers
are attached to `AccPtr`. All modes use the same device allocation, source,
byte count, stream, wait and conversion. No H2D or other backend is opted in.

Release builds check D2H enqueue and stream completion status. An uncertain
transfer poisons the slot for that worker, which attempts to drain its stream
on unwind and deliberately leaves the allocation alone if completion still
cannot be verified. This is a fatal worker error, not a transfer retry or
fallback. `RELION_Q5_FOURIER_READBACK_VERIFY=1` is untimed: on each admitted
production call it copies the same device result into a fresh transient pageable
buffer and compares every byte before conversion. It labels the production
site and records admitted vs. fallback paths.

## Testbed workflow

From the Q5 worktree, after I42 releases the machine:

```sh
tests/q5_fourier_readback.sh host
tests/q5_fourier_readback.sh build
tests/q5_fourier_readback.sh smoke
tests/q5_fourier_readback.sh reconstruct
# Inspect correctness and a separately profiled copy+wait screen first.
tests/q5_fourier_readback.sh profile
# If the signal warrants it, score alternating uninstrumented Release runs.
tests/q5_fourier_readback.sh timing
# L3 before credit, using the positive candidate (pageable or pinned).
tests/q5_fourier_readback.sh l3 pinned
```

- Heavy commands fail with status 75 rather than queue behind I42. GPU runs
  take the shared build/bench lock first and then `gpu_lock.sh`. Each invocation
  uses a fresh directory in `runs/Q5-fourier-readback`; build and profile use
  separate build trees under `builds/Q5-fourier-readback`.
- `smoke` requires a CUDA test with a gated stream, reuse and byte checks,
  Compute Sanitizer on that test, real G3/L5 unmasked and masked parity for each
  reuse mode, and forced-cap fallback. Allocation error and uncertain completion
  are exercised via injected failures in the host regression, not by stressing
  the shared GPU or forcing an illegal CUDA operation in RELION.
- `reconstruct` adds a same-image `rlnReconstructImageName` label to a copy of
  the 4,501-particle fixture to activate the third site on convergence. It is
  not a scored L3 fixture.
- `profile` reports the host copy+wait range (sum across threads and median
  per call; not elapsed job time). `timing` reports wall time from a different,
  uninstrumented Release build, with warmups and six balanced mode-order blocks
  for each regime. Don't interpret a profiled range as a wall-time gain, or
  credit changes smaller than the matched repeat spread.
- `l3` holds the fixture, flags, layout and build fixed, compares fresh control
  and candidate maps and checks the pinned scientific baseline. Both FSC
  crossings must pass before performance credit. Nothing here promotes a mode
  to default.
