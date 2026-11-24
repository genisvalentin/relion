# Test environment — subagent quickstart

Read this with the owning issue. Its work package selects fixture, recipe, base/candidate and allowed changes. This page describes known testbed capabilities, not a live resource check or authorization to run.

**Landmarks:** testbed root `/opt/relion-opt-tools/testbed`; source Git `src/relion`; per-issue paths `src/wt/<issue>`, `builds/<issue>`, `runs/<issue>/<campaign>/<arm>`. Shared fixture data and historical outputs are **read-only**. Build only in your assigned fresh directory. Recorded benchmark host: RTX 2000 Ada Laptop (sm_89, 8 GB, driver 595.99.02), Core Ultra 7 165H, container allowance 20 CPUs / 24 GiB; CUDA 13.2 at `/opt/cuda/current`, GCC 14, CMake 3.26, OpenMPI 5.0.7, FFTW 3.3.10. Preflight actual quotas, CUDA dispatch/cubin, free artifact storage and executable hash; do not assume the saved inventory matches your session.

**Fixtures:** [[FIX-BG-L2]] (regime subsets), [[FIX-BG-L3]] (primary code accounting), [[FIX-RIB-30K]] and [[FIX-HA-50K]] (transfer, only where the tested path engages). Historical attempts are in [[EXP-FIXTURES]]. Set `TMPDIR` to disk-backed testbed/assigned scratch; set `LD_LIBRARY_PATH=/opt/cuda/current/lib64:${LD_LIBRARY_PATH:-}` for these saved CUDA builds. Pinned code-only layout is n3/j4, no MPS, baseline flags; serial L2 uses j4 unless the issue calls out a separate coverage case.

## Available tests

| Test ID | Entry point / recipe relative to testbed | Completion and scoring |
|---|---|---|
| L0-POSTERIOR | `phaseM/h0/README.md` and `phaseM/h0/selfcheck.py` | Pose smoke is not calibrated posterior coverage. See [[I07]] and [[POL-GATES]] before using any M gate. |
| L1-COARSE | `l1bench/README.md`, `l1bench/capture_l2.sh`, `l1bench/replay_diff2.sh` | Saved capture/manifest and reported ≤1e-4 per-output relative tolerance for legacy non-CC coarse only. Integrated capture is separate work; see [[I21]]. |
| L2-G2, L2-G3, L2-L4, L2-L5 | `fixtures/regimes/{G2,G3,L4,L5}.sh` with `RELION_BIN` and fresh `OUTDIR`; `tools/run_regime.sh` for supported repeat layouts | Require recorded `EXIT_CODE 0`, expected runtime outputs and actual backend; compare with `tools/compare_runs.py` using `fixtures/thresholds_pad1.json`. Argument patterns in `tools/README.md`; reports name subset, regime and repeats. |
| L2-SMOKE | Focused GPU test: use the issue’s branch-specific qualification recipe, not a universal launcher. For Q6 use the saved diagnostic/smoke scopes in [[EXP-Q6-GRID]] and [[EXP-Q6-PARITY]]; Q5 masks use `runs/Q5-correctness/helical_smoke.py` for reference. | Require intended CUDA path and fallback/controls where applicable. Save CTest/sanitizer or path-specific receipts. No L3 credit. |
| L3-BG | `fixtures/L3.sh` with `RELION_BIN` and `OUTDIR`; `tools/postproc.sh` | Check MPI child status, CUDA dispatch and both half-maps before scoring. Use matching postprocess/map inputs and `tools/fsc_metrics.py --gate CONTROL CANDIDATE`; score scientific reference separately if called for. |
| L3-TRANSFER | Use the chosen fixture's frozen argv/working directory, and use per-arm postprocessing from its documented recipe. For Q6 ribosome use the saved `runs/Q6-ctf-transfer/plan.json` as the exact argv/env/postprocess template and `runner.py` as reference; **do not launch in the saved directory**. See [[FIX-RIB-30K]]. | Preserve fixture, assignments, mask and launch layout. Write fresh arms, check exit/dispatch/final half-maps, score against matched control and pinned reference. Confirm targeted feature engages. |

**Lock order:** heavy builds and scored benchmarks take `/tmp/relion-opt-build-or-bench.lock` first (e.g. `flock /tmp/relion-opt-build-or-bench.lock …`); GPU work uses `gpu_lock.sh` inside that lock. Do not bypass busy detection or time concurrent builds/CPU-heavy jobs. Keep lock wait out of wall timing. Existing helpers may already acquire the GPU lock; do not acquire it twice. Use `cuobjdump`, Compute Sanitizer, Nsight Systems/Compute and `tools/README.md` as applicable; diagnostic/profile runs are not scored timing. Preserve separate refinement, postprocess and scorer exits; `L3.sh` and the L2 wrappers printing `EXIT_CODE` does not guarantee the shell’s exit is the child’s exit.

**Capture gaps:** `L1-COARSE` is the legacy test ID. Integrated K1 capture/replay belongs to [[I21]] and is not yet a registered replacement; [[I23]] owns its consumer acceptance. Stage-matched fine capture belongs to [[A5]], and weighted-sum/BP capture to [[I51]]. Use their pinned recipes once available, not the legacy coarse entry.

**Add a new test:** specify the missing coverage in the issue, and keep first-use diagnostics in the experiment. Add a stable test ID here only after recording the reusable launcher, fixture, expected artifacts, scorer and qualification; update the protocol version if semantics change. Do not rewrite an old receipt to point to a revised test. See [[Experiment-template]] and [[POL-GATES]].

See [[POL-INTEGRATION]] when a measured local speedup does not change full-refinement wall time.
