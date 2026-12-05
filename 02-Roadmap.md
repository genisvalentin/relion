# Roadmap

This page owns priority and rationale, not a duplicate status board. Work package ownership, state and prerequisites are in the issue files. The view below is driven by `milestone`; `parent` groups a problem, and only `blocked_by` orders work. A prerequisite is cleared by its specified evidence, not mere closure.

Apply [[POL-INTEGRATION]] in review: do not park a proven local speedup solely because end-to-end timing is flat.

**D branch parked (user decision, 2026-11-28).** [[D0]] and [[D5]] are **closed-park**: [[D4]] closed NO-GO on every shortened or deepened global phase and on dropping the local prior (HA/RIB 0.5 crossing), and the D5 FM99 arm is kept **opt-in only** (`RELION_D5_FRAC_M`, `wp/D5-frac` @ `2948ee04`), not merged. Current work (2026-12-05) is **[[H7]], the local-search particle loop**; see *Round 2 status and decisions* below.

## Path to 10× — X10 audit (2026-12-04)

**Goal.** 10× against the pinned FIX-BG-L3 baseline (601 s, v1) means **≈ 60 s** with unchanged [[POL-GATES]] (one-sided 0.10 Å at both corrected masked FSC crossings). v7 measured 133 s in its qualification session and **139.4 s** (untraced, j4) in the X10 session, i.e. 4.3–4.5×. Like for like, about **57% of today's wall** must go. Evidence: [[EXP-X10-PROFILE]] (single-session diagnostic, v7 `a2456f26`). Planning model: `Experiments/assets/X10/cost_model.py`.

### Where the time goes today (FIX-BG-L3, 140.6 s timers run)

| Block | s | % | Critical-path limiter (measured) |
|---|---|---|---|
| Particle loop it3–20 | 64.4 | 46 | **host round trips, multiplied by two contexts on one GPU**: GPU busy 48%; ≈ 11 D2H syncs and 577 CUDA calls per particle; no gain beyond `--j 6`; the same submission pattern without real work loses 3.1× throughput when two processes share the GPU |
| Particle loop it2 (broad posterior) | 13.7 | 10 | GPU (80% busy): BP8, fine diff2 |
| Particle loop it1 (CC) + final iteration loop | 11.5 | 8 | mixed (58% / 67% busy) |
| M-step + E-step set-up/teardown + writes + final-iteration serial | 36.8 | 26 | single-threaded double-precision volume work at 256³ (FFT only 15%), page faults, I/O |
| Startup, angular-error estimate, sampling update, device set-up, other | 14.2 | 10 | host I/O and serial set-up (not addressed below) |

**After the next plausible gain** ([[H7]] at its moderate estimate), the work outside the particle loop is ≈ 47% of the remaining wall (51 of 109 s). After [[H7]] + [[I49]], the loop's GPU floor dominates (BP8 26%, fine diff2 20% of kernel time), followed by startup.

**Transfer fixtures.** On [[FIX-TRPV5-50K]] (1702 s), it1 (CC) is 177 s on a GPU saturated by the unbatched CC kernel. The global iterations are host-bound: order 2 at ≈ 34–41% two-follower GPU busy, and order 3 (481 s, the largest block) at 58% busy with fine diff2 27% of its kernel time. Orders 6 and final (583 s) are GPU-bound (≈ 88%). [[FIX-RIB-30K]] was not re-profiled on v7; its order-2 updates were host-bound on v6.

### Lessons from the first 5× that shape this plan

- **What paid:** removing work and host overhead on the measured critical path. Examples: host `-O3` ([[I54]], −21%), batched global scoring ([[A2]], RIB −25%), exact prior culling and per-particle host caches ([[H4]], RIB −23%), register-merged BP ([[H6]]/BP8, TRPV5 −14%).
- **What did not:** kernel tuning on host-bound phases ([[I38]] screen, [[A3-SINGLE]] slice 2, [[A5]]), precision cuts without a rescoring guard (K1b FP16 library: 0.1% of poses flipped), schedule shortcuts (D branch, parked by the user), more threads, MPS (setup), and pinned staging alone ([[I58]]: the waits are queue delay, not copy time).
- **Re-tested with a concrete reason:** [[T1]]'s bound excluded the M-step itself (bottleneck changed: now 27–32% of wall), hence [[I49]]. BP9 failed on sm_89 *float* shared atomics, while native int32 shared atomics are 2.06× faster (hardware assumption), hence [[H9]]. The packed float2 texture already exists and fetches 2.07× faster at equal precision, and fine scoring is now a GPU-bound share (bottleneck changed), hence [[I38]] reopened.

### Contenders (each with the cost it can remove, its cheapest falsifier and its gate)

| # | Contender | Cost it can remove (measured bound) | Cheapest experiment that could rule it out | Gate | Verdict |
|---|---|---|---|---|---|
| 1 | [[H7]] device-resident, batched particle pipeline | BG loop host path above the post-H7 GPU floor ≈ 54 s (89.6 s loop, 35.6 s floor); TRPV5 orders 2–3 after it1 (662 s); RIB order 2 | **H7-S1** statistics-readback deferral (≤ 1 day, bitwise): does loop wall drop ≥ 2%, or do waits just move? | L2 bitwise, L3-BG, [[POL-INTEGRATION]] | **Rank 1** (largest bucket; evidence: census + j-sweep) |
| 2 | [[I49]] GPU-resident M-step and reference build | BG 36.8 s addressable (M 16.7, set-up 5.9, teardown 3.9, writes 4.9, final serial 5.4) | **I49-S0** CUDA double-precision reconstruct chain on dumped BP volumes: ≤ 0.1 s and CPU-equal output? | L2 map FSC vs CPU path, L3-BG one-sided 0.10 Å | **Rank 2** (independent of H7; additive) |
| 3 | [[H8]] allocator polling and heap churn | ≈ 15% of on-CPU loop samples; 304 event polls per particle under the follower lock | two env-switch arms (bounded polling, no `malloc_trim`) × 2 BG runs | L2 bitwise, L3-BG | **Rank 3** (cheap; mostly overlaps H7) |
| 4 | [[A9]] batch the CC first iteration | TRPV5 −127 s bound (it1 177 → ≈ 50 s); BG ≤ 3 s; RIB ≈ 70 s (v6) | it2 with `RELION_A2_BATCH=0` vs default on TRPV5: < 1.5× ⇒ stop | L2 argmax identity, L3-BG + TRPV5 | **Rank 4** (transfer win; ≈ 0 on BG) |
| 5 | [[H9]] aggregate BP updates locally (int32 fixed-point tiles) | BP = 52% of TRPV5 GPU-bound kernel time, 26% on BG | replay BP9-int32 on `runs/BP8/bp.dump` + BG capture: < 1.25× or error > BP8 ⇒ reject | double-reference harness, L3 gates | **Rank 5** (TRPV5 −79 s moderate; BG mainly after H7) |
| 6 | [[I38]] pack the Fourier reference (float2, exact) | projection kernels 34–35% of kernel time | ncu fine/wavg on a TRPV5 order-6 replay: fine < 1.10× ⇒ stop | L2 bitwise, L3 | **Rank 6** (cheap, exact) |
| 6b | FP16 / block-scaled reference storage | ≤ 1.5× more fetch throughput than float2 (half2 microbenchmark) | offline score-error census on captured jobs (Δ nats, significant-set Jaccard, Δpmax) | M2 ([[I50]]), K1b precedent | **Deferred**, only if I38-S1 leaves fine fetch-bound |
| 7 | [[E0]]/[[E1]] cull candidates with a bound | fine diff2 20% / 18% of kernel time; wall only in GPU-bound phases: BG ≤ 2 s, TRPV5 ≲ 60 s | share of fine candidates excluded by a partial-shell bound at ≤ 1e-4 discarded mass on RE2/TRPV5 captures | M0/M1 ([[I07]]) | **Backlog** (blocked by I07; lowest value per effort) |
| 7b | CUDA graphs ([[I22]], [[G0]]) | submission overhead only; measured on a census-shaped pattern: per-segment graphs 1.2× under two contexts, one graph per particle + 1 readback 5.2× vs 3.0× for readback removal alone | done (`graphbench2`) | graph lifetime contract ([[I22]]) | **After H7-S3** (blocked_by [[H7]]); ≈ 1–2% of BG loop on today's pipeline |
| 7c | wavg+BP fusion ([[A6]] re-bound) | wavg ≤ 10% of TRPV5 order-6 kernel time (≲ 35 s); PC1 precedent: cache cost = saving | — | — | **Not reopened** |
| 7d | Compression of particle data / reference subspaces ([[B4]], [[B3]], [[B1]], [[B2]]) | closed 2026-12-02 (no capacity limit; rank/recall/support bounds); transfers become moot under H7 (data stays on the GPU) | — | — | **Unchanged** |
| 8 | Share projections across particles (local phases) | none at high order: expected multiplicity 0.10 (BG order 6), 0.27 (TRPV5 order 6) | — (model in [[EXP-X10-PROFILE]]; global phase already shared by [[A2]]) | — | **Dropped** ([[K3]] note) |

Overlap is accounted for in the model: H7 and H8 remove the same host allocations, so only half of H8 counts on top of H7. A9/H9/I38 shrink the GPU floor, and only half of their kernel saving shortens a host-bound phase. I49 acts on different buckets from all the others.

### Recommended order

1. **H7-S1 and I49-S0 in parallel** (cheapest experiments on the two largest buckets; separate files, no shared code).
2. **H8** step 1 (half a day, independent).
3. **I38-S1 falsifier and H9 replay** (half a day each; their decisive measurements are kernel ratios, which do not depend on H7).
4. **A9** step 1 (transfer fixtures).
5. Then H7-S2…S4 and I49-S1…S3 in sequence, each gated as in its issue.

### Combined projection (FIX-BG-L3; planning estimate, not a result)

| Portfolio (cumulative) | conservative | moderate | optimistic |
|---|---|---|---|
| today (X10 timers run) | 140.6 s (4.3×) | | |
| + [[H7]] | 127.1 s (4.7×) | 109.2 s (5.5×) | 89.0 s (6.8×) |
| + [[H8]] | 126.4 s | 107.8 s | 87.9 s |
| + [[I49]] | 114.8 s (5.2×) | 83.9 s (7.2×) | 57.5 s (10.4×) |
| + [[A9]] + [[H9]] + [[I38]] | **114.8 s (5.2×)** | **81.4 s (7.4×)** | **51.9 s (11.6×)** |

**FIX-TRPV5-50K (1702 s), same model:** full portfolio 1459 / 1002 / 655 s (−14% / −41% / −62%). H7+H8 carry −30% at the moderate estimate (host-bound orders 2–3), and the kernel-side items A9+H9+I38 −11% (A9 86 s, H9 79 s, I38 28 s at moderate). On this fixture the portfolio reaches ≈ 1.7× at the moderate estimate.

**Coverage of the required −80.5 s:** 32% (conservative), **74% (moderate)**, 110% (optimistic). At the moderate estimate, **≈ 21 s (≈ 1.35×) remain**. Of the 81 s left, 39 s is still the loop it3–20, plus 8 s in it2 and 7 s of startup.

**Where the evidence falls short.**

- H7's host-path reduction r (0.15 / 0.35 / 0.60) is an assumption. The census shows the waits exist, not that removing them shortens the loop.
- The GPU floor assumes copies are 25% of the busy union in every phase (whole-run average).
- I49's factors assume a GPU chain ~10× faster than the CPU chain; the profile supports this, but it is not measured.
- Kernel ratios for H9 and I38 are microbenchmark-derived.
- The plan assumes the same iteration count (no convergence change is proposed). Rounding changes from H9/I49 can still shift auto-refine's schedule, so read wall deltas with `relopt itercmp`.

**Calibration since the first draft:** a two-process microbenchmark (`graphbench2`, [[EXP-X10-PROFILE]]) attributes ≈ 0.31 ms of the real 0.89 ms per particle to round trips multiplied by context switches between the two followers. Removing them brackets H7's loop reduction at ≈ 24–43%, which supports the moderate assumption.

**The experiment that would most change this recommendation is H7-S1.**

- If deferring the end-of-particle syncs leaves loop wall flat, the cap is GPU-side: context time-slicing between the two followers, or per-operation GPU cost. Then H7 falls to its conservative branch. Even with every other issue landing, the portfolio tops out near **6.1× (98.8 s, others moderate) to 6.7× (89.4 s, others optimistic)**. The next lever would have to be fewer GPU operations per particle (H7-S4 batching) or the parked iteration-count work, which is a user decision.
- If the loop drops by roughly the removed wait, the moderate-to-optimistic branch (7–11×) is credible, and 10× hinges on I49 reaching its optimistic factors plus the loop approaching its GPU floor.

**Not counted** (would close part of the gap but have no issue yet): parallel or asynchronous particle reading at startup (7.2 s); overlapping angular-error estimation and the sampling update with the previous M-step (3.7 s).

### Round 1 results and re-ranking (2026-12-04, [[EXP-X10-WP1]])

| Item | Result | Decision |
|---|---|---|
| [[H8]] lazy deferred-free reclaim | BG loop it2–20 **−2.2%** (wall −2.6%); event polls −69%; quality strict pass; L2 at floor | default on (`wp/H8-alloc`), in `opt/int4` |
| [[I38]]-S1 packed float2 fetch | TRPV5 order 6, identical launches: fine diff2 **1.25×**, wavg 1.13×, all kernels −7.7%; L2 at floor | default on (`wp/I38-tex2`), in `opt/int4` |
| [[H7]]-S1 async back-projection | stage wait −16%, loop flat: **waits move** | falsified; kept opt-in, unmerged |
| MPS (diagnostic only, setup change) | one shared context: BG it3–17 **−20%**, wall −13…−16% | measures the two-context cap that only fewer sync points per particle (H7-S3/S4, then [[I22]]) can remove in code |
| [[H9]] int32 tile BP | 0.99× (TRPV5), 0.37× (RE2), accuracy below BP8 | **closed: reject** |
| Combined path `opt/int4` (H8 + I38) | FIX-BG-L3 **−3.4%** (strict FSC pass); TRPV5 order-6 −6.5%, final −5.5% | qualified, unreleased (v8 candidate) |
| [[A9]] step 1 | A2 batching on TRPV5 it2: 0.95× | ~~SGEMM design stopped; CC-epilogue redesign~~ (host-bound control; see the revision below) |
| [[A9]] revision: CC through the A2 GEMMs | TRPV5 it1 162.5 → 35.2 s (**−127 s**, 0 of 49,988 poses changed); L2 CC E-step 14–21×; BG it1 −2.5 s, FSC strict pass; TF32 for CC no gain | **accepted**, default on in `opt/int5` @ `3aa22d60` ([[EXP-A9-CCGEMM]]) |
| [[A8]] rescoring of TF32 coarse scores | broad posteriors: errors cancel; sharp: 0.2–0.4% of particles flip at the coarse 0.999-mass edge (L2 parity and M2 fail); gain only in broad global iterations (TRPV5 it2 −3.3%) | **closed: reject**, rescoring stays ([[EXP-A8-RESCORE]]) |
| **Release v9** (`relion-opt-v9` = `opt/int5` @ `3aa22d60`) | FIX-TRPV5-50K full run **1514.6 s** (v7 1702 s, −11.0%; it1 177.0 → 34.7 s, same 19 + 1 iterations); masked FSC 3.627 / 4.211 Å, gates pass vs v7 ×2 and v6; BG L3 −3.3% | tagged 2026-12-04 ([[06-Releases]]) |
| [[I49]] S0/S1 GPU reconstruct + solvent-mask cache | chain exact to 1.4e-13; FIX-BG-L3 **−13.1%** (127.6 → 110.9 s, ABBA, strict FSC pass); L2 G3/RE2 identical poses | **accepted**, default on in `opt/int6` @ `0e678133` ([[EXP-I49-S1]]) |
| [[I49]] S2/S3 lean reference build, device symmetrisation, async map writer | symmetrisation bitwise (0 mismatches); FIX-BG-L3 **−5.4%** (110.9 → 104.9 s, ABBA, strict FSC pass); L2 G3/RE2 identical poses | **accepted**, default on in `opt/int6` @ `1ef32cd1` ([[EXP-I49-S2]]) |
| [[I49]] S4 semaphore narrowing, symmetry-seam precompute, recycled writer images | seam removal bitwise (9/9), writer bytes equal outside the MRC time label (42/42); FIX-BG-L3 **−2.9%** (104.95 → 101.95 s, ABBA, strict FSC pass) | **accepted**, default on in `opt/int6` @ `ea7a05a8` ([[EXP-I49-S4]]) |
| [[H7]]-S3a one sync per image in image preparation (async pinned readbacks) | stage −6.9 thread-s, later stages +26.8; FIX-BG-L3 **+3.5%**; blocking host waits +6.5%, yield ≈ spin | **rejected**, unmerged; partial sync trimming falsified twice (S1, S3a) ([[EXP-H7-S3A]]) |
| [[I59]]-S1 deferred accuracy estimate (overlapped with the particle loop when the sampling update does not read it) + parallel sigma2 initialisation | both bitwise (13/13 deferred estimates, sigma2 sums); FIX-BG-L3 **−2.0%** (4 pairs, two sessions, ≈ 102.1 → 100.1 s), strict FSC pass | **accepted**, default on in `opt/int6` @ `342ae688` ([[EXP-I59-S1]]) |
| Local-search anatomy and MPS screen (diagnostic, [[EXP-X10-LOCAL]]) | local it11–20 kernel-busy 40% (56% with copies); per particle 60 launches and 11 D2H copies; fine diff2 median 24 blocks per launch on 22 SMs; MPS −18.3 s wall (local −7.6, global −6.5, it2 −1.4 s) | no GEMM or Tensor-Core lever in local searches (no shared projections); MPS is a bound only (setup) |
| [[H7]]-S6 cooperative fiber groups (8 particles in flight per worker; same binary, env switch) | local it11–20 42.09/41.92 vs 41.86/41.91 s (ABBA); poses identical; 780 blocking GPU waits in 24,442 particles; host-only stages +16…81% CPU | **no gain**, unmerged; opt-in reference `wp/H7-s6-fibers` @ `4a3b0f4f` ([[EXP-H7-S6]]) |
| `--j` sweep on the head, gated ([[EXP-H7-JSCALE]]) | `--j 8` 90.7 s vs `--j 4` 100.2 s (−9.5%); j10 equal, j12 94.4 s; local −11%, global −13%; FSC pass vs session and v1; container 6–9 of 16 CPUs, never throttled | **valid speedup (user rule 2026-12-05)**; new operating point `--j 8` (6.6× vs v1) |

**What changed.** The prediction above ("the experiment that would most change this recommendation is H7-S1") came true on its pessimistic branch: the loop cap is GPU-side, and the MPS run identifies it as two-context time slicing at every synchronisation point. Deferring one sync moves the wait; only removing most syncs per particle per context can recover the bound. Kernel speed-ups shorten GPU-bound phases (TRPV5 orders 5–6, final; BG it2) but hardly the host-bound loop.

**Re-ranked order.**

0. **Sequencing note (2026-12-04, after v9):** [[I49]]-S0 runs first. It is the cheapest falsifier on the second-largest block (it was planned in parallel with H7-S1 and never run), its result is exact to FFT rounding, and its gain adds to H7. H7-S3 follows with the MPS run as its bound.
1. **[[H7]]-S3** device-side weights, significance and fine job lists (≤ 1 control readback per particle per batch). Bounds on BG: the MPS run, v7 −15 s and `opt/int6` head −18.3 s wall ([[EXP-X10-LOCAL]]). Batching also fills under-sized launches (fine diff2: median 24 blocks per launch on 22 SMs), which MPS only partly emulates; the idle-GPU ceiling is about −51 s. Batching enables no GEMM in local searches (no shared projections); TRPV5 orders 2–3 host-bound. First falsifier: a census-shaped prototype of the batch on the A2 driver path showing the readback count and the it3–17 change.
2. **[[I49]]** GPU-resident M-step and reference build: the largest independent block on BG (36.8 s addressable). First the env screen of glibc trimming/mmap for the 256³ volumes (page faults: 12.5 s on rank 1's main thread), then I49-S0.
3. **[[A9]]** first iteration (CC): step 1 showed SGEMM batching gives nothing on TRPV5 it2 (0.95×); the it1 cost is the CC kernel's untiled layout (91.5 s kernel time on rank 1). ~~Redesign: CC epilogue on the tiled v3 coarse kernel; bound TRPV5 it1 177 → ≈ 50 s (−127 s, ≈ 7% of the run), similar first-iteration shares on RIB and HA, ≤ 3 s on BG.~~ **Done differently (2026-12-04):** the CC score runs through the A2 batched GEMMs; TRPV5 it1 162.5 → 35.2 s, exact ([[EXP-A9-CCGEMM]]); merged in `opt/int5`.
4. [[I22]] graphs after S3.

**Recalibrated projection** (`Experiments/assets/X10/cost_model_r1.py`; factors from [[EXP-X10-WP1]], planning estimate): FIX-BG-L3 full portfolio **127.7 / 101.1 / 85.4 s** (4.7× / 5.9× / 7.0×) vs the 60 s target; [[FIX-TRPV5-50K]] −7% / −25% / −33%. After the portfolio at the moderate estimate, the BG loop it3–20 still holds 53.6 s (53%). **On current evidence, 10× on BG is not reachable with this portfolio;** reaching it would need the loop near its GPU floor (H7-S3/S4 beyond the MPS bound, i.e. fewer and fuller kernels) plus I49 at its optimistic factors, or the parked iteration-count work (user decision).

**Status of the re-ranked order (2026-12-05):**

- Items 0, 2 and 3 are done: [[I49]] S0–S4 took FIX-BG-L3 from 127.6 to 102.0 s, [[I59]] added −2.0%, and [[A9]] went into v9.
- Item 1 was re-scoped by [[EXP-H7-S6]]; see below.
- The head is at the recalibrated moderate projection without any H7 gain.

### Round 2 status and decisions (2026-12-05)

**Head:** `opt/int6` @ `342ae688` = v9 + [[I49]] S0–S4 + [[I59]]. FIX-BG-L3 runs in **≈ 100 s at `--j 4` (6.0× vs the 601 s v1 baseline), 90.7 s at `--j 8` (6.6×, [[EXP-H7-JSCALE]])**. 10× needs another −31 s from the j8 point. Where the time goes (base arms of the [[EXP-H7-S6]] session, mean of 2):

| Block | s | % of wall | Limiter (evidence) |
|---|---|---|---|
| Local iterations it11–20, E-step | 41.9 | 42 | host work per particle on each follower ([[EXP-H7-S6]]); GPU kernel-busy 40% ([[EXP-X10-LOCAL]]) |
| Global iterations it3–10, E-step | 25.4 | 25 | host-bound A2 path: `--j 8` −13%, MPS −6.5 s; kernel-busy 31% |
| it2 (broad posterior), E-step | 13.1 | 13 | GPU (kernel-busy 83%: BP8, fine diff2) |
| it1 (CC, A9), E-step | 2.2 | 2 | — |
| Everything else: start-up, M-steps, untimed final iteration (6.8 s span), writes | 18.2 | 18 | serial host work and I/O; remaining [[I49]] slices on rank 1 |

**Decisions.**

1. **Local searches stay in [[H7]].** No GEMM or Tensor-Core work: local orientations are particle-specific, and a fine job is 1 orientation × ≤ 4 translations ([[EXP-X10-LOCAL]]). Turing and Pascal benefit from the same work as Ada.
2. **Wait removal is closed as a lever for the local loop.** Three designs deferred or hid the per-particle syncs: S1 (deferred syncs), S3a (async readbacks) and S6 (fibers, with almost no blocking left). None shortened the loop. With waits hidden, host work per particle fills the freed time: ≈ 4.6 ms thread CPU per particle-iteration in the base, with workers blocked 29% of the time.
3. **H7 is redirected to host work per particle.**
   1. Profile host CPU in the local iterations (nsys process-tree sampling).
   2. Cut the largest costs: CUDA API calls per particle (batched submission), host image preparation (S2), host significance and job lists (S3).
   3. Launch fill (fine diff2 median 24 blocks per launch) is a secondary benefit of batching, not its justification.
4. **`--j` counts; MPS and rank/GPU layouts stay out of scope (user rules).**
   - **`--j`:** our fixes removed the bottlenecks that made more threads slower on v1, so `--j 8` (−9.5%) is a valid speedup and the new operating point. Every candidate is now also timed at j8.
   - **MPS (−18%):** bounds the code work; it is not a result.
   - Gold-standard refinement needs a leader plus at least one follower per half-set (`ml_optimiser_mpi.cpp:850–853`), and the sequential program refuses split halves (`ml_optimiser.cpp:3444`). On one GPU, two followers therefore always share the device.
   - One follower per GPU (two GPUs) would remove the two-context penalty that MPS measures. It would not remove the host work per particle. This is an estimate, not measured.
5. **[[I22]] graphs** stay blocked by H7: they need batched submission first.

6. **The j8 local loop is GPU-time-bound ([[EXP-H7-S7]]).**
   - **Evidence:** NVML 98%; one follower context resident at a time, 2,152 switches per second; added exclusive GPU time reaches the wall at ≈ 0.8 s per s. H7-S7 slices a and b give −0.8 s (exact) and turn lock sleeps into spinning.
   - **Consequence:** H7 now targets GPU time per particle (fill, launches, copies, drains) through **H7-S8**, lockstep particle groups with batched launches, then device-resident images.
   - **Ruled out:** host-only cuts and wait policies, `CUDA_DEVICE_MAX_CONNECTIONS` and `--pool`.

**Current order (updated 2026-12-05 after [[EXP-H7-S7]]):** (0) [[H7]]-S8 (S8-1 lockstep groups, S8-2 batched fine diff2 and weight chain, S8-3 device-resident images), timed at j8. Earlier: [[H7]]-S7 at the j8 operating point. Local iterations stop scaling at j8 with half the CPUs idle, so find the wait first (GPU trace and CPU sampling at j8), then cut it; slice a (exact host cuts, wait policy) is in build. Then (1) H7 host-CPU profile and cuts. The local and global loops hold 67 s of the 100 s, and the idle-GPU ceiling is ≈ −51 s ([[EXP-X10-LOCAL]]). (2) Remaining serial [[I49]] slices on rank 1 (device handoff of the reference, FSC half-map averaging). (3) I22 after H7. 10× still needs the loops close to their GPU floor; no issue on file reaches it alone.

### Round 6 (2026-12-05, night): launch policy, candidate-only shifts, PCIe bytes

- **[[H13]] launch policy, FD3, GPU turns and candidate-only shifts** ([[EXP-H13]]): FIX-BG-L3 **75.0 -> 68.3 s at `--j 8` (-9.0%)**, `--j 12` not faster. FD3 grouped fine diff2 -1.4 s in it2, GPU turns in every iteration -1.1 s, candidate-only shifts -2.2 s; the parallel host loops are neutral.
- **[[H13]] H14-S1 and H14-S2 device-resident images and device shell sums** ([[EXP-H14]]): **68.5 -> 66.3 s at `--j 8` (-3.2%)**; image cache -1.5 s, device wdiff2 sums -0.4 s. L2 parity and the L3 bitwise checks pass.
- **Integration candidate `opt/int11` @ `442e4d98`** = `opt/int10` `52845764` + [[H13]] H13-S1..S4, H14-S1, H14-S2: FIX-BG-L3 **74.6 -> 66.1-66.4 s at `--j 8` (9.07x)**, j12 67.3 s, j16 70.4 s.
- **Remaining:** about 16 s is outside the particle loop, and the global iterations slow down above `--j 8` (j12 +1.2 s, j16 +4.1 s in it3-10) while the local loop is flat.

### Round 5 (2026-12-05, late night): `--j` unlocked, then copy bytes

- **[[H8]]-S3 + [[H11]]-S1** ([[EXP-H8-S3]]): the per-thread device reservation drops from 200 to 32 MB (1 GB floor per process) and the leader sleeps between job requests. `--j 16` on FIX-BG-L3 **94.4 -> 80.2 s** (A2 batched again), j12 79.6 s, j8 unchanged. Integration candidate **`opt/int9` @ `4c5b31a9`**.
- **Copies are on the critical path of the local loop** ([[EXP-H7-COPYPAD]]): +1 MB of H2D per particle costs +3.15 s local; extra small copies are cheap.
- **[[H7]]-S10 device-resident transforms and CTF** ([[EXP-H7-S10]]): j8 **79.5 -> 74.6 s (-6.2%)**, j12 **74.4 s (8.08x)**, gates pass. Integration candidate **`opt/int10` @ `52845764`** (build `builds/H7S10`). Raising `--j` counts as a speed-up (user rule); j16 is limited by the container's 16-CPU quota.

### Round 4 (2026-12-05, night): the allocator mutex, and what limits `--j`

- **[[H8]]-S2 per-thread stream-ordered allocator cache** ([[EXP-H8-S2]]): FIX-BG-L3 at j8 **88.8 → 78.8 s (−11.3%)**, local −13.2%, global −17.6%, gates pass. Integration candidate **`opt/int8` @ `b292aa22`** (build `builds/INT8`) = `opt/int7` + H8-S2: **7.6×**.
- **Why `--j` > 8 did not scale.**
  - The allocator mutex: 485 thread-s of waiting at j16. This is fixed.
  - The GPU reservation: 200 MB per worker outside the pool, so A2 loses its projection matrix at j12/j16. Next slice: H8-S3.
  - The container CPU quota: 16 CPUs on 6 P-cores (12 HT) plus E-cores, with the leader spinning in `MPI_Recv`.
  - With the cache, j12 is already faster than j8 in local iterations (29.7 vs 30.5 s).
- **Next for local searches ([[H7]]):** the stages are now CPU-bound per thread (wall ≈ CPU including spin-waits). In order: the weight-conversion chain (2.4 ms per particle-iteration, ≈ 9 syncs and ≈ 14 cub calls), image preparation (1.4 ms: H2D, 2 FFT round trips) and the wavg+BP wait (0.77 ms).

### Round 3 status and decisions (2026-12-05, evening)

**Measured at j8 on FIX-BG-L3** (same-session ABBA, gates pass):

| Item | Result | Decision |
|---|---|---|
| [[H7]]-S8 lockstep groups + batched fine diff2 ([[EXP-H7-S8]]) | local **+4.6 s**; batching the fine kernel 0 s; round gate +39 s | **Stop** (S8-1 gate); `wp/H7-s8` unmerged |
| Per-thread cuFFT plan cache ([[EXP-H7-S8]]) | −0.5 s (2 pairs), exact | Merge, default-on (`RELION_H7_FFTCACHE=0`) |
| [[H10]] GPU turns, local-search iterations ([[EXP-H10-S1]]) | **−2.3% wall** (89.1 → 87.0 s, 3 pairs), local −5.2% | Merge, default-on for two followers per GPU (`RELION_H10_TURNS=0`) |
| [[A2]] per-thread workspace admission ([[EXP-H10-S1]]) | removes the cuBLAS fallback above j8 (global 31–40 s → 22 s at j12) | Merge (exact) |
| `CUDA_DEVICE_MAX_CONNECTIONS` 1/2/4, blocking waits at j8–j16 | all slower | Defaults stay |

**What the round established.**

1. **Batching across particles inside a follower does not raise its throughput** (S8); concurrent worker streams already fill the GPU.
2. **The two-context penalty at j8 is ≈ 5% of the local loop** (turns remove it). MPS gains more (−13% local) because it also overlaps both followers' work, which only one shared context can do.
3. **A follower's particle loop is capped by its own host/driver path at ≈ 1,300 particles per second** (j8 = j12 = j16 when it has the GPU alone; ≈ 120 blocking waits per particle at j16). More threads cannot help until the per-particle CUDA calls, copies and allocator traffic shrink.

**Head after the round:** integration candidate **`opt/int7` @ `0f34758f`** = `opt/int6` + [[H7]]-S7 a/b + [[H10]] (turns, plan cache, A2 fix), build `builds/INT7`: FIX-BG-L3 **87.1 s at j8 (6.9×)**, −4.5% vs `opt/int6` in the same session, gates pass ([[EXP-H10-S1]]). 10× still needs ≈ −27 s.

**Current order:** (0) done: `opt/int7` qualified as a combined path. (1) [[H7]] device-resident images (the former S8-3): keep each particle's transforms, CTF and weights on the device from preparation to back-projection; target the large pageable copies, the driver's staging copy (0.55 ms CPU per particle) and the blocking calls per particle. (2) [[I49]] device handoff of the reference (≈ 1.5–2 s of serial set-up per iteration chain). (3) Per-process allocator traffic (thread-local arenas) if the profile still shows it after (1).

## Now — sequence set by the user (2026-11-25)

1. [[I54]] host `-O3` for nvcc: **merged, −21.4% L3** ([[EXP-I54]]).
2. [[I55]] CPU tuning `x86-64-v3`: −1.8% L3 ([[EXP-I55]]); **default on**.
3. [[Q6]] re-evaluated: −2.8% on the `-O3` head; **default on** ([[EXP-Q6-O3]]).
4. [[Q5b]] **closed**; slice 2 default-on. Combined defaults −5.4% ([[EXP-DEF1]]); `opt/int3` @ `d90621db`.
5. [[I23]] **closed**: replay ported to the default head, edge-case envelope and A3 contract published ([[EXP-I23]]).
6. [[A3-SINGLE]] slice 1 merged (−0.6% L3, kernel −16.5%, [[EXP-A3-S1]]).
7. [[D2]] slice 3 merged default-on (`c3533cb3`), **failed ribosome transfer, default reverted to off** (`4e887dad`, [[EXP-D2-S3-RIB]]); slice 4 particle vote **parked** ([[EXP-D2-S4-SHADOW]]). [[D3]] closed ([[EXP-D3-PROBE]]). [[I56]] parked.
8. [[A3-SINGLE]] on [[FIX-RIB-30K]]: ribosome regimes and NCU ([[EXP-A3-RIB-REG]]); slice 2, the expanded form at 2 blocks/SM, is a **no-go** ([[EXP-A3-S2]]). The default kernel's inner loop is at its arithmetic floor, so single-particle tuning stops; cross-particle projection reuse ([[A2]]) is the remaining coarse-scoring lever.
   - [[D4]] supersedes [[D2]]/[[D3]] (user, 2026-11-25). Start with step 1 (particle traces) **offline** from the saved per-iteration STARs of the native BG/HA/RIB trajectories; implement the third-pass arm only after that.
9. [[A2]] slice 1c **merged default-on** (`opt/int3` @ `e2b4d58b`; build `builds/A2c`): **[[FIX-RIB-30K]] −25.1% wall** (2190 → 1641 s), **[[FIX-BG-L3]] −4.9/−5.5%** (168.7 → 160.4/159.5 s), all strict pass ([[EXP-A2-S1]]). Review fixes in slice 1b. [[B3]] low-rank screen **STOP**. [[A6-BIN]], [[T1]] and [[T2]] closed by upper bound. [[I57]] kept as hardening.
10. [[I56]] merged **opt-in** (`opt/int3` @ `e0e71826`, build `builds/I56`): BG L3 −1.5% at j4; default flip pending. `--j 8` re-tested on the post-[[I54]] head: still +2.7%, no throttling → keep n3/j4.
11. (was) [[A3-SINGLE]] (fixture: beta-gal, else [[FIX-HA-50K]]). Base: `relion-opt-v4` (tree = `d90621db`); controls built with plain CMake defaults.

## Execution order to the end of the roadmap (user: "complete the roadmap", 2026-11-25)

**Where wall time goes on the current head** (`opt/int3` @ `4e887dad`; RELION timing tables of BG `runs/INT3/verify-default-1`, HA `runs/D0/ha-head-repeat/head2`, RIB `runs/D2/s3-rib-1`):
- The E-step is 76% (BG), 88% (HA) and 86% (RIB) of wall. Most of the unaccounted remainder (11–16%) is the untimed final all-particle iteration, which is also E-step work.
- The M-step is 8% (BG), 0.6% (HA) and 2.6% (RIB). Gaps between iterations are under 1 s.
- **Within the E-step:** the global phases (35–64% of wall) are GPU-bound, and the coarse kernel is 77% of GPU time on RIB ([[EXP-A3-RIB-REG]]). The local phases and the final iteration are host-bound, with the GPU about 17% busy.
- **Consequences:** reconstruction ([[I49]]) and MPI overhead ([[T1]], [[T2]]) have little to win at these layouts. Single-particle scorer tuning is exhausted ([[EXP-A3-S2]]).


**Wall time on the current head `54e2dc7c`** (inventory of `runs/A2k/qual`):

| | RIB 1625 s | BG 160 s |
|---|---|---|
| iterations 1–2 | **223 s, 14%** (each ≈3× a later order-2 update) | — |
| later order-2 updates | ≈465 s, 29% (≈39 s each) | — |
| order 2 overall | 688 s, 42% | 51 s, 32% |
| order 3 | 264 s, 16% | 15 s, 10% |
| orders 4–6 | 308 s, 19% | 43 s, 27% |
| order 7 | 230 s, 14% | 29 s, 18% |
| untimed tail | 136 s, 8% | 20 s, 13% |

- **Global phase (orders 2–3):** 1657 s in the pre-A2 baseline vs 952 s now.
- **Early-iteration analysis (2026-11-26):**
  - **Tooling:** nsys segfaults (exit 139) under MPI on this host. This happens with the pre-A2 build `builds/INT3` too, with per-rank wrappers, with a wrapper around mpirun, and on `--continue`. It is a profiler problem, not a RELION defect; profile single-process replays only.
  - **Iteration timings:** the native 3-iteration RIB run (`runs/A2/early-rib-noprof`, 274 s, exit 0) gives E-step 104.9 s (it1, CC, uses `diff2_CC_coarse`, A2-ineligible), 118.0 s (it2) and 33.1 s (it3).
  - **Cause of it2:** broad posteriors. Significant samples average 351 per particle (median 94, max 24k) vs 70 in it3.
  - **Replay:** new regime `fixtures/regimes/RE2.sh` (it001 half map, 22 Å, `RE2_HIGH=22`) reproduces that distribution (mean 351, median 92).
  - **RE2 profile:** GPU kernels take 1.35 of 2.36 s E-step: `diff2_fine` 36%, backprojection 22%, `wavg` 9%, A2 SGEMM 1.8%. The host profile is flat (top line 3.2%). Neither side has a single target.
- **Local phase transfers:** [[I58]] pinned staging is **parked**: −2.9%/−0.6% E-step, within spread. Memcpy API time there measures synchronisation, not transfer cost. [[E2]] CTF cutoff closed by the M8 metadata screen.
- **Recurring stage:** `convertAllSquaredDifferencesToWeights` is the largest E-step stage in every profile (G3 40.6%, RE2 17%, L5 15% of host samples). Its host samples are blocking waits that overlap with other threads' GPU work. Its GPU share is ≈13–15% of global-phase kernel time, so the ceiling of [[A2]] slice 2b is ≈2–3% of RIB wall.

**Order, by measured headroom × feasibility.** Each item keeps its own gates; screens come first, and a failed screen closes the item with a recorded no-go.
1. **Global phase: cross-particle projection reuse.** [[A2]] (bounded batched driver and telemetry), then [[A3]] (shared-view global scoring). Up to about a third of the coarse kernel is per-projection work that a batch of particles sharing the orientation set and active size could amortise.
   - **Screen done ([[EXP-A3-GEMM-SCREEN]]): GO.** Batched FP32 SGEMM is 2.5–3.6× faster per particle at B ≥ 8, with FP32-equivalent scores.
   - **[[A2]] slice 1 done and default-on** (see item 9).
   - **Status 2026-12-03 — [[H4]] large-box final iteration merged** (`opt/int3` @ `a8add8f3`): exact prior-search culling, per-particle host caches, MPI rank CPU affinity, warp-aggregated back-projection; FIX-RIB-30K 1929.7 → 1489.9 s (−22.8%), BG L3 −16%, final iteration −28%, gates pass.
   - **Status 2026-12-04 — [[H6]] broad posteriors (FIX-TRPV5-50K)**: BP8 back-projection + FD1 fine shifts qualified on `wp/BP8` @ `1ee13206` ([[EXP-H6-BP8]]): full run −14%, BG L3 −6%, gates pass; merged as `relion-opt-v7` (`a2456f26`).
   - **Status 2026-12-02 — A series complete:** `opt/int3` @ `717ec458` adds [[A2]] slice 2b (prior cache, weight-kernel launch shapes), [[A7]] (shape-tuned cuBLASLt, bitwise identical) and [[A0]] slice 1 (TF32 cross term with exact FP32 rescoring of every entry within 30 of the minimum), all default-on: L2 global E-step −22% (RG3) / −36% (G3); full runs −0.5% (RIB) / −1.1% (BG) in a host-bound session. [[A3]] delivered through A2; [[A2-HYBRID]], [[A4]], [[A5]], [[A6]] closed by upper bound (`runs/HEADPROF/summary.md`). **B series complete:** [[B1]], [[B2]], [[B4]] rejected by upper bound/capacity, [[B0]] closed.
   - **Next on the global phase (historical):**
     - (a) Zero-column K compaction: **merged** (`54e2dc7c`); SGEMM −25%, memory −22%, L3 wall within spread.
     - (b) The coarse-weight pipeline (filter, sort, scan and readback over O×T per particle). On G3 it is the largest host-wait block (19% of samples at `:2317`, [[EXP-Q5B-PROF]]). Measure its GPU share on the A2 head first.
2. **Host-bound local phase.** Re-profile the current head on RL5/L5 (nsys CPU sampling, `-O3` build); the [[Q5b]]-era profile is stale. Then take the stages in order of share: preparation ([[I48]]: exact only, the shift–mask order blocks a naive cache), weights/significance, [[I56]] (parked), [[A4]] local tiles.
3. **Pruning** ([[E0]] → [[E1]]), gated by [[I07]] posterior calibration; [[E2]] CTF shell cutoff screen.
4. **Representation screens** (cheap, each can close fast): [[B3]] PCA rank, [[B1]] polar psi-FFT recall, [[B2]], [[B4]]; [[K3]] projection library (overlaps item 1).
5. **Weighted sums and backprojection:** [[I51]] capture → [[A6]] / [[A6-BIN]]; [[A5]] fine-stage MMA.
6. **Specialisation and precision:** [[A7]], [[Q1]], [[G0]] / [[I22]] graphs, [[I50]] / [[A0]] reduced precision (FP32 first).
7. **Low expected value at these layouts:** [[T1]], [[T2]] and [[A6-BIN]] are **closed by upper bound** (≤1.2–3.6%, 0 s and ≤1.6% of wall). Still to screen: [[I49]] GPU reconstruction (M-step: 8% of BG wall, 2.6% RIB, 0.6% HA), [[I46]], [[X1]].
8. **Iteration count:** [[D4]] runs in parallel when GPU time allows, with [[D0]] as the outcome tracker. **State on 2026-11-26** (details and verified tables in [[D4]]):
   - Upstream `--continue` restart parity is fixed (4 defects, `wp/D4-pass3`). Every fork arm uses it.
   - **Pass 3 at a fixed order** saves updates on BG only. On HA and RIB it costs wall and fails the 0.5 crossing.
   - **The native minimum of two updates per order** comes from the reset sentinels plus the resolution counter; the 40% escape never fires.
   - **`--auto_resol_angles --auto_ignore_angles` (F):** BG −25 to −29% with a strict pass. HA and RIB fail at 0.5: F leaves 13–20% of particles >10° from their native pose (native floor 1.5–1.7%), because it shortens the global phase.
   - **Mover safeguards** (`D4M`, `D4M2`): correct but not a remedy; they recover 3–6% of those particles, as predicted beforehand.
   - **Timing:** wall is only valid on AC power. The harness enforces this, and RIB walls from runs on battery are invalid.
   - **Running:** arm FL (native global phase, flags only in the local phase) with instrumented native repeats; the **pass ladder** (user design: 2→3→4 passes on the fixed order-2 grid, then local search at order 4), implementation and checks first.
   - **Pass ladder (PL/PLF), 2026-11-27, full tables and FSC in [[EXP-D4-STRATEGY-REPORTS]]:** BG PLF −17% wall, pass. HA PL (+25.9%, Δ0.5 +0.602 Å), HA PLF-b (+0.375 Å) and RIB PLF (+0.223 Å) **fail the 0.5 gate**; RIB PL passes (Δ0.5 +0.008 Å) at **+57% wall**. **Next:** jumper-fraction exit criterion (offline).
   - **No D4 default candidate yet.**
   - **[[D4]] closed NO-GO (2026-11-28):** no default change; every variant that shortens or deepens the global phase, or drops the local prior, fails 0.5 on HA/RIB ([[EXP-D4-STRATEGY-REPORTS]], [[EXP-D4-JUMPERS]]). Follow-on [[D5]] screened 2026-11-28 on BG/HA/RIB: FM99 kept opt-in (`RELION_D5_FRAC_M`), not merged (see [[D5]]). **D branch parked 2026-11-28 (user decision).**

## Background — cut per-particle host CUDA call overhead ([[Q5b]])

[[EXP-P1]] shows the head is **host-bound** on [[FIX-BG-L3]]: the GPU is busy ~14% per follower, and the coarse scorer is only ~25% of kernel time. Faster kernels therefore move wall time little, while the per-particle CUDA call volume dominates. [[EXP-I53-BENCH]] sizes it: the tiny pageable copies cost ~9% of a pass and the allocator events ~3%; pinning is counterproductive. [[EXP-J8]]: more host threads don't help. [[Q5b]] (merged with I53) owns the work. **Slice 1 (fused significance finalisation) is merged: −3.34% on L3 vs v2** ([[EXP-Q5B-S1]]). Next: re-profile the merged head ([[EXP-Q5B-PROF]] method) and take the next costliest site: end-of-particle readbacks, dead transfers, the allocator.

[[Q6]] is resolved for now: [[I52]] is merged **opt-in** ([[EXP-I52]]); a default change is parked.

## Next — review measured wins and prove the single-particle scorer

[[I27]] (scoped default), [[I40]] and [[I52]] (opt-in cache) are merged on `opt/int3` @ `c1424c86`; I27+I40 qualified together in [[EXP-INT3]], I52 in [[EXP-I52]] (no release tag yet). Any release decision is a separate integrator step.

**Scoring critical path (demoted by [[EXP-P1]] for wall time on this fixture; keep for GPU-bound regimes):** [[I21]] → [[I23]] → [[A3-SINGLE]]. If beta-gal cannot show the [[A3-SINGLE]] gain, use [[FIX-HA-50K]] (user direction, 2026-11-25). Capture the real K1 production path, qualify the FP32 score and downstream decisions, then compare a one-particle/all-shifts scorer under the existing worker. Preserve the selector and fine consumer. Charge projection, packing, norm, remap and live bytes before claiming a win. This does not wait for [[A2]].

**Parallel evidence:** [[I07]] → [[I50]] gates lower-precision promotion, not FP32 work; [[I07]] also supports [[E0]]. Shape and reuse telemetry can start during capture, without a scheduler rewrite.

## Next research — fewer full map updates at matched quality

If adaptive depth is uninformative after later-reference testing, proceed to the [[D4#Fallback benchmark: fixed third-pass depth with E0|fixed three-pass + E0 benchmark]] on beta-gal, HA-50K and ribosome-30K. Native two-pass is the control; a shipping decision follows measured combined-path qualification.

**Parked 2026-11-28:** this research thread is closed for now; see the D-branch note above. [[D0]] tracks the outcome: fewer outer map updates at matched final quality, not a target early FSC jump. [[D2]] and [[D3]] are closed. Use [[D4-Statistical-Policy]] for the decision tree and [[D4-Decision-Framework]] for the trace and comparison contracts. [[D4]] owns a matched two-pass/three-pass particle-history experiment on beta-gal, HA-50K and ribosome-30K, with native scheduling as control: test whether pass 1 suffices for reconstruction, whether reference quality and pass-2 evidence warrant a third pass, and whether its extra information improves the next map or the global/local decision enough to repay its cost.

On 10k–50k fixtures, count map updates, equivalent full-data particle passes, and time including probes/catch-up. Freeze rules before specimen transfer; compare both corrected masked FSC crossings and directional or weak regional density. Keep [[D1]] parked unless a 50k-scale global bottleneck justifies a coverage-controlled subset successor. Do not reopen rejected defaults or target a fixed iteration count.

## Later — branch only where there is evidence and a decision

Use the measured single-particle comparison and actual compatible reuse to decide [[A2]], then test [[A3]] forced shared-view global scoring. Only [[A2-HYBRID]] adds the two-queue selector, with host lookahead as a separate A/B. A correct but slower single-particle result may justify investigating reuse, never default enablement. Do not treat all [[Q5b]]/[[Q6]] work as prerequisites.

[[A4]] can try local single-particle tiles before shared scheduling; [[A5]] needs fine capture; [[I51]] supplies weighted-sum/BP evidence to [[A6]] and optional [[A6-BIN]]. [[A7]] can specialize any qualified scoring path with measured hot shapes, independently of [[I22]] graphs or JIT. Separate reduced precision, pruning, binning and fallback decisions. Keep [[T1]], [[T2]], [[B0]], [[E2]] and [[X1]] as scoped options, not scheduled promises. The recorded S1/S2 defaults remain rejected for promotion; only a materially distinct design with applicable evidence is a new issue. Accepted transfer fixtures do not imply engagement for every new shortcut.

## Scoring portfolio — decision sequence against K1–K3

1. **Measure like for like.** Use the scoring critical path above. Keep [[K1]] as integrated direct control and [[K2]] on for all coarse comparisons. Where projection reuse matters, include a matched FP32 [[K3]] panel/library control with build cost, reuse lifetime and peak bytes. [[EXP-V1-ISOLATED]], [[EXP-PARKED]] and [[EXP-A1]] are historical anchors, not timings of the proposed combination.
2. **Work in parallel, not in lockstep.** [[A3-SINGLE]] tests dense Cartesian work; [[E0]] screens sampled-pose rejection (M1 partial-shell bounds) and whole-region rejection (descendant mass before expansion) separately, without batching; [[B1]] through [[B4]] test distinct representations, one at a time. [[G0]] defines logical geometry versus tile capacity now; defer fusion and graph capture until a measured launch cost warrants them. A first CC pass is not a non-CC scoring fixture.
3. **Combine only qualified routes.** Try [[A2]]/[[A3]] where measured compatible reuse can pay. [[E1]] can first test shell tiles on one particle; expand to cross-particle tiles only with a qualified driver and scorer. Compare dense, compacted and direct tails against the better standalone route. Use [[A2-HYBRID]] for dispatch only if distinct routes win in identifiable regimes. Do not use polar or subspace scores as pruning certificates. [[E2]] remains a separate forward-model decision.
4. **Transfer and stop rules.** On the 10,000–50,000-particle fixtures, start with matched global and local checkpoints, then a full refinement and an independent specimen with different active extents, optics/defocus or posterior breadth. A nested subset tests count, not specimen transfer. Cover broad and concentrated posteriors, near ties, short assignments, workspace fallback and unchanged shape/new reference. Match halves, seed, flags, layout and postprocessing. Compare repeated interleaved controls; report omitted mass and parent recall, poses, pmax, weighted sums, sampling trajectory, peak bytes, scoped time and launcher wall. Use the existing matched corrected masked FSC gates at both crossings. If only global scoring improves, record exactly that; if reuse, pruning or graphs cost more than they save, retain direct dispatch. No GPU run or promotion is implied by this design.

![[Roadmap.base]]
