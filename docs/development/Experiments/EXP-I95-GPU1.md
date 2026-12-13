---
type: "experiment"
id: "EXP-I95-GPU1"
title: "I95: --skip_align classification on the stock CUDA pipeline (wp/I95 @ 96888b50) - 240 s vs 502 s CPU opt/int24 vs 747 s native on FIX-RIB-CLS, quality within the CPU floors"
issues: ["[[I95]]"]
kind: "comparison"
test_layer: "L3"
fixture_id: "FIX-RIB-MB6K"
policy_id: "POL-GATES"
execution_state: "complete"
quality_verdict: "vs native NAT.1: class agreement 97.43% / 97.43% / 97.32% (CPU opt/int24 vs native 97.30%); main class occupancy 0.8518 vs 0.8522, 9.65 A equal, map rel-RMS 5.6e-3 / 6.8e-3 (gate <= 1.1e-2); GPU repeat 99.98% agreement, main-class rel-RMS 7.3e-7"
performance_verdict: "25 iterations: G.1 240.0 s, T0.1 (no H10 turns) 241.6 s; CPU opt/int24 502.3/502.6 s (2.09x), native 749.1/744.8 s (3.11x). G.2 wall 3987.9 s invalid (host slept), its quality is valid"
provenance: "measured"
source_shas: ["96888b50aa03769318bb68193a192864576e349d", "80eba3245c9080066f8c47a33490470d3edbbe7a", "9aa02d00b8fd965dd08b71bf8d40ba91f1e9f789"]
artifact_paths: ["runs/I95/p1.sh", "runs/I95/p1.out", "runs/I95/p1/G.1.log", "runs/I95/p1/build.txt", "runs/I95/dbg.sh", "runs/I95/cls_partcmp.py", "runs/I95/cls_floor.py", "runs/I95/q2.out"]
---

# I95: classification without alignment on the GPU

## Change

`wp/I95` @ `96888b50`, on top of `opt/int24`. It adds 39 lines across `ml_optimiser.cpp` and `acc/acc_ml_optimiser_impl.h`. The switch is `RELION_I95_SKIPALIGN_GPU=1` with `--gpu`; the default is 0, which keeps stock RELION behaviour (accelerators off for `--skip_align`).

**The stock CUDA pipeline already had most of the `--skip_align` plumbing:** per-particle `addOneOrientation`/`addOneTranslation`, `sp.idir`/`sp.itrans` = particle index, `pdf_class` prior, and on-the-fly projector plans. Three bugs blocked it, all fixed:

| # | Bug | Effect | Fix |
|---|---|---|---|
| 1 | Sampling lookups used relative indices (`getTranslationsInPixel(itrans)`, `getOrientations(max_index.idir)`), while the sampling holds one entry per particle | Every particle used particle 0's translation; `pdf_offset` was written at the absolute index, a heap overflow (`free(): invalid next size`, q1) | Add the particle's base (`i95TransBase`/`i95DirBase`, 0 for every other mode); `pdf_offset` indexed relative to the particle |
| 2 | Without oversampling the fine pass never set `sum_weight`/`max_weight`/`max_index` | `MaxValueProbDistribution` −1, LL −1e38, norm 1e10 (q2/d1) | For `--skip_align`, take them from the pass-1 weights (as the CPU path does) |
| 3 | The fine kernel's diff2 could round below the coarse kernel's minimum, and `cuda_kernel_exponentiate_weights_fine` zeroes every weight below `min_diff2` | "sum of weights … zero" for single-class particles in iteration 1 (d2–d4: fine 4467.0938 vs minimum 4467.0957) | Recompute the device `min_diff2` from the fine-pass diff2 for `--skip_align` |

**Check after the fixes** (d5, 1 iteration vs CPU C1): 100% same class; norm correction within 1.3e-5; `LogLikeliContribution` within 22 (median 3) of 13,150, which is single vs double precision. At iteration 2: 99.02% same class.

## Full runs (`runs/I95/p1`, FIX-RIB-CLS, 25 iterations, n3/j8, `builds/I95h`)

| run | wall (s) | per iteration (s) | vs native NAT.1: agreement | main class (occupancy, res, rel-RMS) |
|---|---:|---|---:|---|
| G.1 (MSTEP timers) | **240.0** | 8.3 → 10.2, mean 9.31 | 97.43% | 0.8518, 9.65 Å, 5.6e-3 |
| G.2 | invalid (host slept) | 8.2 → 10.4 | 97.43% | 0.8518, 9.65 Å, 5.6e-3 |
| T0.1 (`RELION_H10_TURNS=0`) | 241.6 | 8.1 → 10.3, mean 9.36 | 97.32% | 0.8518, 9.65 Å, 6.8e-3 |
| CPU `opt/int24` (EXP-I95-BASE) | 502.3 / 502.6 | 19.8 | 97.30% / 97.38% | 0.8522, 9.65 Å, 5.9e-3 / 5.0e-3 |
| native (EXP-I95-BASE) | 749.1 / 744.8 | 29.5 | (repeat 98.97%) | 0.8522, 9.65 Å, 3.7e-3 |

**Speed-up:** 2.09× over CPU `opt/int24` and 3.11× over native.

**Gates (from EXP-I95-BASE):** all pass.
- Agreement is at least 97.3%.
- Main-class occupancy is within ±0.005 (Δ 0.0004).
- Resolution is equal.
- Main-class rel-RMS is at most 1.1e-2.

**Minor classes:** the GPU runs sit on the `opt/int24` side of the known `opt/int24`-vs-native difference: the 12% class is 0.1257 on the GPU, 0.127 on `opt/int24` CPU and 0.117 on native. That difference is still unexplained (EXP-I95-BASE).

**Repeatability:** G.1 vs G.2 agree for 99.98% of particles, with main-class rel-RMS 7.3e-7. The GPU path is much more repeatable than the CPU path, whose repeat agreement is 99.08%.

**H10 turns:** they make no difference here (240.0 vs 241.6 s).

## Where the 9.3 s per iteration goes (G.1 MSTEP totals over 25 iterations)

| rank | phase | s |
|---|---|---:|
| 1 | `expectation()` | 157.8 |
| 1 | `setFourierTransformMaps` | 18.3 |
| 1 | barrier after set-up | 75.8 |
| 1 | H10 turn wait | 48.8 |
| 1 | `maximization()` | 36.3 (CPU 183.6) |
| 1 | `combineAllWeightedSums` | 19.4 |
| 1 | write | 15.4 |
| 2 | `setFourierTransformMaps` | **94.7** (rank 1: 18.3) |
| 0 | barrier after set-up | 97.0 |

**Main finding: the projector build is imbalanced between the two followers.**
- Rank 2 builds the four class projectors in 94.7 s, rank 1 in 18.3 s.
- Rank 1 and the leader spend 76–97 s waiting for rank 2. That is about 3 s per iteration, about 32% of the wall.
- Cause UNVERIFIED: probably rank 2 takes a host or fallback path for the 577³ padded maps while rank 1 holds the shared 8 GB GPU.

**The particle loop itself is no longer the bottleneck.**

## Next (I95 Phase 2)

1. Find out why rank 2's projector build takes 5× longer than rank 1's, and fix it. Expected about −70 s per run (UNVERIFIED).
2. Only then batch particles: the current per-particle pipeline launches several kernels per particle, and the loop is now the minority of the time.
