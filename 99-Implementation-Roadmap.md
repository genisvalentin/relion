---
tags: [relion, cuda, optimization, roadmap]
status: proposed
impact: high
risk: medium
files: []
---

# 99 — Implementation Roadmap

> [!warning] Revision round 6 (2026-11-21)
> **Superseded by [[06-Revised-Roadmap-and-Work-Packages]].** Lines crediting the withdrawn tiering are obsolete.


Phased plan for the 10 findings in [[00-MOC-RELION-CUDA-Optimization]], sequenced by risk/effort so each phase is independently verifiable before the next begins. All phases require a baseline capture first (see Verification Protocol).

## Phase 0 — Baseline Capture (prerequisite for every phase)

1. Build RELION at the audited commit (`afdd81670886e26362bd9d6d006f3e06ab481765`) with `-DCUDA=ON`, `-DCMAKE_BUILD_TYPE=Release` (no `DEBUG_CUDA`).
2. Run a fixed 2-class 3D auto-refine job on a standard EMPIAR test dataset with `--split_random_halves`, `-j <N>`, `--gpu`, pinned RNG seed.
3. Record: wall-clock per iteration, `nsys`/`ncu` kernel timeline, final FSC curve (0.143 criterion), final `wsum_model` checksum, `exp_local_Mweight` checksum for a fixed particle.
4. Archive all of the above as the regression baseline for every phase below.

## Phase 1 — Quick Wins (low risk, low-medium effort, no algorithmic change)

| Finding | Action |
|---|---|
| [[T2-Two-Pass-Redundant-CTF-Eval]] | Pre-warm fine-size CTF/Minvsigma2 before the two-pass loop |
| [[T2-AoS-Metadata-PCIe-Scatter]] | Re-enable `AccPtrBundle` consolidation for `IndexedDataArray`/`FPCMasks`; drop unused `rot_id` transfer |
| [[T1-Diff2-Kernel-Memory-Layout]] (Fix B only) | Correct `ceilfracf` off-by-one |
| [[T1-Mixed-Precision-Feasibility]] (fast-math only) | `__sincosf` in `translatePixel`; `__frsqrt_rn` in CC-score path |

**Verification**: bit-exact or <=1 ULP match against Phase 0 baseline on `wsum_model` and `exp_local_Mweight`; FSC curve unchanged; `nsys` timeline confirms removed redundant work.

## Phase 2 — Medium Refactors (medium risk, medium effort, localized to kernel/stream code)

| Finding | Action |
|---|---|
| [[T1-Stream-Sync-Bottlenecks]] | Replace double-barrier `cudaStreamSynchronize` pattern with `cudaEventRecord`/`cudaStreamWaitEvent`; remove line-1373 sync per source comment |
| [[T1-Diff2-Kernel-Memory-Layout]] (Fix A, C) | Transpose shared-memory layout to remove bank conflicts; activate CUB `BlockReduce`/warp-shuffle instead of global atomics |
| [[T1-Backprojector-Atomic-Scatter]] (Strategy A) | Warp-reduce before global atomic in `wavg.cuh` |
| [[T2-Async-MPI-Allreduce-Overlap]] | `MPI_Iallreduce` + CPU overlap window, gated behind `MPI_VERSION >= 3`, with blocking fallback |

**Verification**: run RELION's test suite (`make test`) plus the Phase-0 refinement job on 2-8 MPI ranks; confirm FSC curve within stochastic variation; profile with `ncu` to confirm reduced stalls/bank-conflict metrics; confirm no deadlock under MPI overlap (audit all calls inside the overlap window for hidden collectives).

## Phase 3 — Major Algorithmic Changes (higher risk, higher effort, changes search behavior)

| Finding | Action |
|---|---|
| [[T3-Per-Particle-CTF-Envelope-Fourier-Cutoff]] | Per-particle coherence-envelope Fourier-shell cutoff, applied identically in E and M (not the retracted CTF-zero model); requires per-particle (not per-optics-group) sizing refactor — see note for required refactor |
| [[T3-Per-Particle-Adaptive-Budget-and-Convergence]] | Certified support reuse (provable-mass-bound certificate, not stale pose freeze/throttle) + quality-aware convergence-statistic exclusion; requires persistent per-particle support store and model-history ring — see note for required refactor |
| [[T3-Freezing-and-Giving-Up-Null-Component]] | **REVISED (round 5)**: the round-4 null-hidden-value mechanism was withdrawn (it special-cased M-step accumulation by particle behavior — see MOC round-5 consolidation note); "giving up" requires NO refactor beyond R1 and #20 (the Need-Based Sampling Gate) — it is simply those two mechanisms at their certified limit |
| [[T3-Need-Based-Sampling-Gate-Branch-and-Bound]] | New round-4 mechanism: per-particle, per-hidden-value, per-shell-block branch-and-bound replacing the fixed two-pass structure entirely; requires a generic block-tiled sparse (sample, block) evaluator and a persistent GPU work queue — this is the single largest required refactor in the vault, flagged explicitly as not optional |
| [[T3-Contribution-Weighted-Convergence]] | New round-4 mechanism: kappa-weighted convergence statistic + exact per-shell FSC-change certificate, superseding the Part A/R2 binary exclusion; requires a per-particle accumulator in the existing weighted-sum pass and retaining previous half-maps for the FSC-change bound |
| [[T3-Certified-Partial-Shell-Bound-Pruning]] | Certified partial-shell lower-bound pruning (provable discard-mass bound, replaces the withdrawn unbounded prior-gated skip) + exact partial-sort selection + pdf_direction-aware extension (absorbs the former direction-dependent-cutoff proposal); requires radius-sorted pixel layout and two-stage diff2 kernels — see note for required refactor |
| [[T3-FSC-Driven-Angular-Schedule]] | FSC-slope plateau detector replacing static iteration counters; add `--fsc_plateau_window`, `--fsc_plateau_slope`; confirmed sound by EM/MAP framework audit, no revision needed |
| [[T1-Backprojector-Atomic-Scatter]] (Strategy B/C/D) | Warp-convergent aggregation or staging-buffer restructure of `BP.cuh`/`wavg.cuh` (only if Phase 2 Strategy A is insufficient) |

> **EM/MAP framework audit (added after a dedicated review explicitly asked to check whether Tier-3 proposals invalidate RELION's Bayesian maximum-likelihood framework):** four of the five active Tier-3 findings were found to introduce uncontrolled bias into the M-step estimate as originally drafted (stale/point-mass posteriors reaching `wsum_model`, or "upper bounds"/cutoffs with no provable mass guarantee) and have been revised to carry a provable discard-mass bound analogous to RELION's own existing `adaptive_fraction` mechanism — see each note's "Why the original version was withdrawn (framework audit)" section. Only [[T3-FSC-Driven-Angular-Schedule]] was confirmed sound without revision, since it governs WHEN the search grid is refined, never HOW posteriors are computed. **Phase 3 must not proceed on any revised note until its required refactor (radius-sorted pixel layout, two-stage diff2 kernels, persistent per-particle certificate storage, per-particle rather than per-optics-group sizing) is actually implemented — these are not optional hardening, they are the mechanism that makes the proposal framework-preserving at all.**

**Verification** (mandatory for every Phase 3 item):
1. Full gold-standard auto-refine run (`--split_random_halves`) on at least 2 independent test datasets (one high-SNR, one high-defocus/low-SNR) against the Phase-0 baseline.
2. FSC curve (0.143 criterion) must match baseline within noise — no inflation. Specifically check for divergence near Nyquist, where pruning/truncation heuristics are most likely to bias results.
3. Confirm no cross-halfset information leakage by instrumenting `getFourierTransformsAndCtfs`'s halfset assertion (`src/ml_optimiser.cpp:5885-5892`) remains intact and unreached-by-violation in test logs.
4. A/B benchmark: iterations-to-convergence and wall-clock vs. baseline on both datasets.
5. New CLI flags default to current (pre-patch) behavior so patched builds are opt-in and backward compatible.

## Benchmark Tooling

- `nsys profile --trace=cuda,mpi,osrt` around `expectation()` for kernel/stream timeline (Tier 1/2 phases).
- `ncu --set full` on `cuda_kernel_diff2_coarse`, `cuda_kernel_wavg`, `cuda_kernel_backproject3D` for occupancy, bank-conflict, and atomic-contention metrics (Tier 1).
- `mpiP` or Darshan-style MPI profiling around `combineAllWeightedSums()` for Allreduce wait-time breakdown (Tier 2).
- RELION's built-in `--rbf` / postprocess FSC tools for all Tier 3 gold-standard verification.

## Related Notes

- [[02-Tier3-Design-Doc]] — the detailed, implementation-ready spec for every Phase-3 Tier-3 item below (build phasing, shared infrastructure, pseudocode, validation); read it before starting any Tier-3 implementation work
- [[00-MOC-RELION-CUDA-Optimization]]
- [[01-Architecture-and-Call-Graph]]


## Aggregate Speedup Estimate for a 500,000-Particle Ribosome Refinement (Illustrative, UNVALIDATED)

> Added in response to: "What is the estimated speed up for a refinement with 500000 ribosome particles, if I implement all these optimizations?" This is a structured estimate derived from the static code audit above, NOT a measurement. No profiling (`nsys`/`ncu`/wall-clock) has been run against this or any dataset as part of this audit. Treat every number below as a starting hypothesis for the Phase 0 baseline protocol (above), not a commitment.

### Why ribosomes specifically shift the estimate

- **No point-group symmetry (C1)**: the full angular search space is in play every iteration, unlike symmetric particles where RELION's existing symmetry-aware sampling already prunes most of the sphere. This means findings #4/#11/#12/#14 (orientation-space pruning/tiering) have more raw search space to cut, likely yielding an above-typical relative gain here.
- **Large particle mass / high intrinsic SNR**: ribosomes typically align with high confidence once a decent reference exists, so a larger-than-typical fraction of particles should reach the "stably converged" tier ([[T3-Per-Particle-Adaptive-Budget-and-Convergence]], [[T3-Per-Particle-Adaptive-Budget-and-Convergence]]) within the first several iterations — favoring #11/#12/#14.
- **Large box size** (ribosomes are commonly boxed well above 300 px for near-atomic resolution): per-orientation kernel cost (diff2/wavg/backprojection) and per-class M-step gridding-correction cost ([[T2-VDAM-Gradient-Descent-Ideas-for-Auto-Refine]] finding (a)) both scale with box size, so Tier-1 kernel fixes and the M-step gridding reduction matter more in absolute terms than for a small particle.
- **500,000 particles, multi-GPU/MPI scale**: squarely the regime Tier 1/2 CUDA/MPI findings target; VDAM's documented small-dataset weakness (finding #13's caveat) is not a concern at this scale, but finding #13(b)'s own MPI-scaling caveat still applies and is excluded from the core estimate below.

### Assumed baseline time breakdown (typical, NOT measured for this dataset)

| Bucket | Share of wall-clock | Findings that act on it |
|---|---|---|
| E-step CUDA kernels (diff2/wavg/backprojection dispatch + sync + per-orientation work) | 65% | #1, #2, #4, #6, #7, #8, #9, #10, #11, #12, #14 |
| M-step reconstruction (gridding correction, per class) | 12% | #13(a) |
| MPI communication (`Allreduce`, job dispatch, not overlapped today) | 8% | #3 |
| Host-side per-particle CPU prep (CTF/Minvsigma2, metadata) | 7% | #2, #9 |
| Disk I/O + redundant per-iteration FFT | 8% | #15, #16 |

### Per-bucket speedup range if all applicable findings are correctly implemented

| Bucket | Conservative | Moderate (best estimate) | Optimistic |
|---|---|---|---|
| E-step kernels | 2.0x | 3.5x | 5.0x |
| M-step reconstruction | 1.5x | 2.5x | 3.5x |
| MPI communication | 1.3x | 1.8x | 2.5x |
| Host CPU prep | 1.3x | 1.6x | 2.0x |
| I/O + FFT cache | 1.5x | 2.5x | 4.0x |

### Composed overall estimate (Amdahl's-law weighted combination, not naive multiplication)

`new_time = sum(bucket_share / bucket_speedup)`, `overall_speedup = 1 / new_time`:

- **Conservative: ≈1.7x**
- **Moderate (best estimate): ≈2.8x**
- **Optimistic: ≈4.0x**

**Explicitly excluded from this range** (treated as stretch/upside, not core estimate, per each finding's own stated risk level):
- [[T2-VDAM-Gradient-Descent-Ideas-for-Auto-Refine]] finding (b) — VDAM-style growing-subset warm-start inside gold-standard auto-refine. If validated to scale well at 500k particles/multi-GPU (unverified — that note's own Gold-Standard/Validation sections flag this as needing a dedicated MPI-scale benchmarking spike before any commitment), it could stack an additional 1.3-2x on top of the early, far-from-convergence iterations specifically, pushing the optimistic ceiling toward roughly 5-6x overall. Do not plan around this until measured.
- [[T3-Per-Particle-Adaptive-Budget-and-Convergence]]'s optional soft particle down-weighting/removal sub-feature — explicitly off-by-default and out of scope for a speedup estimate; it is a quality/curation feature, not a performance one.

### What would make this a real number instead of an estimate

Run the Phase 0 baseline protocol above on the actual 500,000-ribosome dataset (fixed 2-class auto-refine job, `nsys`/`ncu` kernel timeline, wall-clock per iteration) **before implementing anything**, to replace the assumed bucket percentages with measured ones — the single biggest source of uncertainty in the estimate above is not the per-finding speedups (each is individually argued in its own note) but the *relative size of the buckets*, which is dataset- and cluster-configuration-specific and currently assumed from typical GPU-accelerated RELION behavior, not measured for this user's actual setup.


## Addendum (2026-11-21): user strategies A/B/C

See [[03-Speedup-Synthesis-10x]] for the build order. In short: profile, then offline numerical spikes, then arch-native builds and fused epilogue, then a GPU-resident INT8/FP16 particle cache, then the batched tensor-core coarse pass, then polar ψ-FFT and the Shannon box, then fine/wavg GEMM with a precision schedule, then a GPU M-step, then the Tier-3 certified items.
