# Handoff — from ~5× to 10× (fresh session, 2026-12-04)

**Update 2026-12-04 (X10 audit):** the plan to 10× is now [[02-Roadmap#Path to 10× — X10 audit (2026-12-04)]], evidence in [[EXP-X10-PROFILE]]. New or reopened issues: [[H7]] (foundation), [[I49]], [[H8]], [[A9]], [[H9]], [[I38]]. Open question 2 below is answered there (BG loop is round-trip-bound, ≈ 36% of wall is outside the loop).

**Roadmap completion pass (user request 2026-12-10: "complete all the issues in the roadmap"). Finished 2026-12-10 03:20.**
- **Accepted (closed):** I66, I77, I67, I78, I88, I86 (slice 6 in `opt/int19`), I72 G1, I91, I61, I65, I70.
- **Rejected:** I75, I90.
- **Parked on measured stops:** I73, I69, I74, I76, I84, I68 (≤ 2% of L3), I80 (local), I89 (needs a scientific decision).
- **Candidate `opt/int20`** @ `51eaff78` (build `builds/INT20`, worktree `src/wt/INT20`): L3-MBRIB v3 763.8 s, 2.25×, gates pass ([[EXP-INT20-MB]]).
- **Open only on user input:**
  - [[I81]], [[I83]], [[I87]] need the P100/Haswell cluster. Re-evaluate [[I72]] G2 there.
  - [[I80]] needs the cluster job files.
  - [[I89]] needs the per-body sampling decision.
- **Beta-gal 10× lane: met on the candidate (2026-12-10, afternoon).** [[I92]] and [[I93]] closed (accept). **`opt/int22` @ `b1607906`** (build `builds/I93e`, worktree `src/wt/I93`) = `opt/int21` @ `2b4b8126` (= `opt/int20` + v13) + I93 S1/S2/S4/V1. FIX-BG-L3 59.5 s twice, **10.10×**, strict FSC; same session −2.8% vs `opt/int21`, −4.6% vs v13. L3-MBRIB v3 776.5 s, per-body gates pass ([[EXP-I93-QUAL]]).
  - **Superseded the same evening by `opt/int23` @ `ad90b6dc`** (build `builds/I93g`; branch `wp/I93` HEAD `96b98b54` has the same tree): `opt/int22` + P1-coarse/P1-wavg active-pixel lists (with the list-publication fix) + V1b. FIX-BG-L3 57.8 / 57.6 s, **10.42×**, strict FSC; same-session native (upstream master, RELION 5.1.1) 606.2 s ([[EXP-I93-EXT]]). Opt-outs: `RELION_I93_D2CACT=0`, `RELION_I93_WAVGACT=0`, `RELION_I93_FAUXPACK=0`.
  - **`opt/int24` @ `80eba324`** (build `builds/I93i`) = `opt/int23` + the I93-S1 FFTW cleanup fix ([[EXP-I95-PROBE]]). Every CPU-path run crashed without it; beta-gal L3 strict PASS. This is the current candidate.
  - New issues: [[I94]] (FSC / phase randomisation) and [[I95]] (GPU classification without alignment, fixture `fixtures/RIBCLS.sh`).
  - **I95 projector slice complete (2026-12-11):** `wp/I95-projector` @ `844ae2e7`, worktree `src/wt/I95`, build `I95proj`. Capacity-aware admission fixes transient-memory CPU FFT fallback. Same-binary j8 off 247.6/248.7 → on 192.2/190.5 s (−22.89%, 1.297×); candidate final classes identical to control, native gates PASS. j12/j16 not faster. BG strict FSC and L2-MBSMOKE PASS; reports/cleanup in [[EXP-I95-PROJECTOR]]. **Subsequently shipped in v16** (`8f018c20`), merged with v15 and qualified from the standard source archive: installed default classification 190.6 s/native gates PASS, BG strict FSC/L2-MBSMOKE and rollback tests PASS ([[EXP-I95-V16-RELEASE]]). No opt-in needed for supported `--skip_align --gpu`; CPU opt-out remains. I95 remains active for batching and CPU/native minor-class diagnosis. User transferred sole testbed ownership to the session continuing I95 (see `testbed/OWNER.md`).
  - Both candidates are based on v13, not on the CPU-polishing release v14 (`40481766`); merging v14 is part of the release step.
- **CPU MPI reference lane (2026-12-14): [[I99]] and [[I100]] closed (accept).** [[I99]] shipped in [[06-Releases#v18 — relion-opt-v18|v18]] @ `dccc9bdd`: leader-only `Transforming references ...` + MPI broadcast, −35.3% transform-phase whole-node peak on small fixtures ([[EXP-I99-REF-BCAST]]). That still left one 25.96 GiB projector pair per rank on a 600 px box, so production CTF refine hit the cgroup at 5 and even 2 ranks/node; [[I100]] shipped in [[06-Releases#v19 — relion-opt-v19|v19]] @ `2ebac63d`: rank 0 builds the volumes into a cache file that every rank maps read-only, one copy per node ([[EXP-I100-NODE-SHARE]]). `RELION_I99_REF_BCAST=0` and `RELION_I100_NODE_SHARE=0` restore the earlier paths. Memory/robustness only, no 10× or wall-time credit.

**Start here:** baseline, decision rules and gates live in [[00-Index]] (the project index; there is no `01-Index`), [[POL-GATES]], [[POL-INTEGRATION]], [[05-Test-Environment]]. This note holds only what is hard to recover from the vault.

**Load skills:** `relion-cuda-workflows` (testbed procedures, locks, disk rules, pitfalls; its `references/` hold benchmarking, kernel and auto-refine lessons), and `codebase-architecture-audit` for the planned re-audit. Use `systematic-debugging` for any parity or map-gap investigation.

## Where we are

- **Current release:** [[06-Releases#v19 — relion-opt-v19|`relion-opt-v19`]] @ `2ebac63d0ba3e9d72d57495727b8aa79461e6d78`; source `/workspace/projects/relion-opt-releases/relion-opt-v19.tar.gz`. v18 plus the qualified [[I100]] per-node read-only projector sharing for MPI CTF refine / Bayesian polishing; exact parity, CPU/CUDA archive builds and dispatch/Ada-regression/memory/reproduction gates PASS ([[EXP-I100-NODE-SHARE]]). Memory/robustness fix, no speedup claim.

- **Earlier release:** [[06-Releases#v11 — relion-opt-v11|`relion-opt-v11`]] @ `3701edcc`: standard CMake source distribution, the qualified [[H15]] worker-stream lifetime fix, and [[C1]] GPU build profiles. Pascal defaults to non-GEMM; experimental FP32 coarse batching is `-DPASCAL_FP32_GEMM=ON`. Default candidate quality matched on Ada, with no new speedup credited ([[EXP-V11-RELEASE]]). Native Pascal verification is offline.

- **v10 performance reference:** [[06-Releases#v10 — relion-opt-v10|`relion-opt-v10`]] tags `opt/int13` @ `3b5f1654`, tree-identical to `builds/H7FineDefault` @ `bca0d490` ([[EXP-H7-FINE-DEFAULT]]). BG n3/j8 **64.2 s twice, 9.36×**, strict FSC pass; neutral against the same-session `opt/int12` 63.9/64.0 s. Full [[EXP-H7-INT13-TRPV5|TRPV5]] and [[EXP-H7-INT13-RIB|RIB]] transfer passed strict FSC. [[H7]] and [[I49]] are closed for the shipped scope; host retention was not merged ([[EXP-I49-WARM-REF]]).

- **Outside the release:** [[I07]] accepted the calibrated Ada same-call posterior harness ([[EXP-I07-M0-ADA]]); [[I50]] closed the global coarse margin comparison with W = 30 retained ([[EXP-I50-SAME-CALL-MARGIN]]). W = 16 passed the offline holdout but was not promoted. No release or measured speedup changes.

- **Previous head `opt/int12`** @ `3b93b77b` (`builds/H14c`) qualified the reservation-order fix and passed full TRPV5 quality transfer ([[EXP-H14-RESERVE]], [[EXP-H6-INT12-TRANSFER]]). The profiler-only deferred-free crash recurred on that head ([[EXP-INT12-TRACE-RECHECK]]). The packed-only/global-only FD3 trial stays out.

- **Update 2026-12-05 (night, round 6):** integration candidate **`opt/int11` @ `442e4d98`** (worktree `src/wt/H14` on `wp/H14`, stacked on `wp/H13`; A/B build `testbed/builds/H14a` @ `84125f47`) = `opt/int10` + [[H13]] work packages H13-S1..S4, H14-S1, H14-S2. FIX-BG-L3 **66.1-66.4 s at --j 8 (9.07x)**, j12 67.3 s, j16 70.4 s ([[EXP-H13]], [[EXP-H14]]).

- **Update 2026-12-05 (late night):** integration candidate **`opt/int10` @ `52845764`** (build `testbed/builds/H7S10`, worktree `src/wt/H7S10` on `wp/H7-s10`) = `opt/int9` (`4c5b31a9`: [[H8]]-S3 32 MB per-thread device reservation, [[H11]]-S1 sleeping leader) + [[H7]]-S10 (device-resident particle transforms and CTF, `RELION_H7_S10=0` opts out, `=2` bitwise check). FIX-BG-L3 **74.6 s at `--j 8`, 74.4 s at `--j 12` (8.08x)** ([[EXP-H7-S10]], [[EXP-H8-S3]]). Builds kept: `A9` (head v9), `H7S10` (candidate), `A2`, `baseline-bench`.

- **Update 2026-12-05 (night):** integration candidate **`opt/int8` @ `b292aa22`** (build `testbed/builds/INT8`) = `opt/int7` + [[H8]]-S2 (per-thread stream-ordered allocator cache, `RELION_H8_TCACHE=0` opts out). FIX-BG-L3 **78.8 s at `--j 8` (7.6×)**, −11.3% vs `opt/int7` ([[EXP-H8-S2]]). The `--j` scaling limiter was the allocator mutex; the remaining limits above j8 are the per-thread GPU reservation (A2 matrix admission) and the CPU quota. Builds kept: `A9` (head v9), `INT8` (candidate), `A2`, `baseline-bench`.

- **Update 2026-12-05 (evening):** integration candidate **`opt/int7` @ `0f34758f`** (build `testbed/builds/INT7`) = `opt/int6` + [[H7]]-S7 slices a/b + [[H10]] GPU turns in local-search iterations + per-thread cuFFT plan cache + [[A2]] workspace admission fix. FIX-BG-L3 **87.1 s at `--j 8` (6.9×)**, −4.5% vs `opt/int6` ([[EXP-H10-S1]]). [[H7]]-S8 lockstep groups stopped ([[EXP-H7-S8]]). Next: device-resident particle images ([[02-Roadmap]] round 3). Builds kept: `A9` (head v9), `INT7` (candidate), `A2`, `baseline-bench`.

- Head `opt/int5` @ `3aa22d60` = `relion-opt-v9` (head build `testbed/builds/A9`; worktree `src/wt/INT5`) = v8 + [[A9]] (CC first iteration through the A2 GEMMs). FIX-TRPV5-50K full run 1514.6 s (v7 1702 s), gates pass. v8 = `opt/int4` @ `d297a0b1` (build `INT4` removed, rebuild from the tag). See [[06-Releases]]. [[A8]] closed (rescoring stays, [[EXP-A8-RESCORE]]). TRPV5 replay trunk with it000/it001 checkpoints: `runs/A8/trpv5/trunk`.
- Integration candidate `opt/int6` @ `342ae688` = v9 + [[I49]] S0–S4 + [[I59]]-S1, all default on (build `testbed/builds/I59`, worktree `src/wt/INT6`). I49 covers GPU reconstruct, solvent-mask cache, lean device reference build, device symmetrisation, async per-iteration map writer with recycled images, narrowed reference-build semaphore and symmetry-seam precompute. I59 overlaps the accuracy estimate with the particle loop when the sampling update does not need it, and parallelises the sigma2 initialisation (both bitwise). FIX-BG-L3 gains: −13.1% ([[EXP-I49-S1]]), −5.4% ([[EXP-I49-S2]]), −2.9% ([[EXP-I49-S4]]), −2.0% ([[EXP-I59-S1]]), reaching ≈ 100 s (6.0× vs 601 s). Particle loop ≈ 79.5 s on rank 1: it1 2.0, it2 12.7, it3–20 58.6, final 6.2 s. [[H7]]-S3a (one sync per image in image preparation) was **slower** (+3.5%, [[EXP-H7-S3A]]): partial sync trimming is falsified twice, so H7 counts only as the full batched redesign. Next exact serial items ([[I49]]): device reference handoff into the projector textures, `PPref` kept allocated across iterations, and an ordered-gather `getDownsampledAverage`.
- Pinned BG L3 baseline 601 s (v1 note). v7 BG L3 ≈ 133 s → **≈4.5×**. 10× means BG L3 ≈ 60 s with the same gates.
- v7 on the broad-posterior fixture [[FIX-TRPV5-50K]]: 1981.8 s (v6) → 1702/1707 s; order-6 E-step 161 → 110 s; final joined iteration 309 → 234 s ([[EXP-H6-BP8]]).

## Measured bottlenecks on the current revision

| Where | What dominates | Evidence |
|---|---|---|
| TRPV5 order-6 local iteration (box 192, pmax 0.10, ~21 sig samples) | GPU-bound: one follower's kernels+copies busy 52.5 of 119 s, two followers share one GPU (~88% busy). Kernel time: BP8 back-projection 52%, fine diff2 18%, wavg 10%, local coarse 7% | `testbed/runs/BP8/busy.out`, `runs/BP8/p3/`, [[EXP-H6-BP8]] |
| BP8 kernel (captured particle `runs/BP8/bp.dump`) | 1.19 ms; L1/TEX 83%, L2 65%, issue 23%, occupancy 28% (128 regs, register-limited); 16.2M L2 reduction sectors | `runs/BP8/bp9a.out` |
| Fine diff2 (`cuda_kernel_diff2_fine_pre`) | 96–120 blocks per launch = one block per job, < 1 wave on 22 SMs; IPC 1.75–2.2; L1/TEX 61–68% from projection gathers (manual trilinear, `PROJECTOR_NO_TEXTURES`) | `runs/TRPV5P/prof/ncu-d2fp/details.csv` |
| BG / RIB global phase | A2 batched coarse GEMM with A0 TF32 + exact rescoring; RIB order-2 updates are host-bound on this laptop CPU | [[A2]], [[A0]], [[H4]] |
| Iteration 1 under `--firstiter_cc` | ~3.5× slower than iteration 2: the A2 driver rejects CC (`blockEligible`) | [[A9]] |

Stage timers (`RELION_STAGE_TIMERS=1`) overstate host cost: CPU time includes threads spinning on stream syncs. Decide by GPU busy union (nsys sqlite) and same-binary A/B wall, not by timer CPU columns or CUPTI kernel sums (concurrent streams stretch kernel durations).

## Consequential failed or rejected ideas (and why)

- **TF32 / GEMM beyond the global coarse pass.** Local searches use `PRIOR_ROTTILT_PSI`, so each particle has its own orientation set and no shared matrix (`a2_batch_driver.cuh` `blockEligible`). The fine pass scores exactly the near-best candidates, so an exact rescoring window would cover almost every entry. The user dropped local-coarse TF32 (coarse is only 7%). Dense GEMM for back-projection fails because only ~10% of (orientation, translation) pairs are significant.
- **Block-shared voxel hash for back-projection (BP9, `wp/BP8` history `580645f5`).** Cut global reductions 43× (16.2M → 0.37M) yet ran 2.3× slower: shared-memory float `atomicAdd` compiles to an `ATOMS.CAS` loop on sm_89 (768 sites). Per-thread private shared-memory voxel cache (BP10) also lost (occupancy). The offline atomic model `runs/BP8/sim_atomics.py` predicts reduction counts within 1% of ncu. Use it before writing any scatter kernel.
- **Reuse fine-pass projections in wavg (PC1, `wp/PC1` @ `c878a506`).** Bitwise exact (0 mismatches in check mode) but no gain: 113.3 vs 112.4 s order-6, 239.0 vs 239.5 s final. Writing the cache costs what wavg saves.
- **Orientation-looped wavg (WV1)** and **register fine sums**: no gain (branch history `653a7fd1`, `baf94b69`).
- **Earlier rounds:** pinned staging of pageable copies and a pixel-tiled fine diff2 gave no wall gain on the RIB final iteration ([[H4]]). `--j 8` was slower than j4 until MPI affinity was widened (BB6, Open MPI binds each rank to one core). D4 (search depth from particle histories) closed no-go ([[D4]]); D5 retained fractions parked ([[D5]]). Schedule shortcuts in the global phase raise the wrong-region fraction; see the skill's schedule section before proposing any.

## Precision and reconstruction-quality sensitivities

- **Map comparisons amplify kernel rounding unevenly.** BP8 vs the v6 tiled kernel differs per call by only 1–8× the float floor, yet RE2 iteration maps differ 1.05e-4 (floor 1e-6) and TRPV5 maps 2.3e-3. Replaying all 1000 RE2 calls into summed volumes against a double-precision host reference (`src/wt/BP8/tests/bp8_accum.cu`) showed the **old tiled kernel** carries the error (real part 1.98e-4 vs BP8 3.6e-5): one atomic per contribution into large sums loses precision. Use this harness before attributing any map gap to a new kernel. For multi-body ([[EXP-I64-BP-EXACT]]), use `runs/I64/bp8_dacc.cu`, which compares against an exact (double) accumulation of the same float contributions. The host double reference above does not reproduce multi-body calls, and the identical-launch floor understates the atomic kernels' error about 100×.
- **Same-seed repeats are lockstep copies**, so their FSC/pose "floor" is a copy floor, not an ambiguity floor ([[D4]], skill schedule section).
- **Keep the A0 rescoring window** (W = 30, [[A0]]). Broad posteriors can overflow the list and trigger the FP32 fallback. Removing rescoring failed the significant-set gate in [[A8]] and [[EXP-I50-SAME-CALL-MARGIN|the same-call M2 holdout]].
- **Fixture fragility.** TRPV5 needs `--solvent_mask --solvent_correct_fsc` (otherwise stalls ~8 Å). The CaM position stays random (local searches never score the C4 alternatives). One corrupt particle (~1e32 pixels) aborts iteration 2; `build_subset.py` now drops |pixel| ≥ 1e6. PfCRT (EMPIAR-10330) is a documented negative fixture ([[FIX-PFCRT-17K]]).
- **Gates are one-sided** (finer always passes; coarser ≤ +0.10 Å at 0.143 and 0.5) and need ≥3 alternating pairs for a performance claim ([[POL-GATES]]). The v7 evidence has 2 pairs on BG L3 and 2 TRPV5 runs vs 1 baseline.

## Open questions most likely to change direction

1. **Is 10× reachable with kernel work alone?** At v7 the order-6 iteration is ~88% GPU-busy and BP8 is near an L1/TEX limit. A 2× needs a different decomposition (e.g. reconstruct by gather on a voxel-owned grid per particle batch, accumulate per-particle 2D slices and insert in batches, or FP32-exact tensor-core gridding), or less work per iteration (schedule/search changes, which carry the quality risks above).
2. **What fraction of BG L3 wall is still host or launch overhead** on v7? The BG profile ([[EXP-P1]], `runs/HEADPROF/summary.md`) predates H4 and H6; re-profile before choosing.
3. **Batch the `--firstiter_cc` iteration** ([[A9]]): a cheap, contained gain on every refinement started that way.
4. **Can a shorter A0 window avoid overflows without changing decisions?** No-rescore is rejected. W = 16 passed the offline G3/RE2 holdout ([[I50]]) but would need wider transfer or a prior-aware bound before a timing or promotion decision.
5. **Multi-GPU and older GPUs** are untested: only sm_89 / 8 GB / one GPU ([[C1]] for Pascal/Turing).

## Testbed essentials (not obvious from code)

- Paths: testbed `/opt/relion-opt-tools/testbed` (worktrees `src/wt/*`, builds `builds/*`, runs `runs/*`); vault `/workspace/projects/RELION-opt/RELION-CUDA-Development` (run `tools/check_vault.py --testbed /opt/relion-opt-tools/testbed` before every commit).
- Every GPU run and build takes `/tmp/relion-opt-build-or-bench.lock` and `gpu_lock.sh`; timed runs only on AC power (laptop host); compare walls only within one session.
- Replays: `runs/TRPV5P/replay.sh OUT BUILD plain|timers|nsys [ENV..]` (`FINAL=0 CKPT=17` order-6, `FINAL=1 CKPT=18` final). Trunk `runs/EMPIAR-10256/baseline-50k-r1` keeps checkpoints it015–it018: do not delete.
- Kernel capture/replay: `RELION_BP8_DUMP=<file>` (+ `_AT`, `_N`, `_STEP`), `tests/bp8_replay.cu`, `tests/bp8_accum.cu`; ncu sampling of a live iteration: `runs/TRPV5P/ncu1.sh` (`BUILD`, `NCU_K`, `NCU_N`).
- Disk rule: every script ends with `tools/clean_run.sh` or an explicit map cleanup; keep only head, candidate, `builds/A2`, `builds/baseline-bench`.
- Division of labour (user rule): the lead does architecture and CUDA itself; the `fast` subagent only runs single scripts or parses logs.
