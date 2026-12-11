---
type: "experiment"
id: "EXP-I95-PROJECTOR"
title: "I95 projector admission: avoid transient-memory CPU FFT fallback"
issues: ["[[I95]]"]
kind: "comparison"
test_layer: "L3"
fixture_id: "FIX-RIB-MB6K"
policy_id: "POL-GATES"
execution_state: "running"
quality_verdict: "j8 A1/B1/B2/A2 all PASS native classification gates; both candidates agree 6000/6000 with A1, main-map rel-RMS 1.413e-7/2.913e-7. Thread sweep and shared-path integration pending."
performance_verdict: "Same-binary interleaved j8 off 247.6/248.7 s vs on 192.2/190.5 s; means 248.15 -> 191.35 s (-22.89%, -56.80 s, 1.297x). Thread sweep/integration pending."
provenance: "measured"
source_shas: ["844ae2e7663fca59d60720e5f168a4a3e1316083", "96888b50aa03769318bb68193a192864576e349d"]
artifact_paths: ["runs/I95/projector_probe.py", "runs/I95/projector-probe/summary.json", "runs/I95/projector-probe/particle-compare.txt", "runs/I95/build-projector.out", "builds/I95proj/source.sha", "builds/I95proj/executables.sha256", "runs/I95/projector_validate.py", "runs/I95/projector-smoke/summary.json", "runs/I95/projector-smoke/off/run.log", "runs/I95/projector-smoke/on/run.log", "runs/I95/projector-smoke/on/regression.txt", "runs/I95/projector-smoke/particles.txt", "runs/I95/projector-smoke/smoke-map-comparison.txt"]
---

# I95 projector admission

## Diagnosis and control

Starting source `wp/I95` @ `96888b50`, build `I95h`. Under `computeFourierTransformMap`'s device semaphore, I49-S4 reserves its allocator then immediately releases the semaphore. With a large padded volume, a second concurrent reservation cannot fit, so the peer switches to the CPU FFT instead of waiting for temporary device storage to be returned.

`runs/I95/projector_probe.py` compared the unchanged binary, FIX-RIB-CLS two iterations, n3/j8, seed 9500, default vs `RELION_I49_SEMNARROW=0`:

| arm | wall s (diagnostic) | rank 1 transform s | rank 2 transform s | rank 2 total projector s |
|---|---:|---:|---:|---:|
| default | 24.5 | 0.247 | 4.861 | 7.508 |
| full-call lock | 20.1 | 0.278 | 0.206 | 3.068 |

Eight projector calls per rank include four real builds and four shape-only receives: without split halves, `PPrefRank` distributes the four classes across followers (`ml_optimiser_mpi.cpp:1167–1180`). The earlier handoff's wording that each follower builds four classes was imprecise.

Classes agree for all 6,000 particles, poses/offsets unchanged; maximum norm-correction difference 2e-6. Probe intermediates deleted after comparison.

## Source change

`wp/I95-projector` @ `844ae2e7663fca59d60720e5f168a4a3e1316083`, worktree `src/wt/I95`, built clean as `builds/I95proj` with the existing Ada Release recipe. Compiler flags match V11-Ada; both executable hashes verified.

In `projector.cpp`, retain the semaphore through the build if a second equal reservation cannot fit in the initially available memory (`mem_req > mem_free - mem_req`). Otherwise keep the existing narrow-lock behavior. This is an admission policy change, not a numerical-kernel change; no dependencies added. True-capacity CPU fallback is unchanged. `RELION_I95_PROJECTOR_ADMISSION=0` restores previous behavior; `RELION_I49_SEMNARROW=0` still forces full-call locking.

Timer diagnostics count concurrent/serialized admissions and actual CPU memory fallbacks. Applies to CUDA projector builds generally; other refinement modes need integration checks before merging.

## RED / GREEN and smoke

`tests/test_i95_projector_admission.py` asserts that both ranks avoid the CPU FFT/gridding cost on the exact two-iteration fixture. RED on old default: rank 2 transform 4.861 s exceeds the generous 1 s limit. Same-binary off also fails as expected; candidate on passes.

Candidate smoke (`projector_validate.py smoke`):
- off 24.7 s; on 19.8 s (diagnostic, not scored full-run gain);
- on: four serialized GPU admissions per follower, zero CPU memory fallbacks;
- on transform: rank 1 0.273 s, rank 2 0.205 s;
- 6000/6000 class agreement, identical occupancies and estimated resolutions;
- all-class map rel-RMS: 5.833e-7, 1.806e-6, 6.402e-7, 2.311e-6;
- unchanged angles/offsets; maximum norm-correction difference 2e-6.

Harness recovery: the first smoke orchestration stopped after both successful runs because it incorrectly expected eight *heavy* admissions per follower rather than four. Corrected the assertion using native `PPrefRank` ownership, generated reports/scored preserved outputs without rerunning, then deleted 1.5 GB of maps/data. This was a harness assertion failure, not an executable failure.

## Full campaign (running)

`projector_validate.py full`: same binary A1(off), B1(on), B2(on), A2(off), n3/j8; candidate j12/j16 afterward. Each arm uses unchanged FIX-RIB-CLS K4, 25 iterations, seed 9500, LSU mask. Timed runs have MSTEP timers off; runmon records AC/clocks/cgroup throttling. Build/benchmark and GPU locks serialize heavy work.

Before cleanup, generate per-iteration Markdown/JSON and compare native NAT.1, prior GPU G.1, and same-session A1. Apply the existing I95 native floor-based gates: class agreement >=97.3%, main occupancy within 0.005, same main resolution, main map rel-RMS <=0.011. Minor classes are reported, not gated. This is classification, so there is no gold-standard half-map FSC overlay. Old CPU/native systematic minor-class differences remain outside this slice.

Completed arms (remaining arms are still running):

| arm | admission | threads | wall s | vs native agreement | main-class rel-RMS vs native | native gates |
|---|---|---:|---:|---:|---:|---|
| A1 | off | 8 | 247.6 | 97.43% | 5.607e-3 | PASS |
| B1 | on | 8 | 192.2 | 97.43% | 5.607e-3 | PASS |
| B2 | on | 8 | 190.5 | 97.43% | 5.607e-3 | PASS |
| A2 | off | 8 | 248.7 | 97.43% | 5.607e-3 | PASS |

The completed j8 bracket gives **248.15 → 191.35 s, −56.80 s (−22.89%), 1.297×**. This is a same-binary code-only comparison, not the earlier semaphore flag probe. Median GPU clocks are 2145 MHz in B1/B2/A2 vs 2160 MHz in A1; AC online throughout, measured cgroup throttling <=0.10 s per arm. Candidate final classes match A1 for all 6,000 particles in both repeats; main-map rel-RMS 1.413e-7/2.913e-7. A2 vs A1 agrees 99.98%, main-map rel-RMS 1.078e-6. Results are well outside repeat spread; thread sweep and integration are still pending.

B1 vs A1: **6000/6000 identical final classes**, identical occupancies and resolutions; main map rel-RMS 1.413e-7, minor maps 4.362e-5/1.461e-4/1.469e-5. Candidate B1's own update wall is 184.4 s (per-iteration table). B1 intermediates removed after scoring.

A1 vs prior GPU G.1: 99.98% class agreement, main-map rel-RMS 8.000e-7. Per-iteration report is `runs/I95/projector-full/A1/iterations.md` (JSON alongside). Non-final intermediates already removed; only A1's final maps/data/model are retained temporarily as inputs to the remaining same-session comparisons.

No full campaign performance or quality verdict yet. No integration or release decision.
