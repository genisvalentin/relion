# I56 — high-priority stream for per-particle image preparation (RELION_PREP_PRIORITY=1), on opt/int3 @ 54e2dc7c

## Code (branch `wp/I56-int3`, worktree `src/wt/I56-int3`)

| commit | content |
|---|---|
| 6a3aec28 | cherry-pick of `wp/I56-prepstream` 3005ea35 onto 54e2dc7c. One conflict in `cuda_ml_optimiser.h` (A2 `a2thread` member/ctor/dtor next to I56 `prepStream`), kept both sides. Entry/exit-fenced call factored into `getFourierTransformsAndCtfsStaged()`, which is now used by **both** call sites: the per-particle path (`accDoExpectationOneParticle`) and the **A2 batched driver stage A** (`a2_batch_driver.cuh` `stageAPrepare`, one call per block member). The WIP did not cover the A2 site, so with B=8 global iterations would have stayed on the per-thread stream. |
| 0bda9c02 | announces the prep stream once per process on stderr (opt-in path only): `I56: RELION_PREP_PRIORITY=1, image preparation on a priority--5 stream (range 0..-5)` |
| 162321a0 | **fix 1 (race)**: `getFourierTransformsAndCtfs` creates `softMaskSum`, `softMaskSum_bg` and `spectrumAndXi2` with `ptrFactory.make(n, 0)`. The explicit stream 0 overrides the factory stream, so these buffers stayed on the per-thread stream. Their init, the `sumToDevice` cub reductions and powerClass (which the WIP launches on `spectrumAndXi2.getStream()`) raced with the prep-stream kernels. Effect: abort with "No orientation was found as better than any other" in G3/L5/RG3/RE2 (`parity-0843f6fd-race/`). The buffers now use `I56_PREP_STREAM(accMLO)`: the prep stream when the switch is on, else 0 as before. |
| 5f6868ff | **fix 2 (teardown)**: `~MlOptimiserCuda` destroyed `prepStream` in its body, and the member `transformer1` was destroyed afterwards. Its deferred frees then ran `cudaEventRecord` on the destroyed stream: SIGSEGV at the end of every expectation (`parity-162321a0-segv/`, backtrace via an LD_PRELOAD SEGV handler: `CudaFFT::~CudaFFT → cudaEventRecord`). The destructor now syncs the stream, clears and re-points transformer1, then destroys the stream. |
| 0843f6fd, 9afa4c6a, (table), 8eba9985 | harness only: `tests/i56_build.sh`, `i56_campaign.sh`, `regimes/{G3,L5}noise.sh`, `i56_l3_layout.sh`, `i56_rankwrap.py`, `i56_l3_table.py`, `i56_score.sh` |

`git diff 54e2dc7c 5f6868ff -- src`: 6 files, +94/−11. Off path: `prepStream == cudaStreamPerThread`, the helper calls the native function unchanged, the three AccPtrs keep stream 0, and `transformer1.setStream(cudaStreamPerThread)` sets the stream it was constructed with.

### Stream-switch review (on path)
- **Ops in the stage**:
  - `TranslateAndNormCorrect` (temp + kernels on the image stream), `runCenterFFT`, cuFFT plans, `multiply` and `windowFourierTransform2` all follow the AccPtr/transformer1 stream. Plans are created in `setSize` after `resetData()` has re-pointed transformer1.
  - `makeNoiseImage` uses `RandomImage.make` plus explicit `transformer1.fouriers` stream for initRND/RND kernels.
  - Soft mask: `softMaskBackgroundValue`, `sumToDevice` (on the ptr stream) and `cosineFilter` use the `devScalars` mask fields, which only this stage touches.
  - powerClass, with `cpToHost`/`streamSync` on the prep stream.
  - CTF/beam tilt are host-only.
  - After fix 1, no op in the stage remains on stream 0. HIP/SYCL branches are untouched.
- **Fencing**:
  - Entry: `cudaStreamSynchronize(cudaStreamPerThread)`. transformer1, devScalars and allocator blocks may still be in use by this thread's earlier work; the allocator's deferred frees are event-ordered anyway.
  - Exit: `cudaStreamSynchronize(prepStream)`. Every later stage runs on the per-thread stream. Every AccPtr created on prepStream is local to the stage and freed with an event on prepStream, so none escapes.
- **A2 driver**: stage A prepares up to 8 members back to back. Each member's prep is individually fenced, so earlier members' stage-A allocations and inits on the per-thread stream are complete before the next prep starts, and the prep output is complete before `stageAAlloc`/stage B. No cross-stream hazard was found.
- **Stream**: created with `cudaStreamDefault` (blocking with respect to the legacy stream), at the greatest priority (−5 on this GPU). Created once per MlOptimiserCuda instance (one per thread per expectation), destroyed in the destructor (fix 2).

## Build `builds/I56`
- `source.sha` 8eba9985. Its src is identical to 5f6868ff (later commits touch tests only). `dirty_after_build.txt` 0.
- Benchmarking (CMake defaults of this tree), CUDA /opt/cuda/current, sm_89 cubin present.
- nvcc `CUDA_FLAGS`: `--default-stream per-thread -Xcompiler -fopenmp -O3 -DTIMING -DCUDA_BENCHMARK ... sm_89 -Xcompiler -march=x86-64-v3,-ffp-contract=off`. CXX: `-O3 ... -march=x86-64-v3 -ffp-contract=off`.
- `relion_refine` d2366c84…, `relion_refine_mpi` 7a57ad78… (`executables.sha256`, verified `sha256sum -c`).
- Superseded receipts are kept with their failed runs: 0843f6fd (`parity-0843f6fd-race/build-receipt`, race) and 162321a0 (`parity-162321a0-segv/`).

## Parity (L2, sub1000, j4, same binary; `parity/`, score `parity/score.md`)
Regimes:
- G3, L5, RG3 and RE2 (all `--zero_mask`).
- **G3noise and L5noise**: the same regimes without `--zero_mask`. These exercise `makeNoiseImage` on the prep stream, which no fixture covered.

Each regime ran 2 reps per arm, interleaved, with order reversed in rep 2. All 24 runs exited 0.

| regime | off r1 vs on r1: \|Δpmax\| / \|ΔLL\| max | floor off r1–r2 | floor on r1–r2 | poses/shifts/classes/nr-sig | map FSC min | verdict |
|---|---|---|---|---|---|---|
| G3 | 1.21e-4 / 4.87e-4 | 1.25e-4 / 4.87e-4 | 1.22e-4 / 4.88e-4 | identical | 1.0000000 | PASS |
| L5 | 6.10e-4 / 0.1 | 6.10e-4 / 0.1 | 3.85e-4 / 0.1 | identical | 1.0000000 | PASS |
| RG3 | 1.22e-4 / 9.77e-4 | 2.03e-4 / 5.03e-4 | 1.21e-4 / 4.88e-4 | identical | 1.0000000 | PASS |
| RE2 | 1.8e-5 / 2.7e-5 | 6.1e-5 / 2.45e-3 (1 nr-sig diff) | 1.6e-5 / 2.7e-5 | identical | 1.0000000 | PASS |
| G3noise | 0 / 0 | 0 / 0 | 0 / 0 | identical | 1.0000000 | PASS |
| L5noise | 0 / 0 | 0 / 0 | 0 / 0 | identical | 1.0000000 | PASS |

- **Not bitwise identical.** No pair is: neither off-vs-on nor the off-vs-off and on-vs-on floors.
- Column byte compare of `run_it001_data.star`: only `NormCorrection`, `LogLikeliContribution` and `MaxValueProbDistribution` differ, with counts equal to the same-arm floor. Example G3: on/off 3/299/260; off/off 1/357/323; on/on 4/307/282. In the noise variants only NormCorrection differs (4 vs floor 8/6).
- `run_it001_model.star` and the class map differ in every pair, including the floors. This is the known non-determinism (FP atomics) of the head, not an I56 effect.

**Stage timers** (`RELION_STAGE_TIMERS=1`, L2 serial j4; `parity/stage_timers.md`). Prep-stage wall, summed over threads, for 1000 particles:

| regime | off | on |
|---|---|---|
| G3 | 1.62 / 1.65 s | 1.46 / 1.39 s |
| RG3 | 1.42 / 1.67 s | 1.38 / 1.33 s |
| G3noise | 1.46 / 1.26 s | 1.21 / 1.05 s |
| L5 | 0.75 / 0.76 s | 0.67 / 0.75 s |
| RE2 | 0.85 / 0.86 s | 0.83 / 0.82 s |

- Prep CPU is unchanged (≈0.6–1.0 s).
- The whole-particle total does not move at L2.
- At L2 j4 the prep wall−CPU gap is only ≈0.2–0.7 s per 1000 particles, far from the 217.7 vs 71.8 s of the original v4 L3 observation.

## Timing: FIX-BG-L3, 2×2 same-binary layout × code (user request), `l3/`
- Setup: n3 (leader + 2 followers), `fixtures/L3.sh`, builds/I56. Cells: {`--j 4`, `--j 8` (NTHREADS=8)} × {unset, `RELION_PREP_PRIORITY=1`}, 2 runs each.
- Run order: j4off j4on j8off j8on | j8on j8off j4on j4off.
- Each run held the bench lock and gpu_lock. Per run we recorded:
  - cgroup `cpu.stat` before and after;
  - per-rank exact CPU (getrusage via `tests/i56_rankwrap.py` as RANK_WRAPPER);
  - nvidia-smi memory sampling at 1 s.
- Scoring: d0 inventory, postproc, FSC gate vs `runs/INT3/verify-default-1/default/run`. This is the same reference as the A2k qual rows; kc-r1's deltas were reproduced exactly.
- Table generator: `tests/i56_l3_table.py` (`l3/table.md`).

**Per run.** The schedule was `22222222334455566777` (20 updates) in every run. E global = sum of the logged per-iteration `expectation` over orders 2–3 (including the `--firstiter_cc` it1); E local = orders ≥ 4 (20 tables; the final joined iteration prints none).

| run | wall s | E global s | E local s | throttled_usec Δ (nr_throttled/periods) | CPU cores leader / f1 / f2 | A2 fallbacks | peak GPU MiB | 0.143 / 0.5 Å | gate 0.10 / strict |
|---|---|---|---|---|---|---|---|---|---|
| j4off-r1 | 163.7 | 58.4 | 65.3 | 0 (0/1635) | 0.99 / 1.63 / 1.57 | all 0, 0 full fallback, 40509 batched | 6359 | 3.011 / 3.493 | PASS / PASS |
| j4off-r2 | 162.4 | 57.2 | 65.4 | 0 (0/1621) | 0.99 / 1.63 / 1.57 | all 0 | 6357 | 3.009 / 3.494 | PASS / PASS |
| j4on-r1 | 159.8 | 56.5 | 63.5 | 0 (0/1595) | 0.99 / 1.68 / 1.62 | all 0 | 6359 | 3.008 / 3.493 | PASS / PASS |
| j4on-r2 | 161.4 | 55.8 | 63.1 | 0 (0/1613) | 0.98 / 1.66 / 1.59 | all 0 | 6359 | 3.009 / 3.495 | PASS / PASS |
| j8off-r1 | 167.4 | 59.9 | 67.3 | 0 (0/1670) | 0.99 / 1.65 / 1.59 | all 0 | 4899 | 3.010 / 3.494 | PASS / PASS |
| j8off-r2 | 167.4 | 59.3 | 68.2 | 0 (0/1674) | 0.99 / 1.65 / 1.59 | all 0 | 4891 | 3.009 / 3.494 | PASS / PASS |
| j8on-r1 | 162.1 | 57.8 | 64.6 | 0 (0/1618) | 0.99 / 1.71 / 1.64 | all 0 | 4899 | 3.009 / 3.495 | PASS / PASS |
| j8on-r2 | 161.9 | 57.6 | 64.8 | 0 (0/1614) | 0.99 / 1.71 / 1.64 | all 0 | 4899 | 3.010 / 3.494 | PASS / PASS |

**Per cell** (mean of 2; spread = (max − min)/mean):

| cell | wall mean (r1, r2) | spread | E global | E local | Δwall vs j4off | ΔE global | ΔE local |
|---|---|---|---|---|---|---|---|
| j4 off | 163.1 (163.7, 162.4) | 0.80% | 57.8 | 65.3 | — | — | — |
| j4 on (I56 code effect) | 160.6 (159.8, 161.4) | 1.00% | 56.2 | 63.3 | **−1.50%** | −2.8% | −3.1% |
| j8 off (layout effect) | 167.4 (167.4, 167.4) | 0.00% | 59.6 | 67.7 | **+2.67%** | +3.2% | +3.6% |
| j8 on | 162.0 (162.1, 161.9) | 0.12% | 57.7 | 64.7 | −0.64% (vs j8off: −3.2%) | −0.1% | −0.9% |

### Observations
- **Code effect at j4.** On is 159.8/161.4 s and off is 162.4/163.7 s. The ranges do not overlap, but the gap is only 1.0 s. The 1.5% mean gain is above the 0.8–1.0% per-cell spread but within the ~0.5–1% BG L3 run-to-run noise documented for the testbed. Both E-step phases move by about 3%, global and local alike. Per-iteration tables show a consistent 0.1–0.3 s per update in both phases.
- **Context.** The head reference A2k ran 159.7/158.3 s on the same fixture in an earlier session, so this session's j4off is about 2.5% slower than that. Cross-session drift is larger than the I56 effect.
- **Layout.** j8 is slower than j4 by 2.7% wall, consistent with the earlier j8 finding. With I56 on, j8 recovers to j4-on level (−3.2% vs j8off), so the priority stream helps more when more threads contend.
- **Leader** uses 0.98–0.99 cores in every run: it busy-spins. Followers use 1.57–1.71 cores at j4 and j8 alike: j8 adds no CPU work.
- **cgroup** throttling was zero in all 8 runs. Container `usage_usec` Δ (688–716 s per run) equals the sum of the three ranks' CPU, so nothing else in the container used CPU. Host loadavg 4.5–12 came from other containers; it is logged in each `run.log`.
- **A2_STATS**: every fallback counter is 0 at j4 and j8 (workspace=0), with 40509 particles batched and 0 full fallbacks in all runs. Peak device memory used is 6.36 GB at j4 and 4.90 GB at j8 (both followers, whole GPU).
- **Quality**: all 8 runs pass the 0.10 Å gate and the strict gate, with identical schedules.

## Verdict
**Merge candidate as opt-in; default-on is not yet qualified.** After two fixes, I56 is correct and passes parity at the run-to-run floor on 6 L2 regimes (including noise masking) and in 8 full L3 runs with the strict gate.

The measured gain is marginal:
- j4: −1.5% wall (E-step global −2.8%, local −3.1%). The ranges do not overlap, but the gap is 1.0 s, and the mean gain is about the size of the cell spread (0.8–1.0%).
- j8: −3.2% against the slower j8 layout.

No cell beats j4/off by ≥ 3%, so the RIB-30K follow-up was skipped per the user's rule.

If the operator applies the integration rule (passes gates and might pay elsewhere → default-on), the next steps would be:
1. flip the default with `RELION_PREP_PRIORITY=0` as the opt-out;
2. qualify with 2 L3 runs against the head build A2k (cross-binary) and one RIB transfer run.

Otherwise park, with reopen condition "more host threads per GPU (j8 or more followers), or prep wall ≫ prep CPU in stage timers".

Not done: nsys confirmation that prep kernels actually run on the priority stream (the stderr announcement and the timing shift are indirect evidence); MPI L2 stage-timer phase (`i56_campaign.sh mpi`).
