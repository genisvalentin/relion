---
tags: [relion, optimization, roadmap, work-packages]
status: current
supersedes: [03-Speedup-Synthesis-10x (numbers), 99-Implementation-Roadmap]
---
# 06 — Revised Roadmap, Dependency Clusters, and Agent Work Packages

Based on [[04-Revision-Round-6]] (verdicts) and [[05-Test-Environment-Plan]] (test layers L0–L3, regimes G2/G3/L4/L5, tools and protocol).
**Every number below is a model estimate until a work package reports a measurement.**

## 1. Revised speedup model (`_amdahl_v2.py`)

Two assumed baseline profiles, to be replaced by **P0** below. P-b reflects the T2 review's estimate that the CPU M-step may already be 20–50 % of time at box 256.

| profile | compute-only (all Tier-1 + #27) | + #28 subsets | + #28 + WP-SCHED |
|---|---|---|---|
| P-a (M-step + MPI 10 %) | 3.0× / 6.3× | 3.8× / 9.7× | 3.8× / 11.2× |
| P-b (M-step + MPI 30 %) | 3.0× / 7.0× | 3.6× / 10.0× | 3.6× / 11.5× |

(conservative / optimistic)

- **10× is reachable only toward the optimistic end**, and only if wavg + BP, the fine pass and the M-step all hit their upper estimates.
- After all of this, the remaining time is dominated by **wavg + BP (30–42 %)** and the **fine pass (18–26 %)**. That is why #29 (orientation-binned BP) and the fine-pass MMA (A5) are on the critical path.
- 3D classification (global search every iteration × K classes) is coarse-pass dominated and is expected to gain more than auto-refine.
- Tier-3 certified pruning is no longer counted. It can only add back once M1 demonstrates prunability.

## 2. What must be built together vs independently

### Must-be-built-together clusters (one owner, one integration branch, sequential WPs)

| cluster | members | why inseparable |
|---|---|---|
| **A: batched GEMM E-step** | #24, #25-S1 (fused epilogue), #25-S3 (shape variants), #25-S4 (graphs), #8 (event ordering), #16 Step 1 → #26-C4 (GPU-resident whitened cache), #1-wavg (via wavg-GEMM), #29 (binned BP), #20 (only if M1 is a go: shell-blocked K designed in from A3) | Same driver (`accDoExpectationOneParticle` → batch), same data layout (Y, P tiles, radius-sorted K), same epilogue. Built separately, each would be rewritten by the next. |
| **D: schedule and data control** | #28 subsets, WP-SCHED (#5 + #21-S1/S2 + R2) | All change `updateSubsetSize`, `updateOverallChangesInHiddenVariables` and the auto-refine convergence/sampling gates in `ml_optimiser.cpp`. |
| **T: post-E-step tail** | #27 GPU M-step, #3 ring → collective (+ #13a only as fallback) | Both remove the serial tail between E-steps and share the "volume stays on the GPU" design. |

### Independent (any agent, any order once Phase 0 is done; minimal file overlap)

| WP | files touched | conflicts with |
|---|---|---|
| Q1 sm_89 + phase-kernel fast-math (#25-S5 Ada slice) | CMake, `cuda_device_utils.cuh` | none |
| Q2 ceilfracf fix (#7-B) | `diff2.cuh` | A3 (trivial rebase) |
| Q3 BP warp-aggregated atomics (#1-BP) | `BP.cuh` | A6 (A6 reuses it) |
| Q5 event ordering (#8) | sync sites in `acc_ml_optimiser_impl.h` | **must land before A2** |
| Q6 RAM particle-FFT cache (#16-1, includes #2) | `getFourierTransformsAndCtfs` (`ml_optimiser.cpp`, acc impl) | **must land before A2** |
| all Phase-M experiments | none (L0 Python) | none |
| X1 VDAM spike (#13b) | none (flags only) | none |

### Gated (build only if the measurement says go)
- C3 polar ψ-FFT ← M-C3. C2 subspace ← M-C2.
- #20 B&B ← M1-BB (benchmarks deterministic vs high-probability bounds). #6 CTF cutoff ← M4. R1 ← M2.
- WP-SCHED ← M3. #29 ← M-S.

```mermaid
graph LR
  ENV[Phase 0: ENV-0..5 + P0 profile] --> M[Phase M: H0, M-P, M-C2, M-C3, M-S, M1-M5]
  ENV --> Q[Quick wins Q1-Q6]
  ENV --> T[T1 GPU M-step, T2 collective]
  ENV --> D1[D1 #28 subsets on current kernels]
  Q5 --> A2
  Q6 --> A2
  A1[A1 CTF-on-particle FP32] --> A2[A2 batched driver + C4 cache]
  M -->|M-P margin policy| A3
  A2 --> A3[A3 global coarse GEMM + epilogue]
  A3 --> A4[A4 local coarse tiles, pose-sorted batches]
  A3 --> A5[A5 fine MMA + precision schedule]
  A4 --> A6[A6 wavg GEMM + BP fusion + #29]
  A5 --> A6
  A6 --> A7[A7 shape variants + graphs]
  A3 -->|M-C3 go| B1[B1 polar psi-FFT]
  A2 --> B2[B2 Shannon box C1]
  A4 -->|M-C2 go| B3[B3 PCA subspace C2]
  A4 -->|M1-BB go| E1[E1 #20 B&B in GEMM]
  M -->|M1-BB go| E1p[E1-proto B&B on current kernels]
  A5 -->|M4 go| E2[E2 #6 CTF cutoff]
  D1 -->|M3 go| D2[D2 WP-SCHED]
```

## 3. Phases and milestones

| phase | content | parallel agents (GPU lock serialises timing) | exit milestone (measured) |
|---|---|---|---|
| **0** | ENV-0…ENV-5 ([[05-Test-Environment-Plan]]), then **P0** baseline profile | 1–2 | thresholds.json; stage-share table replaces the assumed profiles; valid L3 baseline ≈ 3.9–4.1 Å |
| **1** | Phase M (L0, CPU-only) ‖ Q1–Q6 ‖ T1–T2 ‖ D1 | 3–4 | **MS-1:** L3 with Q + T merged. Report end-to-end speedup; expected 1.3–2× (dominated by T1 if the M-step is large) |
| **2** | Cluster A: A1 → A7 | 1 owner (+1 helper on A5/A6) | **MS-2** after A3: L2 G2/G3 coarse-stage speedup. **MS-3** after A7: L3 end-to-end |
| **3** | gated items B1–B3, E1–E2, D2 | 2–3 | **MS-4:** L3 with everything that passed its gate |
| **4** | integration hardening; optional larger dataset (L3b); upstreaming hygiene | 1 | final report with measured, extrapolated (via % of peak) H100 numbers |

Integration rule:
- Each WP lands on `opt/integration` behind its **own runtime flag**, default off until accepted.
- After every merge the integration agent re-runs L2 on all four regimes.
- Flags are combined only after each passes alone (rule carried over from 02 §5).

## 4. Common instructions for every work package
- **Environment, protocol, tools and report template:** [[05-Test-Environment-Plan]] §2 (ENV-6). Source `relion-src@afdd816` via worktree `wp/<ID>`; build type Benchmarking, `CUDA_ARCH=89`.
- **Report** (write `_results/<ID>-<date>.md` and append to `_results/results.jsonl`):
  - git SHA;
  - regimes run;
  - baseline vs new **median and IQR per stage** (≥3 repeats after warm-up);
  - target-stage speedup;
  - L2 end-to-end E-step and iteration speedup;
  - achieved TFLOP/s or GB/s and % of `calib/peaks.json`;
  - correctness metrics vs `thresholds.json`;
  - GPU clocks/temperature;
  - deviations from the spec;
  - **what was not measured, and why.**
- **No fabricated numbers.** If a test cannot be run, report that as a blocker.
- Reference texts: `_review/T1-review.md`, `_review/T2-review.md`, `_review/T3-review.md` (detailed specs and citations) and the original finding notes.

## 5. Work-package cards

### P0 — Baseline profile (1.5 d) · deps: ENV-0..3
- **Goal:** replace the assumed stage shares with measured ones.
- **Steps:**
  1. Run the L2 regimes G2/G3/L4/L5 with the Benchmarking build and parse the timer tables.
  2. Run `nsys` with the Profiling build on G3 and L5: kernel time, launches and syncs per particle, H2D bytes.
  3. Run `ncu` on `diff2_coarse`, `diff2_fine`, `wavg`, `backproject3D`: achieved FLOP/s, memory throughput, atomic throughput, occupancy, % of FP32 peak.
  4. Measure M-step time and FFTW thread usage (check whether `reconstruct` is multithreaded under `--j`).
  5. Run L3 baseline once.
- **Report:** a table of stage shares per regime (the authoritative replacement for §1's profiles), the per-kernel ncu summary, and the L3 time and resolution.

### Phase M — measurement experiments (L0; CPU-only; reuse one harness)
| ID        | decides                                                                   | spec (details in `_review/T3-review.md` §13 unless noted)                                                                                                                                                                                                                                                                                                                                                                                                                                    | effort |
| --------- | ------------------------------------------------------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ------ |
| **H0**    | everything below                                                          | NumPy harness: STAR/MRC readers, RELION-convention CTF, whitening, trilinear Fourier projector (pad 2), HEALPix/ψ/translation grids, coarse-size rule, radius-sorted pixel permutation. **Self-check:** reproduce RELION's best pose and pmax for 50 particles (≥90 % within one sampling step); otherwise every later result is void                                                                                                                                                        | 2–3 d  |
| **M-P**   | #24 margin policy                                                         | Reformulated diff2 (Y = w·c·s·X; 4M complex) in FP16/BF16/TF32-emulated vs FP64 on 300 particles at G2/G3/L4/L5. Report: error distribution vs `√E_s` prediction; deterministic-bound / RMS ratio; significant-set Jaccard and discarded mass when thresholding with margin k·σ_tile (k = 0, 2, 4, 6) vs the deterministic bound; extra fine-pass samples caused by each margin. **Go:** some margin gives Jaccard ≥ 0.999 and discarded-mass increase ≤ 1e-4 with ≤ 20 % extra fine samples | 1.5 d  |
| **M-C2**  | C2                                                                        | Singular spectrum of whitened coarse projection libraries (global and per local cap, orders 4–5) from job019 maps; r(ε) for ε = 0.05/0.1/0.3. **Go:** r/N ≤ 0.3 in L4/L5                                                                                                                                                                                                                                                                                                                     | 1 d    |
| **M-C3**  | C3                                                                        | Polar-Fourier resampling of particles and projections; ψ-FFT scores vs Cartesian. Report top-K coarse significant-set agreement and pose agreement at G2/G3. **Go:** coarse significant-set recall ≥ 0.999 with a ≤ 1.5× larger set                                                                                                                                                                                                                                                          | 1.5 d  |
| **M-S**   | #29                                                                       | From L1 captures (ENV-4: significant weights per particle at G3/L4/L5): sharing factor s per batch size B ∈ {16, 64, 256}, with random vs pose-sorted batches. **Go:** s ≥ 3 in some regime                                                                                                                                                                                                                                                                                                  | 0.5 d  |
| **M1-BB** | #20 (B&B): deterministic vs high-probability bounds, decided by benchmark | [[T3-BnB-Deterministic-vs-Probabilistic-Bounds]] §2: bound variants D0/D1/D2/P1/P2; work saved; audited discarded mass and violation rate; Gaussian-noise tail check on job019 residuals; prune rate vs per-particle signal energy. **Run first in Phase M.** **Go:** ≥ 25 % of coarse work at G2/G3 or ≥ 20 % of fine work at L4/L5 with an admissible bound; prefer P only if it saves ≥ 1.5× more than D                                                                                  | 3 d    |
| **M2**    | R1                                                                        | as T3 review §13 (expected no-go)                                                                                                                                                                                                                                                                                                                                                                                                                                                            | 1.5 d  |
| **M3**    | #5, #21, R2 (WP-SCHED)                                                    | as T3 review §13 (schedule replay of job019)                                                                                                                                                                                                                                                                                                                                                                                                                                                 | 1.5 d  |
| **M4**    | #6/12a                                                                    | as T3 review §13                                                                                                                                                                                                                                                                                                                                                                                                                                                                             | 0.5 d  |
| **M5**    | expectations                                                              | posterior concentration per iteration (informational)                                                                                                                                                                                                                                                                                                                                                                                                                                        | 0.5 d  |

### Quick wins (independent; L1 + L2)
| ID | finding | scope | test / report | acceptance | effort |
|---|---|---|---|---|---|
| **Q1** | #25-S5 (Ada) | build for sm_89 only; `__sincosf`/`-ftz` confined to the translation-phase helper via a specialised kernel variant | L1 coarse/fine/wavg ms/particle; L2 all regimes | within `thresholds.json` | 1–2 d |
| **Q2** | #7-B | fix `ceilfracf` (`cuda_device_utils.cuh:42-45`, returns `a/b+1`, over-counting when divisible; templated: use an integer-safe ceil for integral types). Used by `diff2.cuh:43,65,240,381,513` | L1 G3: identical outputs (bitwise or 1e-6 rel), ms/particle | identical outputs | 0.5 d |
| **Q3** | #1-BP | warp-aggregated / shared-memory pre-reduction of the 3D-voxel atomics in `backproject3D` and `_SGD` (`BP.cuh:355-399` and duplicate); first confirm via ncu that BP is atomic-bound | L1 BP ms/particle at L4/L5; L2 storeWeightedSums timer | backprojector delta max rel. diff ≤ 1e-5; L2 within thresholds | 2 d |
| **Q4** | #1-wavg (optional) | warp-reduce the 3 per-pixel atomics in `wavg.cuh:147-149`. Only if cluster A is > 6 weeks away | L1 wavg | as Q3 | 1 d |
| **Q5** | #8 | replace unconditional per-particle `cudaStreamSynchronize` with event-based ordering where host data is not consumed; keep the syncs where host reads results | L2 all regimes: E-step time, nsys sync count per particle | identical outputs within thresholds | 2–3 d |
| **Q6** | #16-1 (+ #2) | RAM cache of each particle's masked and unmasked FT across iterations, re-windowed per iteration (`getFourierTransformsAndCtfs`, `ml_optimiser.cpp:~4503` FFT site); memory-capped with LRU fallback | L2 regimes on iteration 2 of a 2-iteration run (the cache needs a warm iteration); report prep-stage timer and RAM used | outputs within thresholds; bitwise-equal FTs | 2–3 d |

### Tail track
| ID | finding | scope | test / report | acceptance | effort |
|---|---|---|---|---|---|
| **T1** | #27 | cuFFT port of `BackProjector::reconstruct` (`backprojector.cpp:1382-1810`: preweighting loop, `convoluteBlobRealSpace`, `griddingCorrect`), volume kept on the GPU (8 GB: box 256 padded volumes fit in FP32; FP64 may not, so test FP32 accumulation vs CPU FP64) | L0 equivalence on a dumped `wsum_model`; L2 M-step timer at box 256 and a synthetic padded box 400 (8 GB limit); L3 | map rel. diff ≤ 1e-4 (FP32) vs CPU; FSC identical; L3 resolution within 0.05 Å | 8–12 d |
| **T2** | #3 | enable the collective path for CUDA (`USE_MPI_COLLECTIVE` or a direct `MPI_Allreduce`/`MPI_Iallreduce`), overlap with `updateCurrentResolution`; ring as fallback | L2 with **3–4 ranks on one node**; report combine time and observed Mpack bytes | `wsum_model` ≤ 1 ULP vs ring | 3–5 d |
| **T3** | #13a | fallback only if T1 slips: 2–3 gridding iterations when stable | L2 M-step timer; L3 | L3 within 0.05 Å | 2 d |

### Cluster A — batched tensor-core E-step (one owner; sequential; each step lands behind a flag)
| ID | content | deps | test / report | acceptance | effort |
|---|---|---|---|---|---|
| **A1** | algebraic refactor in the **existing** kernels: CTF on the particle side (`Y = w·c·X`), no `X/ctf` (`acc_ml_optimiser_impl.h:1252-1268`, `buildCorrImage`); expanded-square diff2 (cross term + norm term); FP32 | — | L1 all stages G2–L5: deviation and ms; L2 | diff2 deviation ≤ 1e-5 rel; outputs within thresholds | 2–3 d |
| **A2** | batched driver `accDoExpectationParticleBatch(B)`; GPU-resident whitened FT cache (C4) in FP16 or FP32 from Q6; per-batch `Y` construction; existing kernels generalised with a batch index | A1, Q5, Q6 | L2 at B ∈ {1, 8, 32}: E-step time, launches/particle, H2D bytes; VRAM use | outputs within thresholds at B=1 (identical path) and B=32 | 5–7 d |
| **A3** | **global coarse GEMM** (cuBLASLt or CUTLASS `mma.sync` sm_89, FP16 in / FP32 acc, 4M complex) over a precomputed FP16 projection library (orders 2–3); fused epilogue (#25-S1: min, exp, histogram-select adaptive_fraction with the M-P margin); radius-sorted, shell-blocked K so #20/#6 can be added later | A2, M-P | L1 G2/G3 coarse ms/particle and % of FP16 peak; L2 G2/G3 coarse timer and E-step; discarded-mass audit vs FP32 | significant-set Jaccard ≥ 0.999; discarded mass ≤ 1e-4 extra; poses within thresholds | 5–7 d |
| **A4** | **local coarse:** on-the-fly projection tiles in shared memory consumed by MMA; batches formed by sorting particles by prior pose (union-of-caps O dimension); report the wasted-work factor | A3 | L1/L2 L4/L5 coarse timer | as A3 | 4–6 d |
| **A5** | **fine pass:** regroup significant samples into (orientation block × oversampled translations × particles) MMA tiles; split-FP16 / 3×TF32 for near-FP32; per-iteration precision schedule (FP32 kernels in the final iteration) | A3 | L1/L2 fine timer at G3–L5 | fine diff2 deviation ≤ 1e-4 nats median and ≤ 0.05 max (split precision); outputs within thresholds | 5–7 d |
| **A6** | **wavg GEMM** (W[O×T]·phase-matrix or NUFFT form) fused with BP (#25-S2), reusing Q3's atomics; **#29 binned BP** if M-S says go | A4, A5, Q3 | L1/L2 storeWeightedSums timer; BP scatter count | backprojector delta ≤ 1e-5 rel; outputs within thresholds | 4–6 d |
| **A7** | shape-specialised variants (#25-S3: AOT bucket table keyed on `(coarse/current size, T, precision)`; NVRTC optional) + CUDA Graphs per batch (#25-S4) | A6 | L2 all regimes: launches/particle, CPU time, E-step | bit-identical to A6 up to FMA order | 4–6 d |

### Gated algorithmic items
| ID | content | gate / deps | test / report | acceptance | effort |
|---|---|---|---|---|---|
| **B1** | C3 polar ψ-FFT global coarse pass (per-angular-frequency GEMM + 1D iFFT over ψ) | M-C3 go; A3 | L1/L2 G2/G3 coarse timer | significant-set recall ≥ 0.999; poses within thresholds | 5–8 d |
| **B2** | C1 Shannon (support) box: crop the masked particle to D′ = D + 2·delocalisation(res) + edge; resample references; σ² rescaling; M-step stays on the full box | A2 | L2 all regimes, all stages | poses/maps within thresholds; σ² consistent | 3–5 d |
| **B3** | C2 reference-PCA subspace, coarse only (local bases per cap) | M-C2 go; A4 | L2 L4/L5 coarse | as B1 | 5–8 d |
| **D1** | #28 subset warm-start in auto-refine: state-based subset schedule (5→20→100 %, 100 % before local searches), per-particle "has pose" flag, uncertified catch-up (global coarse pass under the current reference, keep the union of high-mass cells), convergence stats over aligned particles, stratified subsets. **Can start in Phase 1 on today's kernels** | — (better with A3/B1) | **L2-style:** global phase on a 10–20 % subset from job019 checkpoints, then catch-up on held-out particles. Report catch-up time per newcomer, newcomer pose error vs job019, fraction of newcomers whose true pose lies inside the retained union, FSC vs a full-data global phase. Then L3 | L3 within 0.05 Å of baseline; ≥ 99.5 % of newcomers' true pose retained | 10–15 d |
| **D2** | WP-SCHED (#5 + #21 + R2) | M3 go; same owner as D1 | L3 iterations and wall time | resolution unchanged within noise | 5–7 d |
| **E1-proto** | #20 on the **existing** kernels (radius-sorted permutation, per-block launches, survivor compaction), flag `--bnb {off,det,prob}`. Gives real det-vs-prob timings before cluster A lands | M1-BB go | L1 + L2 G2–L5: stage timers for off/det/prob; paired exact audit; pose agreement | det: 0 violations; prob: violation rate ≤ ε (at ε=1e-3); outputs within thresholds | 5–7 d |
| **E1** | #20 shell-block B&B inside the A3/A4 GEMM, both bound types behind the same flag | M1-BB go; A3/A4 | L2 G2–L5 + L3 (det and prob, 2 seeds each) | as E1-proto; L3 within 0.05 Å | 12–18 d |
| **E2** | #6/12a CTF cutoff as a per-row K limit, identical in E and M | M4 go; A5 | L2 fine timer; L3 | L3 within 0.05 Å | 4–6 d |
| **X1** | #13b VDAM warm-start spike (flags only) | — | L3 variants | report only | 3–5 d |

## 6. Effort summary (agent-days)
| block | effort |
|---|---|
| Phase 0 + P0 | 6–7 |
| Phase M | 11–13 |
| Q1–Q6 | 9–13 |
| T1–T2 | 11–17 |
| Cluster A (A1–A7) | 29–42 |
| Gated (if all go) | 47–72 |
| **Critical path** | Phase 0 → A1 → A2 → A3 → A5 → A6 → A7: ≈ 35–50 agent-days |

With 3–4 agents in parallel, MS-1 is feasible ≈ 2 weeks after Phase 0, and MS-3 ≈ 7–9 weeks.

## Related
[[04-Revision-Round-6]] · [[05-Test-Environment-Plan]] · [[00-MOC-RELION-CUDA-Optimization]]
