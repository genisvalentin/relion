---
tags: [relion, optimization, review, revision]
status: current
---
# 04 — Revision Round 6: Consolidated Verdicts for All Findings (Tiers 1–3)

**Method.**
- Three reviewers checked every note against the source at `afdd816`:
  - `cuda` route: Tier 1 and Tier 2;
  - `deep` route: Tier 3 and the design doc.
- Full reports are in `_review/T1-review.md`, `_review/T2-review.md` and `_review/T3-review.md`.
- The lead architect spot-verified the load-bearing corrections:
  - `USE_MPI_COLLECTIVE` gating (`ml_optimiser_mpi.cpp:2048`, `CMakeLists.txt:243,249`);
  - default grid perturbation `--perturb 0.5` (`ml_optimiser.cpp:735`);
  - the `--fast_subsets`/`--auto_refine` guard;
  - the CTF division in the GPU path.

This note is the **authoritative status** of every finding. Older notes keep their content, but where they conflict with this table, this table wins.

## 1. Headline changes

1. **Tier 3 is unproven and mostly small.** None of the Tier-3 speedups is backed by measurement. The deep review's crude SSNR model puts most of them well below "High".
   - **Rule:** no Tier-3 code is written before **Phase M**, the L0 measurement experiments M1–M5 (`_review/T3-review.md` §13).
   - R1 (certified support reuse) is **unsound as specified**:
     - RELION perturbs the sampling grid every iteration (`--perturb 0.5` default) and re-centres local windows, so the "excluded set" contains poses never evaluated;
     - its drift bound misses scale and norm-correction drift.
   - R1 is parked behind M2.
2. **The "algorithmic ×1.5–2.5" factor in [[03-Speedup-Synthesis-10x]] is withdrawn.**
   - Certified pruning (#4/18, #20) can only save coarse-pass work. After #24 the coarse pass is about 6–9 % of the remaining time, so it cannot deliver the fine-pass or wavg savings it was credited with.
   - The algorithmic factor now comes from:
     - #28 subsets: ×1.3–1.6 on the E-step;
     - schedule tuning WP-SCHED: 0–15 % fewer iterations.
   - See the revised model in [[06-Revised-Roadmap-and-Work-Packages]] §1.
3. **#24 certified FP16 margin corrected.**
   - The deterministic bound `2u·Σ|Y||P|` is ~√N times larger than the RMS error (≈1.5–16 nats, not 0.02–0.07).
   - It omits the FP32-accumulation term.
   - It is invalid under the 3M complex-multiply trick.
   
   New policy:
   - use **4M complex products**;
   - choose the margin from the L0 precision experiment (M-P), as either a statistical margin `k·σ_tile` or the deterministic bound, whichever M-P shows preserves the significant set;
   - **audit the discarded mass** at L2.
   
   FP16 itself remains sound for the coarse pass.
4. **#28's newcomer catch-up is not certified.** Descending across HEALPix orders is not #20's shell-block branch-and-bound (G2 already showed per-cell holds are not certifiable). The catch-up is a coarse-to-fine **heuristic of the same kind as RELION's own adaptive oversampling**, protected by:
   - retaining the union of all high-mass cells;
   - the local-search window;
   - ≥2 full-data iterations.
   
   **#28 therefore no longer depends on #20.** It can be built on today's kernels and gets cheaper with #24/C3.
5. **#3 targets dead code.** The quoted `MPI_Allreduce` is compiled only with `USE_MPI_COLLECTIVE`, which is defined for SYCL and ALTCPU builds only. CUDA builds use a **blocking O(#ranks) ring** of Send/Recv (`ml_optimiser_mpi.cpp:2066-2160`). The packed message is **~1.6 GB per class at box 256** (6.2 GB at 400, 21 GB at 600), not 50–400 MB. A 2-rank job does no combine at all (`:2045`).
6. **#2's "redundant CTF recompute" is not redundant within an iteration.** The real waste is the per-iteration particle FFT, which is #16/#26-C4 territory. #2 is merged into #16.
7. **New durable bottleneck after #24: wavg + backprojection**, at 30–42 % of remaining time. Backprojection is never a GEMM. A new idea, **#29 orientation-binned backprojection**, is added (§3).

## 2. Consolidated verdict table

| # | finding | verdict (round 6) | revised stage speedup (model) | measure first | depends on / coupled with |
|---|---|---|---|---|---|
| 1 | BP / wavg atomics | **SPLIT.** BP warp-aggregated atomics KEEP (durable). wavg warp-reduce optional interim (dead after #24 wavg-GEMM) | BP 1.2–2× (if atomic-bound); wavg 1.5–3× | ncu on BP | BP independent; wavg → #24 |
| 2 | two-pass CTF recompute | **MERGED into #16** (misdiagnosis) | ~0 standalone | — | #16 |
| 3 | blocking combine | **REVISE:** ring → `MPI_Allreduce`/`Iallreduce` + overlap | combine 2–5× multi-node; ≈0 on 1 node | ≥3 ranks | pairs with #27 |
| 4/18 | certified partial-shell pruning | **SUPERSEDED:** A′ → #20, exact partial-sort B → #25 | ≈0–5 % of coarse | M1 | — |
| 5 | FSC-driven angular schedule | **REVISE + MERGE into WP-SCHED** | 0–8 % wall | M3 | #21, R2 |
| 6/12a | CTF-envelope Fourier cutoff | **REVISE** (delocalisation/mask model; M-step information loss) | 5–20 % of fine pass (delocalisation); ≈0–3 % (coherence) | M4 | #24 per-row K limit, C1 |
| 7 | diff2 coarse memory layout | **SPLIT:** ceilfracf fix KEEP (trivial); bank/reduce fixes SUPERSEDED by #24 | ≈1 % / 1.2–1.5× interim | — | — |
| 8 | stream syncs | **KEEP as enabler** (event ordering) | 10–20 % at small boxes | — | prerequisite of #24, #25-S4 |
| 9 | AoS metadata PCIe | **SUPERSEDED by #24** (free clean-ups only) | <1–2 % | — | — |
| 10 | mixed-precision note | **SUPERSEDED by #24**; fast-math remainder → #25 | — | — | — |
| 11/12b/14/17 R0/R1/R2 | adaptive budget, certified reuse | R1 **REVISE (major), park; DROP if M2 fails**. R0 DROP unless R1 is built. R2 → WP-SCHED | 0–5 % | M2 | — |
| 13a | fewer gridding iterations | **KEEP as fallback** only if #27 slips | M-step 3–5× (CPU) | — | alternative to #27 |
| 13b | VDAM warm-start | **KEEP as optional spike** (citations corrected) | unmeasured | spike | independent |
| 13c | smart subsets | **MERGED into #28** | — | — | #28 |
| 15 | multi-resolution stacks | **DROP** (subsumed by #26-C4) | — | — | — |
| 16 | particle FFT cache | **KEEP Step 1** (RAM cache; prerequisite for C4); Step 2 (on-disk mode-4) deprioritised | prep 5–10× | — | before #24-A2 |
| 19 | freezing / giving up | **ARCHIVE** (no mechanism; remove the in-run quarantine wording) | 0 | — | — |
| 20 | shell-block branch-and-bound | **REVISE + BENCHMARK both bound types** (user decision): deterministic (slack ∝ √N_R, noise) vs high-probability under RELION's Gaussian likelihood (slack ∝ √E_R + k). The 0–15 % estimate applied to deterministic bounds only. Prototype on current kernels (E1-proto), then build inside #24 | det: 0–15 % of coarse; prob: potentially several × on global coarse plus fine-child pruning (unmeasured) | **M1-BB first** ([[T3-BnB-Deterministic-vs-Probabilistic-Bounds]]) | #24 (final form) |
| 21 | contribution-weighted convergence | **REVISE** (re-tune S1; S2 → exact ΔFSC RELION already has; drop S3) → WP-SCHED | 0–15 % fewer iterations | M3 | #5, #28 |
| 22 | defocus cohort | A → #20; B DROP (model change); **ARCHIVE** | ≈0 | M1 | — |
| 23 | per-particle HEALPix | **ARCHIVE** | 0 | — | — |
| 24 | tensor-core GEMM diff2/wavg + batching | **KEEP (headline);** margin policy corrected; Ada path = `mma.sync`/cuBLASLt (no wgmma); order-4/5 libraries do not fit 8 GB → on-the-fly tiles | coarse 8–25× (global), 5–15× (local); fine 3–6×; wavg 2–4× | M-P | #25-S1/S3, #8, #16 → C4 (together) |
| 25 | specialization / fusion / graphs | **KEEP as enabling layer** (S1 epilogue, S3 variants required by #24; S5 Hopper slice untestable here) | weights/sync 3–5×; +15–30 % current kernels | — | #24, #8 |
| 26 | compression C1–C4 | **KEEP;** C2/C3 gated on L0; C4 with #16 | C1 1.5–3×; C3 5–20× global; C2 2–5× (if low rank); C4 prep 5–10× | M-C2, M-C3 | #24, #16 |
| 27 | GPU M-step | **KEEP** (possibly 20–50 % of time at box 256 single-GPU; dominant at 400–600) | M-step 5–20× | P0 profile | pairs with #3 |
| 28 | subset warm-start | **KEEP, REVISED:** catch-up is a heuristic, not certified; no #20 dependency | E-step ×1.3–2 | L2 catch-up test | WP-SCHED shares code |
| 29 | **NEW:** orientation-binned backprojection | **PROPOSED** (see §3) | BP ÷ sharing factor s (unmeasured) | M-S | #24 batching |

**Archived** (banner added, kept for history): Tier-3 stubs #4, #6, #11, #12, #14, #17, #18 (redirect notes), plus #19, #22, #23 and R0.

## 3. New idea #29 — orientation-binned backprojection (exact)

- Backprojection is linear, and within one iteration **all particles share the same perturbed sampling grid**: the perturbation is drawn once per iteration.
- For particles in a batch that share a significant (orientation, class), first accumulate their CTF-weighted, translation-weighted 2D images into one per-orientation 2D buffer: `Σ_b c_b·Σ_t w(b,o,t)·s_t X_b`, plus the matching `Σ_b c_b²·w` weight image. That is a GEMM-like dense accumulation.
- Then **backproject once per distinct orientation** instead of once per (particle, orientation).
- **Exact by linearity.** It turns BP's 3D atomic scatter (the post-#24 bottleneck) into dense 2D accumulation plus fewer scatters.
- **Gain** is the sharing factor `s = #(particle, orientation) pairs / #distinct orientations` within a batch. It is high in global/early iterations (broad posteriors) and low in late local searches, unless batches are formed by **sorting particles by prior pose**, which A4 does anyway.
- **Measure `s` first** (experiment M-S, from L1 captures of significant sets). Go/no-go: ≥3× fewer BP scatter operations in at least one regime.

## 4. Errata applied to notes (banners added)
- [[T2-Async-MPI-Allreduce-Overlap]] and [[01-Architecture-and-Call-Graph]]: the CUDA build uses the ring reduction; message size 1.6 GB/class at box 256.
- [[T1-TensorCore-GEMM-Diff2-Batched-Particles]]: margin correction; 4M not 3M; Ada constraints.
- [[T2-Subset-Warm-Start-Growing-Particle-Set]]: catch-up uncertified; #20 dependency removed; "join at order 4" wording fixed to "100 % before local searches".
- [[T2-VDAM-Gradient-Descent-Ideas-for-Auto-Refine]]: three citation errors (`_review/T2-review.md` §13).
- [[03-Speedup-Synthesis-10x]] and [[99-Implementation-Roadmap]]: superseded by [[06-Revised-Roadmap-and-Work-Packages]].
- [[02-Tier3-Design-Doc]]: to be rewritten as v2 after Phase M. It has off-by-one section references, is missing #5/#22/#23, and contradicts the E-step-only rule (in-run quarantine).
- Line-number drift in #1, #7, #10, #15, #16 is listed in `_review/T1-review.md` (no semantic change).

## Related
[[00-MOC-RELION-CUDA-Optimization]] · [[06-Revised-Roadmap-and-Work-Packages]] · [[05-Test-Environment-Plan]]
