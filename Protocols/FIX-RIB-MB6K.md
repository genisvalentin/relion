# FIX-RIB-MB6K — frozen three-body ribosome development fixture

Accepted in [[I62]]; native repeat evidence in [[EXP-I62-BASELINE-288]]. This is the 6,000-particle, 288³, 1.675 Å/px development fixture, not the original 360-pixel extraction or the 30k consensus transfer fixture [[FIX-RIB-30K]]. The two native repeats exercise C1 local orders 4–7, fixed-body transitions, and the joined pass at 3.35 Å Nyquist. Do not use this result to claim high-resolution SSU-head refinement or production-scale transfer.

## Pins

All paths below are relative to `/opt/relion-opt-tools/testbed` unless already absolute.

- Fixture `runs/I62/fixture-288-r1/`: verify `inputs.sha256` from that directory. `fixture.json` gives the 6,000 source-to-stack IDs and original half labels (3,000 each), body mask provenance, pair overlaps and transforms. The original user masks are untouched. Initial body priors are 10° and 2.7 Å; body-relative indexes are `2, 1, 2` for LSU, SSU body, SSU head. Overlap-variant semantics, not `--multibody_norm_overlap`.
- Restart **v2** (since 2026-12-09, [[EXP-I62-RESTART-V2]]): `runs/I62/baseline-288-r2/consensus/run_it002_optimiser.star`; verify all seven dependencies with `sha256sum -c runs/I62/baseline-288-r2/restart.sha256`. Replay checkpoints it006/it011/it013 of the v2 native-a are pinned in `runs/I62/baseline-288-r2/checkpoints.sha256`. The v2 native-a is the control for gates and timing. ~~v1 restart `runs/I62/baseline-288-r1/consensus/run_it002_optimiser.star`~~: its half maps and the v1 replay checkpoints were deleted on 2026-12-09. The v1 native-a/native-b final half maps and receipts remain, but v1 and v2 numbers are not comparable.
- **v3 — new body masks, for all future jobs (user, 2026-12-09; built, [[EXP-I62-RESTART-V3]]).** The user found the SSU head problematic with the v1/v2 masks and supplied `SSU_body_mask_hermes.mrc`, `SSU_head_mask_hermes.mrc` and `LSU_mask_hermes.mrc` (`/workspace/projects/RELION-opt`).
  - **Intake** (`runs/I62/intake_masks_r2.py`, `runs/I62/mask-intake-r2/intake.json`, `overlay.png`): same grid as the v1 masks (360³, 1.34 Å, origin 0), values in [0, 1], each body one region of density. Compared with v1:

    | body | effective volume | centre shift | soft Jaccard vs v1 |
    |---|---:|---:|---:|
    | LSU | 1.82× | 8.8 vox | 0.55 |
    | SSU body | 1.65× | 4.8 vox | 0.60 |
    | SSU head | 1.87× | 5.5 vox | 0.53 |

    Above-0.5 overlaps between bodies grow from 8.7k/146/4.8k to 161k/28k/52k voxels (LSU–body, LSU–head, body–head).
  - **Fixture** `runs/I62/fixture-288-r2/` (`rebuild288_v3.py`): masks resampled 360 → 288 with the r1 routine (`prepare288.mask_copy`); same body rows (2/1/2, 10°, 2.7 Å); particles and reference are r1's (symlinks). Verify `inputs.sha256` there.
  - **Restart and control** `runs/I62/baseline-288-r3/`: the v2 consensus restart is reused (the consensus does not read body masks). native-a is the v2 argv with only `--o` and `--multibody_masks` changed. Replay checkpoints are chosen from the v3 log (`checkpoints.json`), because the v3 trajectory need not match v2.
  - **Comparability:** v3 numbers are comparable only with v3 runs. Completed v2 benchmarks are not re-run (user).
  - **native-a v3:** 1,715.2 s with 12 updates; joined Nyquist pass at 12. Per-body crossings with the v3 masks: LSU 4.64 / 7.96, SSU body 5.47 / 9.01, SSU head 8.87 / 14.89 Å. Replay checkpoints it005, 006, 008, 009, 011 are pinned in `baseline-288-r3/checkpoints.sha256`.
  - **Harness:** `FIX_RIB_VERSION` = `v3` (default) or `v2`. It is not a `RELION_*` variable, so queue scripts keep it. It selects the fixture and campaign in `replay288.py` (and therefore `l3.py`), `census.py` and `gate_mb.py`.
    - **Census points v3:** U1 (consensus restart), U7 (it006, head fixed), U10 (it009, SSU body and head fixed), J12 (joined pass from it011).
    - **Census points v2:** U1, U7, U12, J14, as before.
    - **Default gate control (v3):** `baseline-288-r3/native-a`.
- Baseline binary: `builds/V11-Ada/bin/relion_refine_mpi` (`5897ed9d0039444a38ad37890d32153539950e64`, v11 Ada default, not the peeled tag; native sm_89). Use `source.sha`, `executables.sha256`, saved `argv.json` and `launch.json`, n3/j2 on device 0, no MPS, PTX JIT enabled (native sm_89 cubins still run; cuFFT JIT-compiles its plans). Never launch with `CUDA_DISABLE_PTX_JIT=1`: cuFFT plan creation then depends on the driver compute cache, so a cold cache aborts in `projector.cpp:94` and a partly warm one sends every I49 reconstruction to the CPU (the I62 repeats). The launchers strip the flag and fail a run on any `I49 … CPU reconstruct`/`I49 cuFFT error` line ([[EXP-I79-PTXJIT]]). Timing control: `runs/I79/control-r1` (2,485.0 s). Lock order and power controls are in [[05-Test-Environment]].
- Scorer: `builds/V11-Ada/install/bin/relion_postprocess` SHA-256 `943a6a74bbfcdf36845d819560a1c5129c67858efec21f84e01ca5f450206829`, `tools/fsc_metrics.py` SHA-256 `6a2e8646df75d9d4600b095a0fceb94d24de11df62a3bf76d1ef172eea7cd772`. The postprocess command per body is pinned in `native-a/body00{1,2,3}/pp/argv.json`; use the matched body mask, explicit independent half pair, `--angpix 1.675 --force_mask --random_seed 62006`.

## Launch and score

- **L2-MBSMOKE:** saved two-body 240-particle run `runs/I62/smoke-two-body-r1/` and three-body smoke `runs/I62/smoke-r1/`. For a fresh 288-grid one-update replay: `flock -n /tmp/relion-opt-build-or-bench.lock ./gpu_lock.sh python3 -u runs/I62/replay288.py runs/I62/<fresh-replay-name> --updates 1`. Add `--unsubtracted-reconstruction` only to cover the alternate M-step input; likelihood subtraction still runs. This is not a full quality or performance comparison. For kernel-level same-call capture use this checkpoint plus issue-specific diagnostics, not pre-existing replay buffers.
- **L3-MBRIB:** the same `replay288.py` command with `--updates 45` and a fresh output name runs through native convergence and scores per body. Default reconstruction is subtracted. Fail on nonzero child exit, missing native convergence or CUDA dispatch, changed image→half labels, missing body metadata or nonfinite FSC. The final unfiltered half-maps come from separately saved half accumulators before joining; never score `run_body*.mrc`. Keep `native-a` as scientific control and `native-b` as repeat-spread receipt. Candidates use the same checkpoint/fixture/argv and a pinned changed binary in an issue-specific copy of the launcher; postprocess and compare each matching `bodyNNN` directory with `python3 tools/fsc_metrics.py --gate CONTROL_BODY CANDIDATE_BODY`.
- Apply [[POL-GATES]] body by body. Record all crossing locations and curves, especially the SSU head: the first downward crossing is used consistently, but its curve crosses both thresholds more than once. Do not substitute a later crossing and do not claim strict agreement when only the 0.10 Å gate passes. For I63 profiling distinguish the all-active early windows, partially fixed windows and joined pass before attributing stage costs.
