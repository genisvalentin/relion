---
type: "experiment"
id: "EXP-I95-PROJECTOR"
title: "I95 projector admission: 22.89% less classification wall, gates PASS"
issues: ["[[I95]]"]
kind: "comparison"
test_layer: "L3"
fixture_id: "FIX-RIB-MB6K"
policy_id: "POL-GATES"
execution_state: "complete"
quality_verdict: "All six classification arms PASS native gates; all four candidate arms preserve 6000/6000 final classes vs A1. BG L3 off/on strict FSC PASS; L2-MBSMOKE PASS."
performance_verdict: "Same-binary interleaved j8 off 247.6/248.7 s vs on 192.2/190.5 s; means 248.15 -> 191.35 s (-22.89%, -56.80 s, 1.297x). j12 191.8 s, j16 195.3 s: keep j8. BG integration 58.5/58.3 s, no speedup credit."
provenance: "measured"
source_shas: ["844ae2e7663fca59d60720e5f168a4a3e1316083", "96888b50aa03769318bb68193a192864576e349d"]
artifact_paths: ["runs/I95/projector_probe.py", "runs/I95/projector-probe/summary.json", "runs/I95/projector-probe/particle-compare.txt", "runs/I95/build-projector.out", "builds/I95proj/source.sha", "builds/I95proj/executables.sha256", "runs/I95/projector_validate.py", "runs/I95/projector-smoke/summary.json", "runs/I95/projector-smoke/off/run.log", "runs/I95/projector-smoke/on/run.log", "runs/I95/projector-smoke/on/regression.txt", "runs/I95/projector-smoke/particles.txt", "runs/I95/projector-smoke/smoke-map-comparison.txt", "runs/I95/projector-full/summary.json", "runs/I95/projector-full/analysis.json", "runs/I95/projector-full/comparison.md", "runs/I95/projector_report.py", "runs/I95/projector_integration.py", "runs/I95/projector-integration.out", "runs/I95/projector-integration/BG0/gate.txt", "runs/I95/projector-integration/BG1/gate.txt", "runs/I95/projector-integration/mbsmoke.log", "runs/I95/projector-integration/fsc-overlay.svg"]
---

# I95 projector admission

## Outcome

**Projector slice accepted on its qualified branch**, `wp/I95-projector` @ `844ae2e7663fca59d60720e5f168a4a3e1316083` (worktree `src/wt/I95`, build `builds/I95proj`). FIX-RIB-CLS same-binary interleaved control/candidate wall **248.15 → 191.35 s (−22.89%, −56.80 s, 1.297×)**. All classification gates and shared-path integration checks pass. No new dependencies.

The change is default-on within this branch with `RELION_I95_PROJECTOR_ADMISSION=0` as opt-out. Classification itself remains opt-in with `RELION_I95_SKIPALIGN_GPU=1 --gpu 0`. **Subsequently merged with v15 and released as v16** @ `8f018c20` after archive/default/rollback qualification ([[EXP-I95-V16-RELEASE]]). The source/build numbers in this note remain the exact donor measurements, not measurements of that later release tree. No P100 performance claim or full multi-body transfer claim.

## Diagnosis and control

Starting source `wp/I95` @ `96888b50`, build `I95h`. In `computeFourierTransformMap`, I49-S4 reserves its temporary allocator then immediately releases the device semaphore. When a second concurrent reservation cannot fit, the peer switches to the CPU FFT instead of waiting for that temporary storage to return.

`projector_probe.py` compared the unchanged binary, FIX-RIB-CLS two iterations, n3/j8, seed 9500, default vs `RELION_I49_SEMNARROW=0`:

| arm | wall s (diagnostic) | rank 1 transform s | rank 2 transform s | rank 2 total projector s |
|---|---:|---:|---:|---:|
| default | 24.5 | 0.247 | 4.861 | 7.508 |
| full-call lock | 20.1 | 0.278 | 0.206 | 3.068 |

Eight projector calls per rank include four heavy builds and four shape-only receives: without split halves, `PPrefRank` distributes classes across followers (`ml_optimiser_mpi.cpp:1167–1180`). The earlier handoff's claim that each follower builds all four classes was imprecise. All 6,000 classes agree; poses/offsets unchanged; maximum norm-correction difference 2e-6.

## Source change and regression

In `projector.cpp:293–320` at the tested SHA, retain the semaphore through the build when another equal reservation cannot fit (`mem_req > mem_free - mem_req`). Otherwise keep narrow locking. The enclosing `mem_free > mem_req` branch prevents unsigned subtraction underflow. The allocator is destroyed before a retained semaphore is released; no MPI operation occurs while holding this lock. Numerical kernels and genuine insufficient-capacity CPU fallback are unchanged. `RELION_I49_SEMNARROW=0` still forces full-call locking. Timer diagnostics count concurrent/serialized admissions and CPU memory fallbacks.

This is an equal-reservation lookahead, not a general cross-process memory scheduler: asymmetric simultaneous projector sizes or unrelated allocations can still cause fallback. Small-build concurrency is explicitly covered below.

Committed before build; Ada Release flags match V11-Ada, both executable hashes verified. `tests/test_i95_projector_admission.py` catches CPU FFT/gridding cost on the exact two-iteration fixture. **RED:** old default rank 2 transform 4.861 s exceeds its generous 1 s limit; same-binary off fails too. **GREEN:** candidate on passes, four serialized GPU admissions per follower and zero CPU memory fallbacks; transform rank 1/2 is 0.273/0.205 s.

Same-binary smoke: off/on wall 24.7/19.8 s (diagnostic only); 6000/6000 same classes, identical occupancies/resolutions, unchanged angles/offsets, maximum norm difference 2e-6; class-map rel-RMS 5.833e-7, 1.806e-6, 6.402e-7, 2.311e-6.

Harness recovery: both smoke executions succeeded, but the orchestration first expected eight heavy admissions rather than four per follower. Corrected the assertion from native `PPrefRank` ownership, scored existing outputs without rerunning, then cleaned them. This was a harness assertion failure, not an executable failure.

## Full classification campaign

`projector_validate.py full`: A1(off), B1(on), B2(on), A2(off), n3/j8; candidate j12/j16 afterward. Identical FIX-RIB-CLS, K4, 25 iterations, seed 9500, LSU mask. Timed runs have MSTEP timers off. Build/benchmark and GPU locks serialize heavy work; runmon records AC/clocks/throttling.

| arm | admission | j | wall s | update wall s | throttled s | native class agreement | native gates |
|---|---|---:|---:|---:|---:|---:|---|
| A1 | off | 8 | 247.6 | 240.1 | 0.0 | 97.43% | PASS |
| B1 | on | 8 | 192.2 | 184.4 | 0.1 | 97.43% | PASS |
| B2 | on | 8 | 190.5 | 182.8 | 0.0 | 97.43% | PASS |
| A2 | off | 8 | 248.7 | 240.8 | 0.0 | 97.43% | PASS |
| B12 | on | 12 | 191.8 | 184.1 | 0.0 | 97.43% | PASS |
| B16 | on | 16 | 195.3 | 187.4 | 0.7 | 97.43% | PASS |

AC online throughout; median GPU clocks 2145 MHz except A1 2160 MHz. The j8 effect exceeds repeat spread. j12/j16 show no extra gain; **keep j8**. Historical comparisons, not same-session controlled CPU/native gains: 191.35 s is 2.63× the earlier CPU opt/int24 speed and 3.90× the earlier native speed ([[EXP-I95-BASE]]).

Existing I95 gates: agreement >=97.3%, main occupancy within 0.005 of native, equal main resolution, main map rel-RMS <=0.011; minor classes reported, not gated. Every arm gives main occupancy 0.8518 vs native 0.8522, resolution 9.65 Å, native-main-map rel-RMS 5.607e-3. The systematic native/opt minor-class difference is unchanged and remains outside this slice.

B1/B2/B12/B16 all preserve A1's **6000/6000 final classes**. Main-map rel-RMS vs A1: 1.413e-7, 2.913e-7, 2.137e-7, 1.933e-7. B1's minor-map rel-RMS: 4.362e-5, 1.461e-4, 1.469e-5. Control repeat A2 vs A1: 99.98% agreement, main-map rel-RMS 1.078e-6. A1 vs previous GPU G.1: 99.98%, 8.000e-7.

`projector_report.py --final` verifies six unique arms, explicit env labels, complete per-arm 26-row iteration reports (initial state + 25 updates), and monitor samples. Reports: each arm's `iterations.md/.json`; consolidated `projector-full/comparison.md` and `analysis.json`. Classification is not gold-standard split-half refinement, so no classification half-map FSC overlay is claimed.

## Shared-path integration

`projector_integration.py`, same pinned build, default classification opt-in unset:

| test | old admission | capacity-aware admission | result |
|---|---:|---:|---|
| FIX-BG-L3 diagnostic wall s | 58.5 | 58.3 | no speedup credit; single integration pair |
| corrected masked FSC 0.143 Å | 3.0078 | 3.0079 | both strict PASS vs pinned baseline |
| corrected masked FSC 0.5 Å | 3.4949 | 3.4949 | both strict PASS vs pinned baseline |
| GPU admissions per follower | concurrent | 21 concurrent | small-build concurrency retained, zero CPU memory fallbacks |
| L2-MBSMOKE | — | first update | PASS, full roster and all six body/half map headers |

Corrected FSC overlay `projector-integration/fsc-overlay.svg` generated with `refine_report.py fsc --diff` and visually checked in the browser (curves overlap). This is not a full multi-body final-map gate.

## Cleanup and next action

Every arm's maps/data and per-update model/sampling files were deleted after scoring; A1 final outputs were kept only until the last comparison. Final audit across probe/smoke/full/integration: **zero bulky files left to delete**; fixture and historical gate controls untouched. Build recipe removed object/archive intermediates; source branch and verified candidate executable remain. Testbed free space: 498 GiB reported by `df -h` after cleanup.

Projector slice is complete and accepted locally. I95 remains active for the separately proposed particle-batching work and the existing CPU/native minor-class investigation. The later v16 combined tree is qualified and released in [[EXP-I95-V16-RELEASE]]; no donor measurements in this note were relabeled.
