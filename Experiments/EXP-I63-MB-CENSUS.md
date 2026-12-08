---
type: "experiment"
id: "EXP-I63-MB-CENSUS"
title: "I63: multi-body stage and dispatch census on the three-body ribosome fixture"
issues: ["[[I63]]"]
kind: "profile"
test_layer: "L3"
fixture_id: "FIX-RIB-MB6K"
policy_id: null
execution_state: "complete"
quality_verdict: "not-scored; census-on and traced outputs at the same-binary repeat floor"
performance_verdict: "not-scored; attribution only, no speedup claimed"
provenance: "measured"
source_shas: ["5897ed9d0039444a38ad37890d32153539950e64", "cf35ff987e9ddd537eb0cc58d423c4e78ea3d0f5"]
artifact_paths: ["runs/I63/census.py", "runs/I63/build.sh", "runs/I63/report.py", "runs/I63/summary.py", "runs/I63/trace_census.py", "runs/I63/compare_outputs.py", "runs/I63/memmon.py", "runs/I63/census-r1/checkpoints.sha256", "runs/I63/census-r1/report.md", "runs/I63/census-r1/report.json", "runs/I63/census-r1/summary.md", "runs/I63/census-r1/summary.json", "runs/I63/census-r1/I63Census.executables.sha256", "runs/I63/census-r1/V11-Ada.executables.sha256", "runs/I63/census-r1/J14_compare_P_C.json", "runs/I63/census-r1/J14_compare_C_T.json", "runs/I63/probes/cufft_plan.cu", "runs/I63/probes/jit_cache_probe.txt"]
---

# Multi-body stage and dispatch census (v11, FIX-RIB-MB6K)

## Plan and receipts

[[FIX-RIB-MB6K]] at n3/j2, one GPU, no MPS, using the native argv of [[EXP-I62-BASELINE-288]]. Each point is a one-update replay (`--continue` from native-a checkpoint `run_itNNN_optimiser.star`, `--auto_iter_max` = target); J14 adds `RELION_TEST_REPLAY_FINAL=1`. 40 checkpoint files were verified against `checkpoints.sha256` before the campaign. Arms per point, run in sequence under the bench lock and `gpu_lock.sh`:

- **P**: native `builds/V11-Ada` (`5897ed9d`).
- **C**: `wp/I63-mb-census` @ `cf35ff98` (= v11 + opt-in census, `RELION_I63_CENSUS=1`). Per (rank, iteration, body, optics group) it records stage wall/CPU/calls, counters, serial phases and notes. Instrumentation only reads state.
- **T**: the C build with `RELION_NVTX_STAGES=1` under `nsys -t cuda,nvtx` on both followers. Trace walls are not results.

Host state: AC online in every sample, EPP performance, 16-CPU quota, 24 GiB cgroup, RTX 2000 Ada 8 GB (driver 595.99.02). Load average was 8–11 at campaign start (other host load). Update wall comes from each run's own STAR mtimes. Worker times below are **thread-summed seconds inside timed stages (2 workers), not wall**; leaf stages cover 99.4–99.9% of the per-particle total. Fixed bodies are counted as skipped work (`part_body_fixed_skip`, `mstep_body_fixed_skip`) and reconciled with the active set below.

## Replay points

| point | checkpoint | active bodies | HEALPix order | image size | P update s | C update s | T update s |
|---|---|---:|---:|---:|---:|---:|---:|
| U1 | it000 | 3 | 4 | 136 | 100.9 | 97.1 | 101.7 |
| U7 | it006 | 2 (head fixed) | 5 | 212 | 93.6 | 86.8 | 87.3 |
| U12 | it011 | 1 (LSU only) | 7 | 218 | 181.3 | 199.6 | 173.1 |
| J14 | it013 | 3 (joined, Nyquist) | 7 | 288 | 963.2 | 971.1 | – |

The C/P ratio was 0.93–1.10, within this session's spread; census overhead is not resolved below that. J14 is the dominant update: 1,042 s of native-a's 2,535 s trajectory. Native-a per-update walls were 79–105 s (updates 1–8), 146–149 s (9–10), 218–233 s (11–12) and 8.7 s (13, all fixed).

## Critical path (C arm, seconds)

| point | iterate | expectation | follower set-up | first loop (rank 2) | rank-1 H10 wait | second loop (rank 1) | leader solvent FSC | maximization |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| U1 | 97.9 | 75.5 | 6.0 | 33.4 | 33.4 | 35.0 | 16.8 | 1.4 |
| U7 | 87.4 | 72.5 | 5.8 | 30.8 | 30.9 | 33.1 | 11.1 | 1.1 |
| U12 | 200.5 | 191.6 | 5.8 | 82.2 | 82.2 | 101.1 | 5.4 | 0.6 |
| J14 | 972.2 | 939.5 | 5.8 | 450.3 | 450.4 | 478.7 | 18.0 | 6.0 |

- **H10:** turns are on in every iteration (`h10_turns_this_iter=1`), descending rank order, so the two particle loops are fully serialized at every point.
- **Leader FSC:** the per-body solvent-corrected FSC runs on the leader while all ranks wait: 5.4–6.0 s per active body, of which `getFSC` 2.6–3.0 s, `randomizePhasesBeyond` 2.2–2.5 s and reads 0.4 s.
- **Follower set-up:** host body-mask × reference + `selfTranslate` takes 3.9–4.9 s, `computeFourierTransformMap` 0.9–1.5 s, and projector upload 0.13 s (U1) to 1.25 s (J14).
- **Accuracy estimate:** `calculateExpectedAngularErrors` runs synchronously on all ranks (I59 `defer=0`): 0.9 s (U1), 1.9 s (U7), 1.6 s (U12), 2.7 s (J14).
- **Slowest rank:** follower 1 was slower at every point (+5% to +23% loop). Its per-call prior scan was up to 25% slower on the same direction grid; core placement was not recorded.

## Follower worker time by stage group (thread-summed s, share of per-particle total)

| point | follower | loop wall | worker total | priors | other-body subtraction | image read/prep/FFT | CTF + aberration | coarse | fine | weighted sums + BP |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| U1 | 1 | 35.0 | 67.1 | 8.6 (13%) | 23.1 (34%) | 6.5 (10%) | 0.3 (0%) | 5.3 (8%) | 7.2 (11%) | 16.0 (24%) |
| U1 | 2 | 33.4 | 63.8 | 8.2 (13%) | 22.3 (35%) | 6.1 (10%) | 0.3 (0%) | 5.0 (8%) | 6.9 (11%) | 15.0 (23%) |
| U7 | 1 | 33.1 | 62.9 | 19.6 (31%) | 27.7 (44%) | 3.4 (5%) | 0.4 (1%) | 5.4 (9%) | 3.7 (6%) | 2.8 (4%) |
| U7 | 2 | 30.8 | 59.6 | 18.8 (31%) | 25.3 (42%) | 3.3 (6%) | 0.4 (1%) | 5.5 (9%) | 3.6 (6%) | 2.8 (5%) |
| U12 | 1 | 101.1 | 195.2 | 170.2 (87%) | 15.6 (8%) | 3.3 (2%) | 0.4 (0%) | 2.4 (1%) | 1.5 (1%) | 1.8 (1%) |
| U12 | 2 | 82.2 | 160.0 | 136.4 (85%) | 14.6 (9%) | 3.1 (2%) | 0.3 (0%) | 2.4 (1%) | 1.4 (1%) | 1.8 (1%) |
| J14 | 1 | 478.7 | 930.3 | 429.2 (46%) | 77.5 (8%) | 86.9 (9%) | 1.7 (0%) | 23.1 (2%) | 86.4 (9%) | 225.5 (24%) |
| J14 | 2 | 450.3 | 877.4 | 366.5 (42%) | 69.3 (8%) | 96.9 (11%) | 1.6 (0%) | 23.5 (3%) | 89.3 (10%) | 230.2 (26%) |

Breakdowns by individual stage and body, and both followers' counters, are in `report.md`.

- **Subtraction:** the mask iFFT/mask/FFT pair is the largest subtraction stage at U1 (13.4 of 23.1 s); other-body projection is largest at U7 and J14.
- **J14 weighted sums and fine weights:** the SSU-head body (broad posterior: 8.0 M fine orientations against 0.23 M for the LSU) accounts for 192 of 220 s of the wavg + BP stage and 64 of 78 s of fine weights (follower 1).

## Native-path engagement (C-arm counters, both followers)

| path | state on this fixture | evidence / reason |
|---|---|---|
| H2 / BB1 prior fast path | **missed** in every body pass | Multi-body passes `sigma_tilt_from_ninety` = body σ = 10° > 0 (`src/healpix_sampling.cpp:786`), so the stock scan runs. It scans 3,072 / 12,288 / 196,608 directions per call at orders 4 / 5 / 7 to keep about 28–31. Owner [[I66]]. |
| BB3 sparse pdf rows | engaged | Touched rows ≤ 0.21% of dense. |
| H7-S10 device transforms/CTF | off in every body pass | Gated to `nr_bodies == 1`. Owner [[I68]]. |
| H10 GPU turns | on, every iteration | Serializes the loops (see above). New [[I77]]. |
| H11 leader sleep | on | 302 job receives per update; 0.44 M (U1) to 6.0 M (J14) sleeps; leader CPU 57 s of 974 s at J14. |
| H13 host threads | 2 (= `--j`) | — |
| H14 image cache / shell sums | cache inactive, shell sums on | No `--preread_images` (`active=0 preread=0`). Image read is ≤ 0.9 s per follower per update. [[I69]] |
| FD1 shifts, FD3, fine barrier elision | engaged in every body pass | — |
| BB7/BP8 back-projection | 100% of BP calls | 0 original-kernel calls. [[I64]] |
| A2 batched coarse | not engaged | `particles_singleton_v3=3000`, 0 GEMM calls (local priors). [[I74]] |
| I49 reconstruction | GPU chain served every call | 4 calls per active body per update (5 at J14); no fallback. I62 differs: see below and [[I79]]. |
| I49 symmetry / mask cache | not reached | C1 (`SL.SymsNo() > 0` false, `src/backprojector.cpp:2443–2446`). For `nr_bodies > 1`, `solventFlatten` returns before the cache. |
| I59 accuracy | reuse on, estimate not deferred | `i59 defer=0`, so the estimate is on the critical path. [[I76]] |
| Subtraction reuse | 0 exact repeats | All six target/source pairs have overlap variants (`norm_body_mask_overlap=0`, 9 PPref entries). Same-source same-pose requests hit another variant (6,000 per later target). [[I73]] |

## Memory, projector bytes and GPU occupancy

| point | rank 0 host VmHWM MiB | rank 1 host / GPU MiB | rank 2 host / GPU MiB | device used peak MiB | cgroup peak MiB | follower pool MiB |
|---|---:|---:|---:|---:|---:|---:|
| U1 | 3490 | 3655 / 2922 | 3655 / 2922 | 5869 | 13616 | 2530 |
| U7 | 3498 | 4013 / 2922 | 4016 / 3012 | 5959 | 17942 | 1854 |
| U12 | 3539 | 4237 / 2922 | 4271 / 2956 | 5903 | 18213 | 1818 |
| J14 | 3538 | 6192 / 2922 | 5670 / 3138 | 6085 | 19165 | 631 |

P-arm memmon (cgroup peak includes page cache).

- **Projector uploads per follower:** U1 65 MB of body maps plus 130 MB of overlap variants; U12 260 + 520 MB (fixed bodies and unused variants included); J14 593 + 1,187 MB. The variants are read only by the host subtraction, which uses the host copies. They took 67% of projector bytes and coincide with the follower pool falling to 631 MiB at J14. [[I75]]
- **GPU occupancy:** the T-arm kernel+copy union during one follower's loop was 45–47% (U1; BP 9.7 s of 17 s), 23–24% (U7), 5% (U12) and 56–58% (J14; 280 s, of which 88% is the head body's BP 139 s, `wavg` 67 s and fine diff2 64 s).

## Output checks

Two pose/map pairs bound the census's effect on outputs:

- **P vs C:** at most 1 particle per body differs at U1/U7/U12, and 1/6/26 particles (LSU/SSU/head) at J14. Half-map relative RMS is ≤ 1.0e-3, except 6.4e-3 for one U7 half map.
- **C vs T (same binary, repeat floor):** 0–1 particles per body at U1/U7/U12 and 0/6/28 at J14. Map differences are of the same size, including the same U7 half map.

At U1 the U1-P replay also matches native-a it001 at the I62 repeat floor (≤ 1 particle). U7/U12/J14 replays reproduce native sampling, image size and fixed-body state, but not native poses: all particles of the active bodies differ, by ≤ 2.8° / 1.2 Å at U7, so each restart draws a different grid perturbation. They are cost replays, not lockstep copies.

## cuFFT failures in I62 (root cause)

[[EXP-I62-BASELINE-288]]'s runs logged `I49 cuFFT error 5` (`i49_recon.cu:314`, `cufftMakePlan3d` Z2D) for every I49 reconstruction: 123 per run, 4 per active body per update. Those reconstructions were served by the stock CPU path. The I62/I63 launchers export `CUDA_DISABLE_PTX_JIT=1`. With that flag and an empty compute cache, the plan fails for every N from 128 to 384; it succeeds once a JIT-enabled run has cached that size (`runs/I63/probes/jit_cache_probe.txt`). This campaign ran after such a probe had cached N = 288, logged no errors and served every reconstruction on the GPU. The I62 timing receipts therefore include CPU reconstructions; this census reflects the default GPU path. Owner [[I79]].

## Attribution and ordering

Measured shares only; no counter is converted into time saved. The ordering is in [[I63]].

- **Per-particle costs:** CPU subtraction is the largest cost at U1/U7 (34–44% of worker time) and 8–9% later. The stock prior scan is second at U7 (31%) and largest at U12 and J14 (85–87%, 42–46%). At J14, the head body's GPU weighted sums are second (24–26%).
- **Leader FSC and set-up:** the leader's per-body FSC is 17% of the U1 update. Follower set-up is about 6 s per update.
- **H10 serialization:** H10 serializes loops whose GPU is idle for 42–95% of each loop. Whether concurrency pays is unmeasured ([[I77]]).

## Limitations

- **Single runs:** each point is a single run in one session, with host load from outside the container. Replays from mid-trajectory checkpoints are not native lockstep copies.
- **Trace:** fair-share GPU attribution, not exclusive critical-path decomposition.
- **Core placement:** core placement and CPU affinity were not recorded (cause of the rank-1 slowdown is open).
- **Retained data:** campaign maps, nsys reports and SQLite exports were deleted after analysis (`deleted-maps.txt`, `deleted-nsys-rep.txt`). J14-P final maps, all STARs, logs, census TSVs and trace JSONs are kept. The census build was removed; rebuild with `runs/I63/build.sh cf35ff98`.
