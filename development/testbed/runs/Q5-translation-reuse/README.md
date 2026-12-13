# Q5-6d fine-to-Store phase ramps

Base `857f12cf` (`wp/Q5-integration`, candidate). Source worktree `src/wt/Q5-translation-reuse`, native CUDA Toolkit `/opt/cuda/current`, target `sm_89`, build `builds/Q5-translation-reuse` (Benchmarking). Source SHA-256 and candidate diff are pinned in `source.sha256` and `source.diff`.

## Scope and safety

`RELION_Q5_TRANSLATION_REUSE=1` is the sole opt-in. It requires one SPA image, one class/body, 2D shifts and images against a 3D reference, ordinary non-helical/non-tomo and non-CC refinement, oversampling 1, a complete zero-based translation range and 4 fine shifts per coarse shift. The default, other switch values (except diagnostics below), other backends/geometries, skip modes and any unready or incompatible producer use the local phase allocation/fill/upload.

The fine and Store formulas use the same translation sampling sequence and perturbation, adaptive oversampling, pixel size and optics-group **full** image size. `Store` updates the Euler angles and offsets first: those matter for the helical/tomo formulas, but not for the eligible SPA formula. The particle/body owns its own `AccPtr`; it is not copied from another owner or retained by the thread. The fine upload is issued on `cudaStreamPerThread`, followed by the existing PT→class fork and class→PT join. The Store fork and join are unchanged; the owner retires only after those consumers have been joined, on the same per-thread stream via `AccPtr` deferred retirement.

`check-off` retains fine host bytes for a diagnostic comparison and still allocates/uploads the independently generated Store phases. `check` independently fills Store's host array and `memcmp`s all X/Y/Z bytes on the same live particle, retaining the fine buffer when equal. A difference falls back to a normal Store device allocation and upload. Diagnostic logging counts calls at the actual Store device-allocation and upload sites; production `=1` skips the Store host allocation too. No diagnostics run in timing/trace mode.

## Reproduction

From `/opt/relion-opt-tools/testbed`, `bash runs/Q5-translation-reuse/run.sh check|timed|trace` (each argument is a separate invocation). The runner pins the binary hash, takes `/tmp/relion-opt-build-or-bench.lock` and enters `gpu_lock.sh` before every GPU invocation. Timing is the unchanged one-iteration pad-1 G3/L5 fixture, sub1000/j4/K1, one warm-up per mode then three interleaved repeats per mode. Existing pad-1 reference data is read-only. Trace is uninstrumented unset/`1`, sub200. `check_phase.py`, `summarize.py` and `summarize_trace.py` produce the exact-copy gate, fixture correctness/timing summary and CUDA H2D count respectively.

## Results

- Source commit `0116d71e7ba3784ab060c611c6ade8055d63b36b`; verified source hash matches the source used by the build. `BUILD_EXIT=0`, six `sm_89` cubins. Tested executable SHA-256 `7d0b8abb68b5f25f3a3dde6b89265060c0789f8cf3875acf469a44aa319dd65c`.
- G3 and L5 each compared all 252 `float` phase elements (84 shifts × 3 axes) bit-for-bit, for all 1,000 particles in each of `check-off` and `check`: zero differences. The actual Store call sites counted 1,000 device allocations and 1,000 uploads with reuse off, zero with reuse on, in each regime.
- Uninstrumented Nsight sub200 traces: in each regime the 1,008-byte H2D calls went from 400 to 200; all other H2D counts were unchanged. There were 200 fewer allocator retirement records and the same 1,600 PT-stream event records and 1,600 stream waits in both modes. Counts are pooled allocations, not `cudaMalloc` calls.
- `--skip_rotate` and `--firstiter_cc` controls used the legacy path and passed the output comparisons. Other excluded modes were not GPU-tested.
- All comparisons passed the existing pad-1 exact thresholds (including all 12 comparisons to reference rep1). In every same-binary A/B and diagnostic A/B, stored poses, shifts and significant-sample counts were identical. Worst timing A/B minimum map FSCs were 0.9999999938 (G3) and 0.9999999992 (L5). Maps and STARs were not generally byte-identical; pmax and likelihood variation stayed at repeat scale.

| Regime | E-step off median (IQR), s | E-step on median (IQR), s | On vs off | Wall off → on, s |
|---|---:|---:|---:|---:|
| G3 | 5.187 (0.0130) | 5.198 (0.0180) | +0.21% | 8.385 → 8.488 |
| L5 | 1.267 (0.0120) | 1.264 (0.0035) | -0.24% | 4.542 → 4.512 |

The E-step differences were smaller than the observed repeat spreads: no timing benefit established. Timed launch one-minute load averages were 2.86–3.54, with no other visible CPU-heavy process in those launch snapshots. Median off/on GPU temperatures were 56/56 °C for G3 and 50/50 °C for L5. This is L2 evidence only, not enabled by default, not a combined/default-path or full MPI L3 qualification.

Primary evidence: `check.log`, `trace-summary.log`, `trace-summary.json`, `metrics.log`, `summary.json`, and the raw `G3/` and `L5/` subdirectories.
