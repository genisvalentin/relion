---
tags: [relion, roadmap]
---
# 02 — Roadmap and work packages

## Ground rules (user directives)
- **Only code changes count towards the speedup.** Speedups are measured on L3 with the baseline layout (`mpirun -n 3`, `--j 4`, no MPS) and the baseline flags.
- **Flag changes (track S) count only if justified as new RELION defaults.** Each S item needs a justification card; until it is accepted its gain is reported separately and not counted.
- **Setup changes (track O: MPS, more ranks per GPU) are out of scope.** They are reported for information only.
- Code, architecture and heuristic shortcuts may be explored. The final-map gate is **absolute Δ ≤ 0.10 Å** versus the pinned baseline for both corrected masked FSC crossings (0.143 and 0.5). Report mean FSC and the legacy stricter gate separately; maintain matched-fixture and code/flag/setup accounting. See [[05-Test-Environment]].

## Code scheme
| prefix  | meaning                                                                                                                              |
| ------- | ------------------------------------------------------------------------------------------------------------------------------------ |
| F01–F29 | audit findings ([[00-Index]] · `Findings/`)                                                                                          |
| P0      | baseline profile; test environment is described in [[05-Test-Environment]] (legacy ENV-1…5 labels retired; see current layers below) |
| M0–M8   | Offline measurement experiment gates; defined in [[05-Test-Environment]]                                                             |
| Q       | GPU runtime: syncs, copies, allocations, caches                                                                                      |
| K       | GPU kernels                                                                                                                          |
| H       | host CPU code                                                                                                                        |
| T       | tail: M-step and MPI combine                                                                                                         |
| A       | batched tensor-core E-step cluster                                                                                                   |
| B       | particle compression                                                                                                                 |
| D       | schedule and data                                                                                                                    |
| E       | branch-and-bound / pruning                                                                                                           |
| S       | proposed default-flag changes                                                                                                        |
| O       | setup (excluded)                                                                                                                     |
| X       | spikes                                                                                                                               |
| I-nn    | issues ([[04-Backlog]])                                                                                                              |

## Status board
| code           | title                                                                                                    | finding       | status                              | result (details: [[03-Results]])              |
| -------------- | -------------------------------------------------------------------------------------------------------- | ------------- | ----------------------------------- | --------------------------------------------- |
| L1 | CUDA coarse-diff2 capture/replay (`l1bench`) | — | PARTLY DONE | first non-CC coarse call passes on G3/L5; more stages remain; see [[05-Test-Environment]] |
| P0             | baseline profile                                                                                         | —             | DONE                                | kernel shares and host hot spots              |
| M0             | NumPy E-step harness                                                                                     | F20, F24, F26 | PARTLY DONE                         | pose check passes; I07 open                   |
| Q0             | CUDA event pool for allocator deferred frees                                                             | F08           | **DONE** (merged)                   | L5 E-step −13 % (j8)                          |
| Q5             | per-particle sync/copy removal (part 1)                                                                  | F08           | **DONE** (merged)                   | syncs 63 → 17 per particle; L4 −5 %           |
| H1             | OpenMP accuracy estimation (deterministic)                                                               | —             | **DONE** (merged)                   | small                                         |
| K2             | pixel-tiled `backproject3D` + `wavg`                                                                     | F01           | **DONE** (merged)                   | kernels 13–44×; L5 E-step −14 %               |
| K1             | register-tiled coarse diff2 kernel                                                                       | F07, F24      | **DONE** (merged)                   | kernel G3 1.6×, L5 8.9×; G3 E-step −33 %      |
| H2             | fast local-search prior selection                                                                        | F16           | **DONE** (merged)                   | L5 E-step −27 %                               |
| H3             | multi-threaded FFTW                                                                                      | F27           | REJECTED                            | no gain                                       |
| K3             | coarse projection library (global searches)                                                              | F24           | PARKED                              | G3 kernel FP32 1.13×; FP16 unsafe; no L3 gain |
| D1             | subset warm-start in auto-refine                                                                         | F28           | PARKED                              | not beneficial at 4.5k particles              |
| S1             | default `--maximum_angular_sampling 0.5` + `--auto_resol_angles`                                         | F05           | PROPOSED (justification pending)    | −37 % L3 wall at matched resolution           |
| S2             | default `--maxsig 100` in auto-refine                                                                    | —             | OPT-IN scoped candidate             | baseline vs scoped iteration 2: 16.473 → 7.761 s, one L3 pair                             |
| S3             | `--auto_local_healpix_order 3`                                                                           | F05           | REJECTED as default                 | mean FSC −0.006                               |
| O1, O2         | MPS; 4–6 followers per GPU                                                                               | —             | OUT OF SCOPE                        | info only                                     |
| Q5b            | remaining Q5 items: pinned host buffers, persistent device workspace, CTF arrays on the GPU, I14/I16/I17 | F08           | **PARTLY DONE (opt-in)**           | Q5-9 coarse scratch passed single-class L2; I25/I17 in `wp/Q5-integration`; both workspace settings passed native L3                                             |
| T1             | GPU M-step + overlap of per-iteration setup                                                              | F27           | **ACCURACY REUSE VERIFIED (opt-in)**  | Accuracy stage −38.2% median across three pairs; all FSC gates pass, no established wall gain                                             |
| Q6             | particle FT/CTF RAM cache                                                                                | F16           | BETA-GAL L3 VERIFIED (opt-in)         | 3.16% median paired wall reduction on beta-gal; 30k ribosome quality pass, no gain shown (I41)                                             |
| Q1             | sm_89 fast-math phase helpers                                                                            | F25           | OPEN                                | —                                             |
| Q2 | Exact CUDA diff2 pass counts | F07 | **VERIFIED L1/L2** | `5bbf5c86`; six L2 pairs pass, no wall gain established; not integrated |
| A1–A7          | batched tensor-core E-step                                                                               | F24, F25, F29 | A1 COARSE TRACER VERIFIED (opt-in); A2–A7 gated | A1 passed live parity and G3/L5 L2; slower, not promoted                                             |
| B1–B3          | polar ψ-FFT, Shannon box, PCA subspace                                                                   | F26           | GATED (M3, M4)                      | —                                             |
| E0, E1, E2     | B&B prototype, B&B in GEMM, CTF cutoff                                                                   | F20, F06      | GATED (M1, M8)                      | —                                             |
| T2             | MPI combine ring → collective                                                                            | F03           | LOW (≈0 on one node)                | —                                             |
| D2             | schedule/convergence statistic                                                                           | F05           | GATED (M7)                          | —                                             |
| X1             | VDAM warm-start spike                                                                                    | F13           | OPEN (spike)                        | —                                             |

## Next steps (in order)
1. **Re-baseline the accounting:** L3 with `opt/int2`, baseline layout and baseline flags (code-only), plus code + S1/S2. **Complete**; measured runs are in [[03-Results]]. S1/S2 are still proposed defaults. Under the 0.10 Å gate, reconsider historically strict-gate failures without treating them as new defaults.
2. **S1/S2 justification cards:**
   - S1: show at 0.47° sampling the resolution is unchanged on this dataset and why RELION's 0.75·acc_rot rule over-refines here; ideally confirm on a second dataset.
   - S2: show `--maxsig 100` only affects iterations with broad posteriors.
   - The combined S1/S2 beta-gal comparison is replicated (three per limit). 0.5° is the strict-quality candidate (181.0 s median); 1.0° is the faster relaxed-gate candidate (169.0 s, strict failure). Both remain experimental. The user accepted EMPIAR-10028 (30k) and EMPIAR-10097 (50k) as transfer fixtures without requiring near-3 Å. Both baselines are verified (I34): 3.7799 Å and 4.7588 Å at FSC 0.143 respectively. The HA baseline only reached 0.9375°, so 0.5° is not by itself evidenced to bind there; verify actual engagement in each candidate. The combined 0.5° ribosome screen ran 11.3% faster but failed the FSC 0.5 gate (+0.17492 Å; I35). The scoped cap alone likewise failed FSC 0.5 (+0.17627 Å) with only 2.88% less wall time and unchanged finest sampling (I36). Isolated S1 also failed FSC 0.5 (+0.18057 Å) and took 43.65% longer (I45). Reject all three tested variants for this fixture; do not promote these heuristics. Code-only work is separate.
3. **Profile the fixed per-iteration overhead** with ncu/nsys now that counters work (expectation setup, accuracy estimate, M-step, write): ≈28 % of the optimised run. T1 instrumentation resolved the fixed-stage budget in the pinned n3/j4 run. Rank-1 nominal-projection reuse is verified opt-in for beta-gal (9ac12356); confirm repeatability and wider modes before promotion; the inverse FFT scope was only 4.60 s and is nested within reconstruction. See [[03-Results]].
4. **Q5b** (host latency still exposed at the baseline layout without MPS). The bounded Q5-9 coarse scratch slice is verified opt-in for G3/L5; I25 and I17 are combined at `857f12cf` on `wp/Q5-integration`, separate from `opt/int2`. Fixed-layout L3 passed with workspace off and on; no wall gain established, so workspace stays opt-in. Q5-6d fine-to-weighted-sums upload reuse is verified opt-in at L2 (I30), with no cross-particle caching or measurable timing gain; MPI L3 not tested. I14/I16 passed separate qualification and are combined at `d85bcfdf` on `wp/Q5-correctness` (I42); native combined beta-gal L3 and all three 2D masking smokes passed; no default branch change. First pinned-host candidate (I43) is the Fourier-image D2H readback, which already waits on its producer stream. All three production readbacks passed byte parity, but six L2 timing blocks per regime showed no repeatable gain from pinning over pageable reuse. Keep opt-in; no blanket `AccPtr` pinning. S2 restart/override is verified on CUDA MPI; the S1/S2 sweep is separate.
5. **ncu-guided kernel pass:**
   - K1 is at ≈34 % of FP32 peak, issue/latency bound (SM 58.6 %, L1 44.9 %);
   - L5 `diff2_fine` counters verified (I38): eight-block launches have low occupancy and more long-scoreboard than barrier stalls. Two SASS captures identify the hottest stall PC as a 3D texture consumer. Reusing the existing packed texture passed fine-score parity and L2 on `wp/I38-fine-tex2` but showed no repeatable wall gain. Keep opt-in; no default change. Tiled BP/wavg captures provide geometry controls.
6. **A1 coarse tracer verified, opt-in only:** keep `89060e49` as a numerical reference, not a speedup or default change. Before A2 implement its Q5b workspace/sync and Q6 input-cache prerequisites; reduced precision remains M2-gated.

## Work-package cards (open items)

Measurement gates M0–M8 and test layers L0–L3 are defined in [[05-Test-Environment]]. Do not use legacy ENV-1…5 labels; they are retired. A1’s initial CUDA coarse slice is verified on G3/L5; A2+ have not started.
- **Q5b** — follow `testbed/reports/Q5-sync-inventory.md` items Q5-3 (pinned per-thread host arena), Q5-5, Q5-6b–f, Q5-7, Q5-8, Q5-9 (persistent per-thread device workspace), Q5-10, plus I14/I16/I17. Bitwise-equal outputs. Measure L2 at j4 and L3 at n3 j4 without MPS.
- **T1** — profile and reduce redundant work in `MlOptimiser::calculateExpectedAngularErrors` first. Defer larger redesigns until justified: port `BackProjector::reconstruct` (`backprojector.cpp:1382-1810`) to cuFFT with the volume resident on the GPU; overlap `expectationSetup` (reference FT + projector upload) and the accuracy estimate with the M-step. Acceptance: map relative difference ≤ 1e-4 vs CPU; L3 within the rule.
- **Q6** — the bounded ordinary 2D CTF cache stays opt-in; ribosome live counters confirm stale grids exhaust the key cap (I44). Pilot retention scoped to the active Fourier grid without raising the caps; prepared FTs depend on evolving pose offsets, normalization and masking. Do not memoize them by particle ID alone. Use [[F16-Particle-FT-Cache]] for cache keys, parity checks and prerequisites for A2.
- **L1 capture/replay** — opt-in source capture on branch `wp/L1-capture` (commit `1cff3ffb`) plus testbed harness `l1bench/`. Captures the first non-CC CUDA coarse diff2 call for 2D particle data / 3D projector; G3 and L5 replayed. Remaining: fine diff2 and other stages only as needed. See [[03-Results]] and [[05-Test-Environment]].
- **A1–A7** — [[F24-TensorCore-GEMM-Batching]] owns numerical/batch design; [[F25-Specialization-Fusion-Graphs]] owns native build, dispatch and resource lifetime. A1 FP32 algebra and dispatch contract → A2 batched driver, whitened cache and shape/VRAM telemetry → A3 generic-shape Ada global GEMM (4M complex, FP16/FP32 only after M2) → A4 local tiles → A5 fine MMA → A6 wavg/BP (F29 binning only after M5) → A7 measured common-shape AOT, optional one-time JIT for demonstrably hot misses, independently gated graphs. Dispatch per iteration/pass/optics group on the actual working Fourier extent; no iteration-index compilation, mandatory JIT, or scientific padding. Restrict only internal tile capacities; do not change extraction size, active Fourier windows, or final pass. A hardware-optimal scientific-window allowlist is a separate, profiling-gated schedule experiment, excluded from A accounting. See I22–I23 in [[04-Backlog]] for the promotion gates.

## Links
[[00-Index]] · [[03-Results]] · [[04-Backlog]] · [[05-Test-Environment]] · [[01-Architecture]]
