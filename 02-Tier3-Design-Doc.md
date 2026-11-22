---
tags: [relion, cuda, optimization, tier-3, design-doc]
status: ready-for-implementation
owner: software-architect
---

# Tier 3 Design Doc: Per-Particle Adaptive Compute Allocation for `relion_refine_mpi`

> [!warning] Revision round 6 (2026-11-21)
> **To be rewritten as v2 after Phase M** (`_review/T3-review.md` §12).
> - R1 is unsound as specified: grid perturbation and drift-bound gaps.
> - The in-run quarantine contradicts the E-step-only rule.
> - Section references are off by one, and #5/#22/#23 are missing.
> - Build order: [[06-Revised-Roadmap-and-Work-Packages]].


> Implementation specification synthesizing the 7 active Tier-3 findings in this vault (`[[00-MOC-RELION-CUDA-Optimization]]`, findings #4/#5/#6/#11/#12/#14/#17/#18/#19/#20/#21 as consolidated). Written to be implementable without re-reading the individual notes, though each mechanism's full derivation remains there for reference. All code citations verified against `3dem/relion` @ `afdd81670886e26362bd9d6d006f3e06ab481765`.

## 1. Purpose and why Tier 3 is the highest-leverage tier

Tier 1 (CUDA kernel-level) and Tier 2 (algorithmic/MPI) findings in this vault optimize *how fast* RELION does the work it currently does. Tier 3 optimizes *how much work it needs to do at all*, per particle, per iteration — and the governing insight across every Tier-3 finding is the same: **RELION currently gives every particle the same box size, the same orientation-search width, and the same iteration budget, regardless of what that particle's own data can actually support.** A particle whose image is sharp and distinctive needs far less search than one that's ambiguous; a particle that's badly out of focus can't inform high-resolution shells no matter how much compute is thrown at it; a particle whose pose has been stable for ten iterations doesn't need to re-search the whole orientation grid an eleventh time. None of this is exploited today. Tier 3 closes that gap, and because the gap scales with dataset size and iteration count (not with any fixed kernel overhead), it is where the largest share of total wall-clock time is recoverable.

## 2. The governing principle (read this before changing anything below)

Every mechanism in this document was independently audited against RELION's Bayesian maximum-likelihood (EM/MAP) framework, and four of the original drafts failed this audit and had to be rebuilt. **Any future change to these mechanisms, or any new Tier-3 mechanism, must satisfy all three checks below before being implemented:**

1. **Fresh posteriors only.** Every weight/posterior that reaches the M-step (`wsum_model` accumulation, `storeWeightedSums`) must be recomputed under the CURRENT iteration's model. Never reuse a stale posterior computed under an older reference, noise estimate, or grid.
2. **Identical likelihood per hidden value.** Every hidden value (orientation × translation × class) of every particle must be scored under the same likelihood function. A per-particle *forward-model* term (like the CTF itself) is allowed only if it is fixed from metadata before the E-step starts and applied identically in the E-step and the M-step — never a behavior-dependent model change.
3. **Provable discard-mass bound.** Any sample, class, or direction excluded from full evaluation must carry a mathematically provable bound on how much probability mass could have been discarded — the same guarantee shape as RELION's own existing `adaptive_fraction` mechanism (`src/ml_optimiser.cpp:8131-8186`, which already guarantees ≥99.9% of computed mass is retained). A heuristic threshold with no such bound is not acceptable, no matter how well-intentioned.

**The single sentence to keep in your head while implementing:** these mechanisms may only change *how much search effort* goes into finding a particle's pose, and *when the run decides it's done* — never *what a particle, once searched, contributes to the reconstructed map*. If an implementation detail would make the backprojection or the noise/signal accumulation depend on a particle's own search-effort history, it's wrong, no matter how clean the resulting code looks.

## 3. Explicit non-goal (do not reimplement this)

An earlier design for "giving up on particles" proposed a null-hypothesis hidden value (`∅`, predicting a zero image) that would route excluded mass into `wsum_sigma2_noise` and renormalize other M-step accumulators by "signal mass." **This was withdrawn and must not be reintroduced.** It violated check 2/3 above by giving a behavior-triggered hidden value special M-step treatment — the continuous-valued version of the particle-exclusion mechanisms already withdrawn in round 3. See `[[T3-Freezing-and-Giving-Up-Null-Component]]` §"Why the withdrawn null-component design crossed the E-step/M-step boundary" for the full argument, including the **no-skip lemma**: under an unchanged model, any certified prune must retain at least one fully-evaluated signal sample and ≥1−δ of the true mass, so "stop searching entirely" is never a certifiable E-step outcome on its own. Freezing and giving up are not mechanisms to build — they are what §6 (R1) and §7 (the branch-and-bound engine) do automatically at their own natural limits. If you find yourself designing a dedicated "skip this particle" code path, stop and re-read this section.

**A second, related non-goal:** detecting "chronic flatness" (a particle's posterior staying high-entropy for many consecutive iterations) and then cutting its search effort for subsequent iterations, accepting a disclosed-but-bounded MLE deviation on the premise that such particles have low MAP "pull." This was investigated rigorously (not just rejected on framework-purity grounds) and found to be dominated by its own honest alternative: the certified worst-case bias comes out ~1000x looser than the existing `δ_prune` budget and does not improve with any re-validation cadence, because it hits the exact same reference-drift wall that already makes R1 fall back to a full search for flat particles (§9) — it doesn't route around that wall, it rediscovers it. Separately, the premise itself is false in general: a coherent, isotropic contaminant has a flat posterior yet full MAP pull (its backprojection doesn't cancel across poses), and a random-energy argument shows genuine noise can't actually stay flat for many iterations — particles that *do* stay flat for a long time are either coherent junk (high pull) or genuine rare views the reference hasn't learned yet (where cutting effort creates a self-reinforcing trap). See `[[T3-Freezing-and-Giving-Up-Null-Component]]`'s "Considered and rejected" section for the full derivation. If this direction is revisited, the honest alternative is **explicit, disclosed quarantine** (zero the particle's weight outright, log it, periodically re-admit) — not reuse of a stale or cheap posterior.

## 4. Shared infrastructure (build once, consumed by §5-§9)

All of the mechanisms below share three primitives. Build these first; everything else depends on them.

### 4.1 Radius-sorted per-particle pixel layout
A single permutation per particle (or per optics group, if box size is uniform within a group), shared by `Fimg`, `Minvsigma2`, and the CTF array, so that pixels are ordered by increasing Fourier-shell radius. This makes "the first `k` shells" a contiguous memory range for any particle, which every shell-block bound in §7-§9 depends on. Apply once in `getFourierTransformsAndCtfs` alongside the existing per-particle CTF computation.

### 4.2 Exact cumulative-mass selection (replaces the full sort)
Today, `convertAllSquaredDifferencesToWeights` (`src/ml_optimiser.cpp:8131-8186`) sorts the *entire* `exp_Mweight` array (`sorted_weight.sort()` at line 8138) just to find the `adaptive_fraction`-threshold cutoff. Replace this with a quickselect-style partition that tracks the running sum of the upper partition directly — O(N) instead of O(N log N), with the **same** `exp_significant_weight` value and the same kept/discarded set as the current full sort (verify with a byte-for-byte acceptance test against recorded `Mweight` dumps before shipping). This is a pure performance win with zero algorithmic change — ship it first, independently, as the lowest-risk item in this entire document.

### 4.3 Per-particle certificate/support metadata
A new per-particle structure, persisted across iterations and gathered over MPI alongside the particle metadata RELION already scatters/gathers each iteration:
```cpp
struct ParticleSearchCertificate {
    // Populated by R1 (§6) after each full search:
    std::vector<int> S_i;      // coarse-significant sample indices (adaptive_fraction support); no artificial size cap
    float d_excl_i;            // smallest pass-0 diff2 among samples OUTSIDE S_i
    int   t_last_i;            // iteration this support was last refreshed

    // Populated by the branch-and-bound engine (§7), diagnostics only, never read by the EM loop:
    float mass_retained_lower_bound;
    int   shell_depth_reached;     // histogram bucket, for logging
    float Lambda_i;                 // best-pose log-likelihood gain over a blank image (free: Xi2 already computed)
};
```
If `S_i` exceeds a storage cap (dataset-dependent; start at a few hundred entries), do not store it — the particle simply always gets a full search next iteration, which is always safe (never a correctness compromise, only a missed-saving case).

### 4.4 Model-history ring (per halfset)
Per iteration, per class, per shell-band: the maximum `|ΔV|` (reference change) and the current `sigma2_noise`. A few KB per iteration per halfset — needed by R1's drift bound (§6) and by S2's exact FSC-change certificate (§9). Store per halfset; never merge across halves (see each mechanism's Gold-Standard Guardrail for why).

## 5. Build phasing and dependency graph

```
Phase 0 (infrastructure, §4)
   │
   ├─► Phase 1a: Exact cumulative-mass selection (§4.2)        [independent, ship first]
   ├─► Phase 1b: FSC-Driven Angular Schedule (§8)               [independent, already confirmed sound]
   ├─► Phase 1c: Per-Particle CTF-Envelope Cutoff (§5 below)    [independent, needs per-particle sizing refactor]
   │
   ▼
Phase 2: Certified Partial-Shell Bound Pruning, single checkpoint (§6)
   — validates the core certified-pruning primitive (reverse-triangle bound,
     budgeted pruning) at its simplest: one checkpoint, pass 0 only.
   │
   ▼
Phase 3: Need-Based Sampling Gate — full branch-and-bound (§7)
   — generalizes Phase 2 to multiple shell-block checkpoints, both passes.
     This is the single largest refactor in the document (replaces the fixed
     two-pass structure with a generic block-tiled sparse evaluator) —
     do not attempt before Phase 2 is validated in production.
   │
   ▼
Phase 4: Per-Particle Certified Support Reuse, R1 (§6-note's R1)
   — benefits enormously from Phase 3 (a restricted re-evaluation is only
     cheap once the block-tiled evaluator exists), but its certificate logic
     (the drift bound, the accept/reject test) can be built and validated
     against a full-search fallback before Phase 3 lands, if sequencing
     requires it.
   │
   ▼
Phase 5: Contribution-Weighted Convergence (§9)
   — independent of Phases 2-4, but should land LAST: it changes the
     stopping/scheduling decision, and you want Phases 1-4's compute savings
     validated and stable before changing how long a run is allowed to take.
```

**Rule for every phase: ship behind a flag, validate against the Phase-0 baseline (see §10) before the flag flips on by default, and never merge a later phase while an earlier phase's validation is still open.**

## 6. Per-Particle CTF-Envelope Fourier-Shell Cutoff

**Source note:** `[[T3-Per-Particle-CTF-Envelope-Fourier-Cutoff]]`

**Problem.** `exp_current_image_size` (`src/ml_optimiser.cpp:6833-6840`) is one value per optics group, identical for every particle in that group, in both passes. A high-defocus particle has no real signal beyond a resolution set by its own optics — comparing it against fine shells it cannot inform is pure waste, and (the subtlety that sank the first draft of this note) if you truncate the *comparison* without also truncating the *backprojection*, you bias the shared noise spectrum for every other particle too.

**Design.**
1. Make the cutoff a declared per-particle forward-model term, fixed from metadata *before* the E-step: `CTF_i'(k) = CTF_i(k) * M_i(k)`, where `M_i(k) = 1` for `k ≤ k_lim(i)`, else `0`. `k_lim(i)` depends only on defocus, optics, and optionally a CTF-fit max-resolution label if present in the STAR file — never on the particle's own search history.
2. **E-step:** `diff2` sums over shells `≤ k_lim(i)`; shells beyond contribute the existing pose-independent high-resolution `Xi2` term RELION already computes beyond `current_size` — this is RELION's own existing pattern, just applied at a tighter, per-particle boundary.
3. **M-step (the fix over the withdrawn first draft):** for shells beyond `k_lim(i)`, particle `i` contributes **zero** data and **zero** CTF² weight to the backprojector — not full weight at full box size. Its `|X_k|²` goes to `wsum_sigma2_noise` as the expected residual when the model declares no signal there.
4. Choose `k_lim(i)` via a provable information-loss bound (same shape as `adaptive_fraction`): `I_lost(i) = Σ_{k>k_lim} N_k · E_i(k)² · <CTF_i²>_k · SSNR_k`; pick the smallest quantized `k_lim` with `I_lost ≤ δ_info · I_tot` (default `δ_info = 1e-3`).
5. Quantize to at most 3 sizes per optics group (purely to limit the number of distinct kernel shapes — does not affect correctness).

**Required refactor:** per-particle (not per-optics-group) array sizing throughout `getFourierTransformsAndCtfs`, `exp_local_Minvsigma2`, the high-res `Xi2` term, and — critically — `storeWeightedSums`'s windowing of `Fimg_nomask`/`Fctf`, which currently assumes one size for the whole optics group.

**Expected impact:** medium, data-dependent — flagged in the source note as unmeasured; the earlier CTF-zero-based model's ~21% estimate is retracted. Run the `k_lim` distribution on real STAR files as a measurement spike before committing engineering time.

## 7. Certified Partial-Shell Bound Pruning (single checkpoint — build this before §8)

**Source note:** `[[T3-Certified-Partial-Shell-Bound-Pruning]]`

**Problem.** The coarse pass (`src/ml_optimiser.cpp:4557-4617`) evaluates every class/orientation/translation combination in full before any pruning happens. Root cause: nothing can *prove* a sample negligible before paying for its full `diff2`.

**Design (the core primitive — read carefully, §8 is this generalized).**
1. **Invariant:** `diff2(z) = const + Σ_pixels 0.5·Minvsigma2·|X − CTF·P_z|²` — every per-pixel term is non-negative. So the partial sum over the first `k1` shells, `LB_k1(z)`, is a rigorous **lower bound** on the full `diff2(z)`.
2. **Weight upper bound:** `U(z) = pdf_class(c)·pdf_orientation(z)·pdf_offset(z)·pdf_direction(idir)·exp(−(LB_k1(z) − d_ref))`, where `d_ref` is the full `diff2` of an already-fully-evaluated sample (`pdf_direction` folded in here rather than as a separate cutoff — this is what absorbed the former direction-dependent-cutoff proposal, #18).
3. **Budgeted prune:** sort candidates by increasing `U(z)` (use §4.2's exact-selection primitive, not a full sort), prune the largest prefix whose total bound satisfies `Σ U(z) ≤ δ_prune · S_lower`, where `S_lower` = sum of exact weights of already-fully-evaluated samples. **True discarded mass is then provably ≤ δ_prune · exp_sum_weight** (default `δ_prune = 1e-3`). Pruned samples get `Mweight = 0`, `Mcoarse_significant = false`.
4. Class-level and direction-level skipping fall out automatically: if a whole class's (or direction's) summed `U` fits the remaining budget, its full-shell `diff2` is never computed anywhere — **the data decides this, not the prior alone**, which is exactly what the withdrawn original `#4` draft got wrong (it let `pdf_class` alone make the call with no data-dependent bound).
5. Seed from a tight `d_ref` early: fully evaluate the particle's previous best pose/class first (via §6's certificate, once Phase 4 lands) before any other candidate — this only affects evaluation *order*, never which samples are eligible for pruning.
6. Disabled under CC-score modes (the non-negative-sum structure this bound relies on doesn't hold there).

**Required refactor:** §4.1's radius-sorted layout; two-stage diff2 kernels (stage 1 computes `LB_k1` for all coarse samples at roughly `(k1/k_coarse)²` of a full evaluation's cost; a device reduction computes `U`/`S_lower`/the prune decision; stage 2 finishes survivors over the *remaining* pixel range only, nothing recomputed); `getAllSquaredDifferences` pass 0 must accept a per-particle sparse candidate list.

**Expected impact:** high, now provably bounded (vs. the withdrawn version's unbounded, self-reinforcing class-occupancy bias).

## 8. Need-Based Sampling Gate — full branch-and-bound (generalizes §7)

**Source note:** `[[T3-Need-Based-Sampling-Gate-Branch-and-Bound]]`

**Problem.** §7's bound has exactly one checkpoint (`k1`) and treats every shell beyond it as a lower bound of **zero** — the loosest possible bound. §6's cutoff is static per-particle metadata, blind to the particle's own evidence. Neither lets a particle's *sampling depth* (how far into resolution/orientation refinement it goes) be decided by its own fresh data, iteration by iteration.

**A critical negative result this mechanism is built around (read before attempting a simpler version):** the naive idea — "a cell that already looks converged can be held at a coarser grid" — does **not** certify. The tightest deterministic per-cell bound is `|d(z') − d(c)| ≤ √(2d(c))·Λ + ½Λ²`, and at a significant sample `√(2d(c)) ≈ √N_pixels` — far too loose to be useful at real particle sizes. **Do not attempt to resurrect this shortcut.** The compliant version works at (particle, hidden value, shell-block) granularity instead, described below.

**Design.**
1. Shell blocks `0 < K_0 < K_1 < ... < K_m = K_max(i)` (default `m=4`, equal pixel count per block; `K_max(i)` comes from §6's cutoff if active, else `current_size`).
2. Per-particle constants (`a_k`, `c_k(i)`) computed once per iteration at O(N_pix); per-iteration reference constants (`E_k(c,d)`, the exact max over the in-plane grid of `|P_{c,d,ψ,k}|²`) computed once after the M-step and shared by all particles of that halfset.
3. **Tighter lower bound filling in unevaluated shells:** `LB_j(z) = Σ_{k≤K_j} d_k(z) [exact] + Σ_{K_j<k≤K_max} ½·((a_k − B_k)_+)²`, where `B_k(i,c,d) = √(c_k(i)·E_k(c,d))`. This is derived from the reverse triangle inequality per shell and is **strictly tighter** than §7's zero-fill, because it uses the actual (bounded) possible reference magnitude in the unevaluated shells instead of assuming the best case is zero mismatch.
4. Same budgeted-pruning machinery as §7 (§4.2's exact selection), applied at **every** block boundary, in **both** passes.
5. Seeding from §6-note's R1 support (`S_i`) when available, else the `n_seed` best samples by `LB_0`.
6. Guarantee: discarded mass across the whole run of block-boundary prunes is ≤ `δ_prune` total (split across blocks), by the same telescoping argument as §7.
7. Per-particle, per-iteration diagnostics only (never read by the EM loop): `mass_retained_lower_bound`, shell-depth histogram.

**Required refactor (the largest in this document — budget accordingly):** replace the fixed two-pass `getAllSquaredDifferences` call structure with one generic sparse `(sample, block)` evaluator; block-tiled diff2 kernels keeping each surviving sample's partial sum in device memory; stream compaction of survivors between blocks; a persistent-thread GPU work queue over `(particle, block)` tasks, since different particles now genuinely do different amounts of work per iteration (variable-length batches, not uniform kernel launches).

**Expected impact:** high, but explicitly data-dependent — a particle with good low-resolution SNR prunes aggressively; a genuinely low-SNR particle gets the full exact search (the correct, safe outcome, not a missed optimization). Measure on benchmark datasets before quoting a number.

## 9. Per-Particle Certified Support Reuse (R1) and Convergence-Statistic Exclusion (R2, kept as fallback)

**Source note:** `[[T3-Per-Particle-Adaptive-Budget-and-Convergence]]`

**Problem.** No per-particle convergence state persists between iterations, so a particle whose pose hasn't meaningfully changed in ten iterations still pays for a full fresh search on the eleventh.

**Design — R1, Certified Support Reuse (this IS freezing; no separate mechanism needed, see §3):**
1. After each full search, store `S_i`, `d_excl_i`, `t_last_i` (§4.3).
2. At iteration `t`, for a particle attempting reuse: run a **fresh** restricted pass 0 on `S_i` only under the *current* model (check 1 satisfied — nothing stale), getting `d_S` and fresh weights `w_t(z)` for `z ∈ S_i`.
3. Bound the excluded mass (everything outside `S_i`) using two combined terms: a noise-ratio term `r = min_k(σ²_{t_last,k}/σ²_{t,k})` giving `diff2' ≥ r·d_excl_i`, combined via the **reverse triangle inequality** with a reference-drift bound `D_t` built from §4.4's model-history ring (valid because `|CTF| ≤ 1` and interpolation is a convex combination, so the reference's shell-by-shell drift since `t_last` is itself boundable).
4. **Certificate:** accept the shortcut only if `Π_t · exp(−(B_lb − d_S)) ≤ δ_reuse · Σ_{S_i} w_t(z)` — i.e., only if the excluded mass is *provably* `≤ δ_reuse` (default `1e-3`) under the CURRENT model. If accepted, feed `storeWeightedSums` these fresh posteriors. **If rejected, run a full fresh search this same iteration** — no bias, just no saving that iteration — and refresh `S_i`/`d_excl_i`/`t_last_i`.
5. Forced full search on: any `updateAngularSampling()` grid step, any `current_size` decrease, any class-count change.

**Design — R2, kept, valid, unchanged:** particles with `non_convergent_windows ≥ chronic_unstable_window_count` are excluded from `sum_changes_optimal_orientations`/`sum_changes_count` (`src/ml_optimiser.cpp:9219-9222`) — affects **only** `checkConvergence()`'s stopping decision, never `wsum_model`. Cap the excluded fraction at ≤5%, or suspend the exclusion that iteration. **Retain this as the fallback path** behind §10's contribution-weighted convergence statistic, in case the newer mechanism needs an `N_eff` floor fallback.

**Required refactor:** §4.3's persistent per-particle certificate store, carried through MPI scatter/gather so it survives dynamic rank reassignment; §4.4's model-history ring; two-phase per-iteration scheduling (certification attempts first, failed particles join the full-search batch the *same* iteration, not a later one).

**Expected impact:** high — this is the mechanism that makes a converged, high-SNR particle (see the comparison table from the prior discussion) essentially free to re-validate every iteration, compounding with §8's branch-and-bound making the restricted re-evaluation itself cheap.

## 10. Contribution-Weighted Convergence (build last)

**Source note:** `[[T3-Contribution-Weighted-Convergence]]`

**Problem.** `checkConvergence()` and the sampling-advance trigger both use a plain, unweighted mean of per-particle change over *all* particles — including particles (junk, noise, badly-defocused-beyond-the-current-frontier) that have no real information about the resolution band currently being refined, and whose irrelevant jitter dilutes and delays the stopping decision.

**Design.**
1. Frontier band `B_t` = shells from `(1−β)·k_res(t−1)` to `current_size` (default `β=0.25`).
2. `m_i = Σ_z w_{i,t}(z)·CTF_i·P_z` restricted to `B_t` (the posterior-mean predicted image in the frontier band); `κ_i = ‖m_i‖²_W`; `ε_i = Σ_z w_{i,t}(z)·‖CTF_i·P_z|_{B_t}‖²_W`. By **Jensen's inequality**, `0 ≤ κ_i ≤ ε_i`, so `coh_i = κ_i/ε_i ∈ [0,1]` is the fraction of the particle's own predicted band-B signal that survives averaging over its own posterior — a diffuse posterior automatically drives this toward zero, with no explicit classification needed.
3. **Cost:** accumulated inside the existing `storeWeightedSums` weighted-sum pass (which already re-projects the reference for every significant sample) — one extra complex accumulate per band pixel per significant sample.
4. **S1 — contribution-weighted change statistic:** `Ĉ_t = Σ_i κ_i·Δθ_i / Σ_i κ_i`, replacing the unweighted mean in both `checkConvergence()` and `updateAngularSampling()`'s trigger. Guard: require effective sample size `N_eff = (Σκ)²/Σκ² ≥ N_min` (default `max(1000, 0.01·N)`); otherwise fall back to §9's R2.
5. **S2 — exact per-shell FSC-change certificate:** for each halfset, `θ_h,k = arcsin(‖V^h_t,k − V^h_{t−1},k‖ / ‖V^h_{t−1},k‖)`; claim `|FSC_k(t) − FSC_k(t−1)| ≤ θ_1,k + θ_2,k` (provable via the triangle inequality on the angular metric and `cos` being 1-Lipschitz). Replaces the heuristic `MAX_NR_ITER_WO_RESOL_GAIN` wait-counter with an exact measurement of how much the model actually moved.
6. **S3 — objective flatness:** `ΔF_t ≤ ε_F · N` (default `1e-3` nats/particle), computed from RELION's own already-summed per-particle log-likelihoods.
7. **None of S1/S2/S3 ever reaches `wsum_model`** — strictly a stopping/scheduling-decision input.

**Required refactor:** per-particle complex accumulator restricted to the frontier band inside `storeWeightedSums`; retain previous half-maps for S2; `checkConvergence()`/`updateAngularSampling()` accept weighted statistics instead of raw sums.

**Expected impact:** high but unmeasured — earlier, more confident sampling-schedule advances and a tighter stopping criterion; magnitude is data-dependent (benchmark required, same as every other "data-dependent" item in this doc).

## 11. Validation protocol (mandatory for every phase before it defaults on)

This mirrors the convention already established in `[[99-Implementation-Roadmap]]` — repeated here so this doc is self-contained:

1. **Phase-0 baseline first**, if not already captured: a fixed test job on 2+ independent datasets (at least one high-SNR, one wide-defocus-range or otherwise heterogeneous) with `--split_random_halves`, profiled with `nsys`/`ncu`, wall-clock and iteration count recorded.
2. **Per phase**, run gold-standard auto-refine with and without the new mechanism on the same datasets. **Final FSC(0.143) must match the baseline within noise** — no inflation, checked specifically near Nyquist where truncation/pruning mechanisms are most likely to show a regression if something is wrong.
3. **Confirm the halfset assertion remains intact**: instrument `getFourierTransformsAndCtfs`'s `REPORT_ERROR("BUG! Mixing gold-standard separation!!!!")` (`src/ml_optimiser.cpp:5885-5892`) and confirm it is never reached in test logs.
4. **A/B benchmark**: iterations-to-convergence and wall-clock vs. the Phase-0 baseline, per dataset.
5. **Mechanism-specific checks**, from each note's own Validation & Risks section — in particular: §6's reconstruction-per-defocus-bin comparison; §7/§8's `mass_retained_lower_bound` certificate logged and never negative; §9's R1 pass-rate instrumented (an unmeasured quantity every source note flags); §10's `N_eff` floor never silently disabled.
6. **Do not enable two phases' flags together in production until each has independently passed steps 2-5** — if a regression appears, you need to know which phase caused it.

## 12. Open measurement questions (resolve before quoting speedup numbers to stakeholders)

- §6's `k_lim` distribution on real STAR files — the CTF-zero-based estimate it replaced is retracted; no replacement number exists yet.
- §7/§8's actual pruning rate as a function of particle SNR/defocus — "high for sharp particles, low for junk" is the qualitative claim; no quantitative curve exists yet.
- §9's R1 certificate pass rate in practice — explicitly flagged as unmeasured by the source note.
- §10's actual iteration-count reduction — data-dependent, unmeasured.
- The vault's own aggregate 500k-particle-ribosome speedup estimate (`[[99-Implementation-Roadmap]]`, appendix) explicitly excludes all of §7-§10 above (it predates this design doc's mechanisms) and should be revisited once Phase 2-5 have real benchmark numbers.

## Related Notes
- [[00-MOC-RELION-CUDA-Optimization]]
- [[01-Architecture-and-Call-Graph]]
- [[99-Implementation-Roadmap]]
- [[T3-Certified-Partial-Shell-Bound-Pruning]]
- [[T3-FSC-Driven-Angular-Schedule]]
- [[T3-Per-Particle-CTF-Envelope-Fourier-Cutoff]]
- [[T3-Per-Particle-Adaptive-Budget-and-Convergence]]
- [[T3-Need-Based-Sampling-Gate-Branch-and-Bound]]
- [[T3-Freezing-and-Giving-Up-Null-Component]]
- [[T3-Contribution-Weighted-Convergence]]
