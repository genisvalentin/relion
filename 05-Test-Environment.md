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
| L2-K1-REPLAY | `wp/I21-capture` `tests/i21_build.sh`, then `tests/i21_capture_qualify.sh runs/I21/<fresh>` (G3 serial and L5 MPI sub200; capture on/off/off2 plus replay), or `tests/i21_replay_all.sh` to rescore existing captures | Capture-neutral poses; every capture replays through `d2c_tiled::run` with identical geometry, finite values, identical argmin, and error within `ksplit·2⁻²⁴·|value|`. Qualified for config 50 only ([[EXP-I21]]). |
| L3-BG | `fixtures/L3.sh` with `RELION_BIN` and `OUTDIR`; `tools/postproc.sh` | Check MPI child status, CUDA dispatch and both half-maps before scoring. Use matching postprocess/map inputs and `tools/fsc_metrics.py --gate CONTROL CANDIDATE`; score scientific reference separately if called for. |
| L3-TRANSFER | Use the chosen fixture's frozen argv/working directory, and use per-arm postprocessing from its documented recipe. For Q6 ribosome use the saved `runs/Q6-ctf-transfer/plan.json` as the exact argv/env/postprocess template and `runner.py` as reference; **do not launch in the saved directory**. See [[FIX-RIB-30K]]. | Preserve fixture, assignments, mask and launch layout. Write fresh arms, check exit/dispatch/final half-maps, score against matched control and pinned reference. Confirm targeted feature engages. |

**Lock order:** heavy builds and scored benchmarks take `/tmp/relion-opt-build-or-bench.lock` first (e.g. `flock /tmp/relion-opt-build-or-bench.lock …`); GPU work uses `gpu_lock.sh` inside that lock. Do not bypass busy detection or time concurrent builds/CPU-heavy jobs. Keep lock wait out of wall timing. Existing helpers may already acquire the GPU lock; do not acquire it twice. Use `cuobjdump`, Compute Sanitizer, Nsight Systems/Compute and `tools/README.md` as applicable; diagnostic/profile runs are not scored timing. Preserve separate refinement, postprocess and scorer exits; `L3.sh` and the L2 wrappers printing `EXIT_CODE` does not guarantee the shell’s exit is the child’s exit.

**Capture gaps:** `L1-COARSE` is the legacy test ID. Integrated K1 capture/replay is registered as `L2-K1-REPLAY` ([[I21]], [[EXP-I21]]; config 50 only); [[I23]] owns its consumer acceptance. Stage-matched fine capture belongs to [[A5]], and weighted-sum/BP capture to [[I51]]. Use their pinned recipes once available, not the legacy coarse entry.

**Add a new test:** specify the missing coverage in the issue, and keep first-use diagnostics in the experiment. Add a stable test ID here only after recording the reusable launcher, fixture, expected artifacts, scorer and qualification; update the protocol version if semantics change. Do not rewrite an old receipt to point to a revised test. See [[Experiment-template]] and [[POL-GATES]].

See [[POL-INTEGRATION]] when a measured local speedup does not change full-refinement wall time.

## Storage and retention (cleanup 2026-11-24)

At the user's request, `/opt/relion-opt-tools` was cleaned from 98% to 72% full: 492 GB freed. Manifest and script: `testbed/reports/cleanup-2026-11-24/{cleanup.py,manifest.tsv,apply.log}`.

- **Run maps:** all `.mrc`/`.mrcs` in `testbed/runs` were removed. Star files, logs, JSON receipts and `pp/postprocess.star` remain, so FSC gates and earlier experiment numbers stay checkable. **Kept:** the final maps (`run_half{1,2}_class001_unfil.mrc`, `run_class001.mrc`, `pp/*.mrc`) of the pinned references `runs/L3/baseline_pad1`, `runs/EMPIAR-10028/baseline-30k-r1` and `runs/EMPIAR-10097/baseline-50k-r1`. Going forward, delete a campaign's maps once it has been scored.
- **Datasets:** removed the retired EMPIAR-10256 ([[EXP-FIXTURES]]) and EMPIAR-13510 ([[I32]]) together with their runs. Also removed superseded parent subsets (10k for both, 10097 30k) and download fragments (`ranges/`). The fixture stacks `EMPIAR-10028/30k/subset.mrcs` ([[FIX-RIB-30K]]) and `EMPIAR-10097/50k/subset.mrcs` ([[FIX-HA-50K]]) are self-contained and hash-verified after cleanup; provenance manifests stay.
- **Builds kept:** `I52` (active), `INT3` (`opt/int3`), `INT2-bench` (`opt/int2`, [[06-Releases#v1 — relion-opt-v1|REL-v1]]), `I21-capture` (`L2-K1-REPLAY`), `baseline-bench` and `baseline-prof` (pristine upstream). The postprocess tool `relion-fixed` and its build tree are also kept. 32 deprecated work-package builds were removed; worktrees and branches are untouched, so any of them can be rebuilt from git.

## Screening vs claims (2026-11-25)

[[FIX-BG-L3]] run-to-run spread on the current head is low: identical-config arms within ~0.4% ([[EXP-J8]]). **Screen a change with 1–2 alternating pairs** using `tests/l3_pairs.sh` (branch `bench/harness`: env/thread arms on one build, relopt scoring, maps removed after scoring). Extend to ≥ 3 pairs only for a performance claim ([[POL-GATES]]) or when the screen is within the spread. Quality gates apply to every run.
