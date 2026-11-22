---
tags: [relion, cuda, optimization, tier-3, review]
status: review
reviewed: 2026-11-21
commit: afdd81670886e26362bd9d6d006f3e06ab481765
scope: Tier-3-Heuristics/ (16 notes) + 02-Tier3-Design-Doc.md, with interactions to #24, #26, #28 and 03-Speedup-Synthesis-10x
---

# T3 Review: critical re-check of every Tier-3 finding and the Tier-3 design doc

Read-only review. No existing vault note was modified. Code claims were checked against `relion` @ `afdd816`. Numbers labelled **model** come from back-of-envelope derivations in this review (§13.1). They are not measurements. Every go/no-go below names the experiment that replaces a model number with a measured one.

Verdict legend: **KEEP** (sound as written) · **REVISE** (sound idea, but the note has errors or holes to fix before anyone builds it) · **MERGE** (fold into another work package) · **SUPERSEDED** (another item covers it) · **DROP** (do not build) · **ARCHIVE** (redirect stub or rejected-record; move to `Tier-3-Heuristics/_archive/`).

---

## 0. Executive summary

1. **The framework audit (rounds 3-5) fixed the bias problems. Nobody checked whether the certified mechanisms can certify anything at realistic SNR.** The vault states the deterministic √N / noise-floor wall correctly in four places: G2 (#20), #19 Part 1(i), #22 Part C and #26 C2. It never applies the same arithmetic to its own surviving mechanisms.
   - **#4/18's zero-fill bound is close to vacuous.**
     - The zero-filled partial sum `LB_k1` drops the noise energy of the shells it has not evaluated. That energy does not depend on pose and is about 1 nat per complex pixel, i.e. 10³-10⁴ nats at coarse size.
     - `d_ref` keeps that energy. So a sample can only be pruned if its low-shell mismatch exceeds the entire high-shell noise floor.
     - Real particles do not reach that (§1.1).
   - **#20's reverse-triangle fill is the right fix, but it is still loose.** Its slack is about Σ over unevaluated shells of 2·N_k·√SSNR_k.
     - The model says pruning only becomes possible at the last of 4 blocks, only in global searches, and only for particles whose per-pixel low-resolution SSNR is about 1 or higher.
     - Expected saving: 0-15 % of coarse diff2 in G2/G3, ≈0 in L4/L5 (§1.1, §7).
   - **R1 (certified support reuse) cannot certify as specified, even if the model does not change at all between iterations.**
     - Its stored support `S_i` is the adaptive_fraction (99.9 %) set, so the samples outside it already carry ≈1e-3 of the mass. That is the same as `δ_reuse`.
     - Its bound `Π_t·exp(−(B_lb−d_S))` overestimates that tail by orders of magnitude.
     - RELION also randomly re-perturbs the whole orientation and translation grid every iteration (`ml_optimiser.cpp:4014`; `healpix_sampling.cpp:167-174, 1810-1827, 1910-1930`). Under default settings, the "excluded set" at iteration t was never evaluated in any earlier iteration (§1.5, §5).
2. **The bound `U(z)` double-counts priors.**
   - RELION's E-step weight is `pdf_orientation·pdf_offset·exp(−Δdiff2)` and nothing else (`ml_optimiser.cpp:8016`; GPU `acc_ml_optimiser_impl.h:1960-1975`).
   - In global mode, `pdf_orientation` *is* `pdf_direction[c](d)`, and that already contains the class prior: `Σ_d pdf_direction[c](d) = pdf_class[c]` (`ml_optimiser.cpp:5226-5231`).
   - The notes multiply in an extra `pdf_class`. The design doc (§7) and #20 also multiply in an extra `pdf_direction`.
   - The result can be smaller than the true weight, so it is **not an upper bound**. The certificate is void for K>1 and whenever `pdf_direction` is not uniform (§1.2).
3. **"Certified" must say which objective it refers to.**
   - RELION's own adaptive_fraction only bounds mass under the *coarse* objective (C0 crop, coarse grid). Tier-3 certificates inherit that status.
   - At the same time, #26's C2 and C3 are accepted as *statistical* coarse scorers.
   - So the vault applies "certified only" to Tier 3 and "statistical is fine in the coarse pass" to Tier 1. This framework inconsistency needs an explicit decision (§1.3).
4. **The FP16 error margin from #24 does not limit Tier-3 pruning, but the vault understates it.**
   - Under FP16, a certified lower bound stays valid only if three things are done:
     - compute it per shell block, with the `½‖X_b‖²` and `½‖CP_b‖²` terms put back;
     - subtract the margin per block and clamp at 0;
     - evaluate `d_ref` and `S_lower` at +margin.
   - The *certified* (worst-case) margin `2u·Σ|Y||P|` is about 1.6·√N times the RMS error that the MOC quotes (0.007-0.07).
   - Model: ≈1-3 nats at order-3 coarse size, ≈8-16 nats at order-5 local size.
   - That is harmless for Tier-3 pruning, because the slack is hundreds of nats. It is **not harmless for #24's plan to inflate the significance threshold by the margin** at local orders (§1.4).
5. **Co-design rule.** Some Tier-3 items change how much diff2 work is done per sample: #4/18, #20, #22A, #23B, R1's restricted re-evaluation, #6/12a's per-particle K limit, and #21's band-restricted κ.
   - All of them need the radius-sorted K dimension and K-blocked epilogues.
   - They **must be specified inside the #24 GEMM rewrite**: shell-blocked K, per-block FP32 partial sums and norms, and pruning per tile with a separate budget per tile.
   - They must not be built as two-stage variants of today's `cuda_kernel_diff2_coarse/fine`, because #24 replaces those kernels (§1.6).
6. **#20 does not give #28's newcomer catch-up a certified hierarchical descent.**
   - In #20, "multi-level" means shell blocks and pass 0/1 on a *fixed* grid.
   - #20's own item 8 and G2 forbid excluding children because of a coarser HEALPix level.
   - So the catch-up descent through orders 2→3→4→5 is an uncertified heuristic. That is acceptable only because its sole output is a local-search prior centre, and it has to be described that way (§1.7).
7. **Realistic Tier-3 contribution to the 10× plan: ×1.0-1.3.** Most of it would come from fewer iterations (#5/#21), once measured.
   - The ×1.5-2.5 "algorithmic factor" in 03 credits #4/18 and #20 with savings they cannot deliver.
   - Tier 3 also cannot shrink wavg/BP: storeWeightedSums already processes only the pass-1 adaptive_fraction support (`acc_ml_optimiser_impl.h:2539, 2784, 3410`; CPU `ml_optimiser.cpp:8554`).
8. **Recommended order:**
   - First, a 6-8 agent-day **measurement program** (L0, §13) that decides go/no-go for every Tier-3 item from job019 data.
   - Then the schedule work package (#5+#21). It is the cheapest and the most likely to pay off.
   - Build #6/12a only if M4 is positive.
   - Build branch-and-bound (#20) only inside #24, and only if M1 is positive.
   - Build R1 only if M2 is positive.
   - Do not build #19, #22B, #23B or R0.

---

## 1. Cross-cutting findings

### 1.1 The noise-floor / √N wall, applied consistently

Notation, using RELION's convention (verified in code):

`diff2(z) = ½·highres_Xi2 + Σ_p ½·Minvsigma2_p·|X_p − CTF_p·P_z,p|²`

(`ml_optimiser.cpp:7456-7462`; GPU `diff2.cuh:308` plus `acc_ml_optimiser_impl.h:1287-1295`.) With whitened noise, `½|n|²/σ²` has expectation ≈1 per complex pixel. So for any pose, `diff2 ≈ N_pix + (signal-fit terms)`.

- **#4/18 zero fill.**
  - `LB_k1(z) − d_ref = [d_{≤k1}(z) − d_{≤k1}(ref)] − d_{>k1}(ref)`, and `d_{>k1}(ref) ≈ N_{>k1}` (noise energy that does not depend on pose).
  - Pruning therefore needs the low-shell discrimination to exceed `N_{>k1} + ln(Π/δ)`.
- **#20 reverse-triangle fill.**
  - For each unevaluated shell, `LB = ½(a_k − B_k)²₊`, with `a_k ≈ √(2N_k)` (noise) and `B_k ≈ √(2N_k·SSNR_k)` (taking max CTF² = 1).
  - Compared with a wrong pose's true value, the slack is ≈ `min(N_k, 2N_k√SSNR_k)`.
  - This is the deterministic price of not knowing the cross term `Re⟨X_k, CP_k⟩`. It is the same √N effect as G2.
- **R1 drift.**
  - `(√(r·d_excl) − √D)² = r·d_excl − 2√(r·d_excl·D) + D`. With `d_excl ≈ N_coarse`, the loss is `2√(N·D)`.
  - It loses another `(1−r_min)·N` because it applies the worst shell's noise ratio to a total that is mostly noise floor (§5).

**Model numbers.** Assumptions:
- beta-gal geometry: box 256 × 1.2445 Å = 318.6 Å, particle diameter 200 Å;
- coarse radius 30 px at order 2 and 59 px at order 3 (from the coarse-size formula at `ml_optimiser.cpp:5780-5788`);
- `N_k = πk`, per-particle SSNR `s0·exp(−300·f²/4)`, ⟨CTF²⟩ = 0.5;
- m = 4 blocks with equal pixel counts;
- a fully decorrelated wrong pose, which is the easiest case to prune.

Columns: the total wrong-pose discrimination, then, at each block boundary (1/4, 2/4, 3/4 of pixels evaluated), the discrimination evaluated so far minus the slack of the unevaluated shells. Pruning needs a value of at least about +20.

| coarse radius | s0 | total discrimination | after block 1 | after block 2 | after block 3 |
|---|---|---|---|---|---|
| 30 (order 2) | 0.3 | 158 | −907 | −461 | −161 |
| 30 (order 2) | 1 | 528 | −1267 | −531 | −26 |
| 30 (order 2) | 3 | 1585 | −1632 | −261 | +638 |
| 59 (order 3) | 0.3 | 296 | −1885 | −896 | −146 |
| 59 (order 3) | 1 | 985 | −3137 | −1281 | +152 |
| 59 (order 3) | 3 | 2955 | −3802 | −897 | +1442 |

What the table says:
- With the reverse-triangle fill, certified pruning starts only after the last block, and only for high-SNR particles.
- The zero fill is worse everywhere it matters (e.g. order 3, s0 = 1, block 3: −307).
- In local searches every candidate is within ±6 steps of the true pose, so the discrimination is tens of nats and nothing prunes.

**This is a model, not a measurement.** It is exactly what experiment M1 (§13) must measure on real particles. #20's own "Expected effect" paragraph states the right criterion but never evaluates it. #22 Part C's "need ~4.8N, have 0.02-0.2N" is the cross-particle version of the same arithmetic.

### 1.2 The prior product in `U(z)` must be the one RELION actually uses

- **E-step weight (CPU):** `weight = pdf_orientation * pdf_offset; weight *= exp(-diff2)` (`ml_optimiser.cpp:8016-8023`). There is **no `pdf_class` factor**.
- **What `pdf_orientation` is:**
  - `pdf_class[c]` when alignment is skipped;
  - `pdf_direction[c](idir)` in NOPRIOR (global) mode;
  - `directions_prior·psi_prior` in local mode.
  - It is then normalised by its mean (`ml_optimiser.cpp:7924-7942`; GPU `acc_ml_optimiser_impl.h:1960-1975`). `pdf_offset` is also mean-normalised.
- **M-step:** `pdf_direction[c](d) = wsum_pdf_direction[c](d)/sum_weight`, summed over all classes (`5226-5231`). Hence `Σ_d pdf_direction[c](d) = pdf_class[c]`.
- **Errors in the vault:**
  - #4/18 A' step 2 and #20 step 6 include `pdf_class·pdf_orientation`. In global mode that counts the class prior twice.
  - The design doc (§7) and #20 step 6 also multiply `pdf_direction(idir)` on top of `pdf_orientation`. That counts the direction prior twice.
  - All of these factors are ≤1 (or mean-normalised), so `U` can come out **smaller than the real weight**. Then `Σ_P U ≤ δ·S_lower` no longer implies `Σ_P w ≤ δ·Z`.
- **Fix:** `U(z) = pdf_orientation[iorientclass]·pdf_offset[itrans]·exp(−(LB(z) − d_ref))`, reusing the exact arrays from the weight code (including their log-domain versions).
- In local mode `pdf_class` does not enter the E-step at all. That is a RELION quirk; the bound must copy it, not "fix" it.
- The same fact means #22 Part B's "replace `pdf_class[c]` with `pi_cls[h][b][c]`" has no effect on the E-step.

### 1.3 "Certified" relative to which objective?

- **RELION's adaptive_fraction** (`ml_optimiser.cpp:8131-8186`; GPU `acc_ml_optimiser_impl.h:2269-2308`) bounds discarded mass **under the coarse objective** (coarse grid, `image_coarse_size` crop).
  - The fine posterior over samples dropped in pass 0 is never bounded. RELION accepts that approximation without a certificate.
- **Consequence for Tier 3:**
  - A Tier-3 pass-0 certificate means "at most δ of the *coarse* mass".
  - #20's claim "renormalised posterior within TV δ of the exact one" holds relative to *baseline RELION's* truncated posterior, not the exact posterior.
  - The wording in #20 item 7, #19 Part 2 item 4 and the design doc §8 item 6 should say this.
- **C0/C1 (#26):** the partial-shell lower bound stays valid with respect to the C1 objective, under two conditions:
  - the C1 objective is still a non-negative weighted sum of squares (diagonal σ² re-estimated on the cropped grid);
  - every Tier-3 per-particle constant (`a_k`, `c_k`, `E_k`, shell blocks, `k_lim`) is computed on that *same* grid.
  - It is not a bound on the full-box objective.
  - The vault is also inconsistent here: 03 §2 puts the fine pass on the Shannon box in every regime, while #26 says the fine pass is uncompressed.
- **C2 (#26):** exact norms plus a subspace cross term is not a sum of non-negative terms.
  - So **no lower bound exists, and no Tier-3 pruning may consume C2 scores**.
  - A certifiable variant exists in principle: the projected residual `‖Π_i(Y − CP)‖²`. It is a true lower bound when `Π_i` is orthogonal in particle i's own metric, and it can be tightened by `(‖Π⊥Y‖ − ‖Π⊥CP‖)²₊`.
  - That needs a separate basis per particle (or per defocus cohort), which is impractical. Treat it as future work.
- **C3 (#26):** with positive quadrature weights, the polar score is a non-negative sum over rings, and **rings are shells**. So shell blocks become ring blocks for free. The certificate then refers to the polar coarse objective.
- **Framework decision needed.** Choose one:
  - (a) Declare the coarse pass a *proposal* step whose miss-rate is controlled statistically. Then C2/C3 are fine, *and* Tier 3 could use a model-based probabilistic bound (e.g. a Gaussian tail on the unevaluated cross term), which would prune far more than the deterministic one.
  - (b) Require certification everywhere. Then C2 is excluded, and C3 must be declared as the coarse objective.
  - Rule (3) as written is currently read one way in Tier 1 and the other way in Tier 3.

### 1.4 FP16 GEMM (#24) and the partial-shell lower bound

The partial-shell lower bound stays valid with FP16 inputs and FP32 accumulation **only if all of the following hold**:

1. **Restore non-negativity per block.**
   - In the GEMM form, the constant `½‖X‖²` is dropped, and the remaining per-pixel score `½|CP|² − Re(X̄·CP)` can be negative.
   - Per block b, the lower bound must be `LB_b = ½‖X_b‖²_w + ½‖CP_b‖²_w − Re⟨X_b, CP_b⟩_w`. The first term is per particle (O(N)). The second is the norm GEMM `A_b[b,o]`.
2. **Apply the margin per block.**
   - `m_b(z) ≥ |computed_b − exact_b|`.
   - `LB_cert = Σ_b max(0, computed_b − m_b)` and `d_ref,cert = computed(ref) + m(ref)`.
   - Compute `S_lower` from `d + m`.
3. **Use the full margin formula:** `(2u + u² + γ_K^{FP32})·Σ_k|Y_k||P_k|`, with u = 2⁻¹¹.
   - The FP32 accumulation term matters for long K. Tensor-core accumulation is reported to truncate rather than round, so `γ_K ≈ 2K·u₃₂`. That is ≈6e-4 at K = 5000, comparable to 2u ≈ 9.8e-4. Shell blocking keeps K per block small.
   - The **3M complex method** (#24 §2 allows "3M or 4M") has a larger error bound, because the FP16-rounded sums in `(a+b)(c+d)` add input error. Use 4M, or derive the 3M bound.
   - Cauchy-Schwarz gives a cheap valid bound: `Σ_k|Y_k||P_k| ≤ ‖Y_b‖₂‖P_b‖₂`. Item 1 already needs those block norms, so no separate absolute-value GEMM is required.
4. **The norm term `A` must be exact, or carry its own margin.**
   - #24 §2 allows approximating `A` by radial-shell sums when the CTF is not astigmatic.
   - That is an approximation: CTF² is not constant within a 1-px shell at high defocus. It voids the certificate unless its error is bounded.
5. **Magnitude.**
   - RMS error is `u√2√E_s`; the certified bound is `2u√(2N·E_s)`. The ratio is ≈1.6√N.
   - Model: ≈1.5-3 nats certified at order-3 coarse (N≈5.5k, E_s≈10³); ≈8-16 nats at order-5 local (N≈13.6k, E_s≈10⁴).
   - For Tier-3 pruning this adds at most a few nats to a slack of hundreds, so it is **immaterial**.
   - For #24's plan to inflate the adaptive_fraction threshold by the margin, it moves the significance cut by ≈2×margin: up to ~30 nats at local orders. That would multiply the number of fine-pass samples by a large factor.
   - This is a #24 issue. It is flagged here because the MOC row confuses the RMS error with the certified bound.

### 1.5 RELION grid facts that every cross-iteration mechanism must respect

| fact | code | consequence |
|---|---|---|
| The whole orientation grid is randomly perturbed (right-multiplied by a random rotation) **every iteration**; default `--perturb 0.5` | `ml_optimiser.cpp:735, 4014`; `healpix_sampling.cpp:167-174, 1910-1930` | Grid points at t are not grid points at t_last. A stored `d_excl`/`S_i` refers to poses that are not in this iteration's grid. Bounding them needs pose-Lipschitz control, which runs into the G2 √N wall. |
| Translations are perturbed every iteration by `random_perturbation·offset_step` | `healpix_sampling.cpp:1810-1827` | Same problem, for offsets. |
| The image is pre-shifted by the **rounded** previous offset, and the translation grid is relative to it | `ml_optimiser.cpp:6105, 6267, 6140` | The grid re-centres by whole pixels whenever the rounded offset changes. Sample indices must be remapped through absolute offsets. |
| The local-search window is re-centred every iteration on the current best angles | `ml_optimiser.cpp:5994-6013` (`METADATA_ROT` replaces the prior in local searches); `healpix_sampling.cpp:695` | New orientations enter the window that were never evaluated. |
| Norm correction rescales X every iteration | `ml_optimiser.cpp:6245-6260` | X itself drifts: `ΔX = (α_t/α_old − 1)·X`, with energy ≈ ε²·N. |
| Scale correction multiplies the effective CTF | `acc_ml_optimiser_impl.h:1244-1268`, `acc_helper_functions_impl.h:191-195`; CPU `ml_optimiser.cpp:7318` | `|CTF_eff| ≤ scale_correction`, not 1, and it changes between iterations. |

### 1.6 Co-design with #24 (shell-blocked GEMM K dimension)

These items **need the radius-sorted pixel layout and K-blocked kernels**. They must be specified inside #24, not built on the old kernels:

| item | what it needs from the GEMM |
|---|---|
| #4/18 two-stage (superseded by #20) | K split at k1, with an epilogue between the two parts |
| #20 B&B | m K-blocks; per-block FP32 partial sums kept for surviving samples; per-block `½‖X_b‖²`, `A_b` and margin; tile-level compaction between blocks |
| #22A seeding | evaluate seed tiles first (scheduling only) |
| R1 restricted re-evaluation | sparse candidate tiles per particle (grouped/ragged GEMM) |
| #23B (parked) | per-shell residual norms in the epilogue |
| #6/12a per-particle `k_lim` | a K limit per row (= prefix length), rounded to block boundaries, so rows in one batch can stop at different blocks without extra size buckets |
| #21 κ | a contiguous frontier-band K range inside the wavg GEMM |
| #26 C3 | polar rings are already ordered by radius; blocks = ring blocks |
| #24 itself | FP16 scaling per K block (whitened \|P\| falls by orders of magnitude across shells, so one scale per block avoids FP16 underflow) and margins per block |

**Added requirement for #24:**
- Order K by shell radius. Use shell-aligned K blocks with roughly equal pixel counts.
- Expose an epilogue hook after each block.
- Make each tile (one particle's translations) × (orientation tile), so pruning a tile is a decision about one particle.
- Give each tile its own budget `δ_j·S_lower/N_tiles(i)`. This is still a valid certificate and needs no global sort. Get `S_lower` from seed tiles evaluated first.
- Stream-compact surviving samples into a ragged/grouped GEMM for the next block.
- Do not retrofit today's `diff2_coarse` (`diff2.cuh:23`, on-the-fly `tex3D`, pixel loop in image order). That work would be thrown away.

### 1.7 Interaction with #28 (subset warm-start)

- **The claim.** #28 §3 says newcomers "descend through orders 2→3→4→5 … only the cells that survived the previous level are evaluated … exactly the multi-level certified branch-and-bound of #20".
- **Why #20 does not provide this.** #20 item 8 and G2 say coarser levels may only order the work, never exclude samples.
  - Excluding all children of a cell because the cell centre scored badly needs a bound over every child. That is the √N wall.
  - The only possible route to such a bound is #23B's gradient bracket, and it is parked (§10).
- **What the catch-up really is:** an **uncertified heuristic**.
  - It is still acceptable under the framework, because #28 item 2 says "its posteriors never reach the M-step; only output is the prior centre(s) for the regular local search".
  - That matches RELION's own practice of centring local searches on the previous estimate.
- **Wording fix for #28:** say "heuristic descent, keeps all cells within a log-weight margin", not "certified".
- **Internal contradiction in #28:** line 45 ("a newcomer joining at order 4") contradicts its own rule of reaching 100 % of particles before local searches.

### 1.8 Consequence for 03-Speedup-Synthesis

- The ×1.5/×2.5 "algorithmic factor (#5, #20, #21, #4/18)" is not supported for #4/18 and #20 (§1.1).
- Tier 3 cannot reduce wavg/BP work.
  - storeWeightedSums already processes only samples above the pass-1 significance threshold (`acc_ml_optimiser_impl.h:2539, 2784, 3410`).
  - A δ = 1e-3 certificate can only remove samples that together carry less than 1e-3 of the mass.
- Revised Tier-3 factor: **×1.0-1.3**, mainly from fewer iterations, pending M3.
- Subset warm-start (#28) is a separate T2 factor, and its catch-up claim needs the §1.7 correction.

---

## 2. #4/18 — Certified Partial-Shell Bound Pruning (+ Strategy B exact selection)
Note: `Tier-3-Heuristics/T3-Certified-Partial-Shell-Bound-Pruning.md`

### 2.1 Mathematics and framework
- **The lower bound is rigorous but, with zero fill, nearly vacuous** (§1.1). It throws away the noise floor of the shells it has not evaluated. #20's fill is strictly better, so the single-checkpoint design has no reason to exist on its own.
- **`U(z)` double-counts the prior** (§1.2). The main design includes `pdf_class`; the #18 extension uses `pdf_class·pdf_direction·…`.
- **Validity under the #24 options:**
  - FP16 GEMM: valid only with the per-block restoration and margins of §1.4.
  - C1: valid with respect to the C1 objective (§1.3).
  - C2: invalid.
  - C3: valid with respect to the polar objective, using ring blocks.
- **Step 6** ("total discarded ≤ ~2e-3") adds two pass-0 terms, so both are coarse-objective mass. The arithmetic is right, but it holds only relative to baseline RELION (§1.3).
- **Strategy B (exact cumulative selection) is sound, but it targets the wrong code path for GPU runs.**
  - On the GPU path, selection is already a device radix sort plus scan: `acc_ml_optimiser_impl.h:2269-2270` (pass 0) and `2497-2498` (pass 1).
  - The GPU-native version of Strategy B is #25's fused histogram-select epilogue.
  - A CPU quickselect at `ml_optimiser.cpp:8159` only helps CPU runs.

### 2.2 Code spot-check
| claim | status |
|---|---|
| `4557` two-pass entry | ✓ (`ml_optimiser.cpp:4557`) |
| `8131-8186` adaptive_fraction walk | ✓ (CPU path) |
| sort "at 8138" | ✗ line 8138 only copies the array; `sorted_weight.sort()` is at **8159**. The GPU path is `acc_ml_optimiser_impl.h:2269`. |
| class gate at `7190` "runs after diff2" | ✗ the gate (`7186`) sits inside `getAllSquaredDifferences` (defined at `7118`), **before** that class's diff2 loop. GPU equivalent: `acc_ml_optimiser_impl.h:1069`. |
| `7230-7236` pdf_direction applied; `8728` accumulated | ✓, but only in NOPRIOR (global) mode. Local searches use `directions_prior·psi_prior` (`7238-7240`). |
| 0.5 factor "probably applied twice (verify in diff2.cuh)" | resolved: diff2 already carries `0.5·Minvsigma2` (`diff2.cuh:308`, `ml_optimiser.cpp:7461`). The weights use `exp(−Δdiff2)` with no extra ½ (`8016-8023`). |

### 2.3 Verdict
**SUPERSEDED.**
- A' is superseded by #20. Keep the note as the derivation of the lower-bound building block.
- B is superseded by #25's GPU epilogue. A CPU quickselect is optional.

### 2.4 Speedup and measure-first
- As written (zero fill): model ≈0-5 % of the coarse diff2 stage.
- Strategy B: below 2 % of E-step time on GPU.
- Measured by M1, the same experiment as for #20. Report the zero-fill column explicitly, so the vault's "High" rating can be retired with data.

### 2.5 Dependencies
- #20 and the radius-sorted K in #24 (§1.6).
- B: #25.
- #26 must declare which objective the coarse pass uses.

### 2.6 Work package
None of its own. It is covered by WP-BNB (§7.6) and #25. Effort: 0 (B: 1-2 agent-days inside #25).

---

## 3. #5 — FSC-Driven Angular Schedule
Note: `T3-FSC-Driven-Angular-Schedule.md`

### 3.1 Mathematics and framework
- **Framework: compliant** (it only changes the schedule). Confirmed.
  - A step-down that comes too early costs compute.
  - It can also cost accuracy: local searches fix the prior centre, so starting them with a poor reference can lead to a different local optimum.
  - So the note's "never correctness" is too strong. It is never *bias in the EM sense*, but it can change which optimum is reached.
- **The stated root cause contradicts the fix.**
  - The note says `MAX_NR_ITER_WO_RESOL_GAIN = 1` "cannot distinguish a genuine plateau from a noisy one-iteration stall". A noisy stall makes RELION advance *too early*.
  - The patch only adds an OR condition (`|| fsc_plateau_detected`), so it can only make RELION advance *even earlier*.
  - What it actually does: trigger a step-down while resolution is still improving, but slowly (slope < 0.0005 Å⁻¹/iter over 3 iterations).
- **The hidden-variable gate is ANDed with it** (`ml_optimiser.cpp:9806, 9812`).
  - That gate's counter increments when the changes are within 3 % of the smallest so far, or below 40 % of the sampling step (`9290-9297`).
  - The new resolution condition therefore only matters on iterations where the hidden-variable gate is already satisfied.
- **The resolution-based-angle path is opt-in.** It needs `--auto_resol_angles` (`ml_optimiser.cpp:217/1026`) and is forced on only for gradient refinement (`2527`).
  - In default classic auto-refine, the resolution gate is just the 1-stall counter.
  - The note quotes the `do_proceed_resolution` code correctly.
- **The double-step never fires under defaults.**
  - Its guard is `healpix_order + 2 < autosampling_hporder_local_searches − 1`. With the default local order of 4 (`ml_optimiser.cpp:738`), that requires order ≤ 0.
  - Refine3D starts at order 2.
- **Guardrail point 1 is wrong**, as the note's own correction suspected. The resolution is *not* computed "exclusively from one halfset's wsum_model". Now verified:
  - `current_resolution` comes from the first shell where `data_vs_prior_class < 1` (`ml_optimiser.cpp:5615-5630`).
  - In gold-standard mode, `data_vs_prior` is computed from the half-map FSC in `BackProjector::reconstruct` (`backprojector.cpp:1096-1123`, `update_tau2_with_fsc`).
- **Guardrail point 4 mis-cites `5633-5660`** as "phase-randomised correlation". That code is the check for an FSC that "dipped below 0.5 and rose again", run on `data_vs_prior`.
- **Interaction with #21.** #5 changes the resolution gate and #21-S1 changes the hidden-variable gate of the same `if`. They must be designed and validated together.

### 3.2 Code spot-check
| claim | status |
|---|---|
| `ml_optimiser.h:92-94` constants | ✓ |
| `5678-5695` raw comparison | ✓ |
| `9792-9810` step-down condition | ✓ (the block is at 9795-9812) |
| `9893/9900/9937` | ✓ roughly: `new_hp_order` at 9893, `setOrientations` ≈9898, counter reset 9936-9937 |
| `10155-10160` checkConvergence | ✓ |
| `3579`, `3333` | ✓ |
| `5633-5660` "phase-randomised" | ✗ (see above) |
| `596` do_blush | ✓ |

### 3.3 Verdict
**REVISE, and MERGE** into WP-SCHED together with #21:
- restate the root cause;
- delete the double-step, re-gate it, or move it to the gradient-refinement path;
- fix the guardrail text and citations;
- keep `isReferencePlateau()` only if R1 survives.

### 3.4 Speedup and measure-first
- Model: it saves at most 1 iteration per global stage (2-3 stages), and only when resolution was creeping up and the hidden-variable gate was already satisfied. That is **0-8 % wall-clock**, mostly in cheap early stages.
- **Measure first: yes, and it is cheap. Experiment M3 (§13):**
  - replay job019's per-iteration `run_itNNN_optimiser.star`, `model.star` and `sampling.star`;
  - for each step-down, record which gate was the limiting one, and the iteration at which the slope trigger would have fired.
- Go if the saving, weighted by each stage's iteration cost, is at least 5 % of wall-clock.

### 3.5 Dependencies
- #21 (same trigger).
- R1, as a consumer of `isReferencePlateau` (probably moot).
- #13a in T2 (gradient-path constants).

### 3.6 Work package
See WP-SCHED (§8.6).

---

## 4. #6/12a — Per-Particle CTF-Envelope Fourier Cutoff
Note: `T3-Per-Particle-CTF-Envelope-Fourier-Cutoff.md`

### 4.1 Mathematics and framework
- **Framework (round-3 version): compliant.**
  - It is a declared per-particle forward-model mask, identical in the E- and M-steps.
  - It is recomputed each iteration, before the E-step, from metadata plus the global SSNR. That gives it the same status as `current_size`.
  - Because it is a declared model choice, it needs **no** discard-mass certificate.
  - Calling `I_lost ≤ δ_info·I_tot` an "adaptive_fraction-style provable" bound overclaims. It is an *expected* (Fisher-type) information loss under the model, not a deterministic bound. It is fine as a selection rule; rename it.
- **The physics basis is weak for the test data.**
  - RELION's likelihood CTF has no coherence envelope (the note says so itself), so `E_i(k)` would have to be a *declared* spatial-coherence envelope `exp(−(π·α·Δf·k)²)`.
  - For FEG data (α ≈ 0.01 mrad) at 3.9 Å and Δf = 2.5 µm: π·1e-5·2.5e4·0.256 ≈ 0.2, so E ≈ 0.96.
  - So rule 4 will almost never truncate, which the note's rule 6 admits. **Expected saving on beta-gal ≈ 0.**
- **The defocus-dependent loss that is physically real in RELION's E-step is delocalisation against the particle mask.**
  - The E-step scores *masked* images (`img` vs `rec_img`/`Fimg_nomask`, `ml_optimiser.cpp:6262-6301`).
  - At 3.9 Å and Δf = 2.5 µm, the delocalisation distance is R = λ·Δf·k ≈ 0.0197·2.5e4·0.256 ≈ 126 Å, which is larger than the 100 Å mask radius. Most high-resolution signal of high-defocus particles is cut off by the mask.
  - A metadata-only overlap-fraction envelope `D_i(k)` (from λ, Δf, mask radius and particle radius) is the defensible `E_i`.
  - **But** the M-step backprojects the *unmasked* image, which keeps delocalised signal out to the box edge. Forcing the same truncation in the M-step (framework rule 2) **throws away M-step information that RELION currently uses**.
  - So `δ_info` must be evaluated on *both* the E-step (masked) and M-step (unmasked) information, and the FSC impact must be measured.
- **Coupling holes:**
  - R1's list of events that force a full search must include any change of `k_lim(i)`.
  - #21-S3 compares objective values across iterations, which is invalid when `k_lim` changes.
  - `k_lim` should be rounded to the #20/#24 shell-block boundaries, not to "3 sizes per optics group". With radius-sorted K, a per-row prefix costs nothing (§1.6).
- Routing `|X|²` to `wsum_sigma2_noise` above `k_lim` is correct, and the σ² bias monitor in rule 4 is right.

### 4.2 Code spot-check
| claim | status |
|---|---|
| `6833-6840` per-optics-group size | ✓ |
| `10514` DEFOCUSU read | ✓ (inside `getMetaAndImageDataSubset`, defined at 10305) |
| `6301` backprojection window at `image_current_size` | ✓ (masked/unmasked selection at 6299) |
| `makeKernel(imgX,imgY,imgZ,imgMaxR)` | not re-checked |

### 4.3 Verdict
**REVISE:**
- replace the coherence-envelope `E_i` with a declared delocalisation/mask-overlap model (or a user-declared α);
- add a term for M-step information loss;
- round `k_lim` to shell blocks;
- add the R1 and S3 couplings;
- rename the "provable" bound.

### 4.4 Speedup and measure-first
- Coherence model on FEG data: ≈0-3 % of E-step time.
- Delocalisation model: 5-20 % of fine-pass pixel work, but only if the high-defocus tail is large, and at some cost to the map.
- **Measure first: yes. Experiment M4** (metadata only, ½-1 agent-day). For job019's particles, under both models, report:
  - the `k_lim` distribution;
  - the pixel×particle work removed from the fine pass;
  - the fraction of M-step CTF² weight removed per shell.
- Go if at least 15 % of fine-pass work is removed with at most 1 % CTF²-weight loss below the FSC = 0.143 shell. Then confirm with L2 (FSC and poses) and L3.

### 4.5 Dependencies
- #24 (per-row K limit; radius-sorted K).
- #20 (`K_max(i)`).
- R1 refresh rule.
- #21-S3.
- #26 C1: C1's box already includes a delocalisation margin. The two must agree on one delocalisation model.

### 4.6 Work package (WP-CTF, only if M4 is a go)
- **Scope:** per-particle `k_lim` as a forward-model mask in the E-step (diff2 prefix) and the M-step (windowing of backprojection data and weight, σ² accounting).
- **Steps:**
  1. A `k_lim` calculator and metadata column, frozen at the start of each iteration.
  2. E-step prefix via the K limit: on the old kernels, one size per bucket; on #24, a K limit per row.
  3. Per-particle windowing of `Fimg_nomask`/`Fctf` in storeWeightedSums, with σ² routing.
  4. Per-shell monitors for σ² bias and information loss.
- **Tests:**
  - L1: diff2 matches a reference truncation exactly.
  - L2 at G3/L4/L5: stage times for diff2_fine and BP; pose agreement with the flag-off run (median and 95th-percentile angular error, degrees); per-shell σ² change.
  - L3: FSC 0.143 within 1 shell of baseline; resolution per defocus tercile.
- **Effort:** 8-12 agent-days on the old kernels, or 4-6 on top of #24.

---

## 5. #11/12b/14/17 — Adaptive Budget: R0, R1 Certified Support Reuse, R2
Note: `T3-Per-Particle-Adaptive-Budget-and-Convergence.md`

### 5.1 Mathematics and framework

**R1 is the only Tier-3 mechanism that could save an order of magnitude, because excluded samples cost nothing (not even a block-0 lower bound). As specified, it is unsound under default RELION settings, and it would fail to certify even if those settings were changed.**

1. **It cannot certify, by construction.**
   - `S_i` is the adaptive_fraction support, so the excluded set carries ≈(1 − adaptive_fraction)·Z ≈ 1e-3·Z, while δ_reuse = 1e-3.
   - The bound `Π_t·exp(−(B_lb − d_S))` charges every excluded sample at the *best* excluded diff2. Π_t ≈ the number of samples, because priors are mean-normalised.
   - So the bound exceeds the true tail by roughly (threshold weight)/(mean excluded weight), which is ≫ 1.
   - Even with zero drift: available gap `d_excl − d_S ≈ ln(p_max·N_s/(k·(1−af)))`; required gap `≈ ln(N_s·p_max/δ)`. The difference is `ln(δ/(k(1−af)))`, which is negative for any k > 1 when δ = 1 − af.
   - **Fix:** store a *deeper* support with an explicit gap: `S_i = {z : d(z) ≤ d_min + Δ_store}`, with `Δ_store ≥ ln(Π/δ) + drift budget`. Optionally also store a **tail histogram** (prior mass and lower diff2 edge, 32-64 bins) and apply the drift correction bin by bin.
2. **Grid perturbation (§1.5).**
   - The default `--perturb 0.5` re-randomises the grid every iteration, so the poses excluded at t were never evaluated.
   - **Fix:** a "perturbation epoch" for the whole run, independent of particles: re-randomise only at iterations that force a full search anyway (grid step-downs). This is compliant: every particle gets the same grid, and the model is unchanged.
   - It does change baseline behaviour, so measure resolution with and without it (M2, L3).
3. **Offset and local-window re-centring (§1.5).**
   - Store absolute poses.
   - Force a full search when the rounded old offset changes, or when the local window moves so that never-evaluated orientations enter it.
   - Alternatively, bound the new entries with #20's data-only reverse-triangle fill.
4. **Missing drift terms:**
   - drift of X from norm correction (`ml_optimiser.cpp:6260`);
   - drift of the scale correction, and `|CTF_eff| ≤ scale_correction` instead of `|CTF| ≤ 1`;
   - the trilinear neighbourhood: `M_s(k)` must be the max over the widened band [k−1, k+1], because interpolation neighbours lie up to √3/pad ≈ 0.87 px away in radius.
5. **σ² changes.**
   - Scaling the whole `d_excl` by `r_min` loses `(1 − r_min)·N` nats, because `d_excl` (≈ N_coarse) is mostly noise floor. Example: 100 nats for a 2 % σ² rise in a single shell at N = 5000.
   - **Fix:** split `d = ½‖X‖²_w + ρ(z)`, where the first part does not depend on pose and is recomputed fresh each iteration. Scale only ρ, with a separate ratio per band, and bound sign changes via `|ρ_b| ≤ a_b·B_b + ½B_b²`.
6. **current_size / coarse size.**
   - R1 works in pass 0, i.e. at `image_coarse_size`.
   - The coarse size stays constant between step-downs once current_size exceeds it, but it grows every iteration early in the run (`ml_optimiser.cpp:5795`).
   - New shells keep the excluded lower bound valid, but they add ≈N_new nats to `d_S`, so the certificate fails.
   - A decrease invalidates the bound (a full search is forced, correctly).
   - The note's text says "shells up to current_size". It should say coarse size, and partial sums should be stored per band.
7. **The √N wall remains after all these fixes.**
   - Certification needs `2√(N·D) ≲ Δ_store − ln(Π/δ)`.
   - With N ≈ 5×10³-2×10⁴, D must stay below ≈0.05-0.5 nats of *worst-case* reference + norm drift (applied uniformly to all poses).
   - Model: that only happens in quasi-static late iterations, e.g. ≈0.2 % relative change of the reference and ≤0.1 % change of norm.
8. **R0 and R2.**
   - **R0** (composite score) is legitimate, since it only decides attempts and order. It is useful only if R1 survives.
   - **R2** is legitimate, since it only affects the stopping statistic. It is a crude version of κ-weighting; keep it as the #21 fallback.

### 5.2 Code spot-check
| claim | status |
|---|---|
| `healpix_sampling.cpp:695`: sigma sets the support | ✓ (`selectOrientationsWithNonZeroPriorProbability`, defined at 695); calls at `ml_optimiser.cpp:5983, 6030` ✓ |
| `9177` monitorHiddenVariableChanges | ✓ |
| `9263-9272` averaged to scalars | ✓ |
| `9219-9222` sum_changes accumulators | ✗ they are at **9251-9255**; lines 9217-9224 extract offsets |
| `10155-10158` | ✓ |
| "\|CTF\| ≤ 1" | ✗ the GPU applies X/(scale·ctf) and multiplies corr_img by scale² (`acc_ml_optimiser_impl.h:1244-1268`, `acc_helper_functions_impl.h:191-195`) |
| "translations only change phase" | ✓, but the translation grid itself moves (perturbation, rounded re-centring) |

### 5.3 Verdict
- **R1: REVISE (major)**, gated on M2. If M2 fails, DROP R1 and keep only "previous support as seed" inside #20.
- **R0: DROP**, unless R1 survives.
- **R2: MERGE** into #21 as the fallback.

### 5.4 Speedup and measure-first
- As written: 0. It never certifies, and it is unsound under perturbation.
- Fixed version: model 0-5 % overall, concentrated in the last 1-3 iterations. If the reference is quasi-static, it could save 30-60 % of those iterations' coarse and fine work.
- **Measure first: mandatory. Experiment M2 (§13).**

### 5.5 Dependencies
- #20 (seed reuse; reverse-triangle fill for never-evaluated samples).
- #24 (ragged GEMM for the restricted re-evaluation).
- #5/#21 (step-down timing = refresh points).
- #6 (`k_lim` refresh).
- MPI metadata (the persistent store must survive dynamic reassignment of particles to ranks).

### 5.6 Work package (WP-R1, only if M2 is a go)
- **Steps:**
  1. A run-level perturbation-epoch flag, with an A/B resolution check.
  2. A deep-support store (absolute poses) plus tail histogram, gathered over MPI.
  3. A model-history ring per halfset and band: max|ΔV| over the widened band, σ², scale, avg_norm.
  4. The certificate, with the split of item 5 and the norm/scale terms.
  5. Two-phase scheduling: certify, otherwise run a full search in the same iteration.
- **Tests:**
  - L2 at L4/L5, on replays of consecutive iterations. Report:
    - certificate pass rate;
    - stage speedup of diff2_coarse and diff2_fine;
    - **discarded-mass audit** against an exact run on the same inputs: true excluded mass ≤ bound for 100 % of accepted particles (report the max and the 99.9th percentile);
    - pose agreement with the exact run;
    - significant-set Jaccard.
  - L3: FSC 0.143 and iteration count vs baseline. Run both arms with the epoch flag on, plus one baseline with default perturbation.
- **Effort:** 10-14 agent-days.

---

## 6. #19 — Freezing and Giving Up (no new mechanism)
Note: `T3-Freezing-and-Giving-Up-Null-Component.md`

### 6.1 Mathematics and framework
- **Correct, keep the reasoning:** the scope rule, and the withdrawal of the null component.
- The no-skip lemma is correct but trivial: any certificate needs at least one fully evaluated sample.
- **Inconsistency 1.**
  - Part 1(i) correctly shows that a perturbation bound on a stale posterior is vacuous, because `√(2d)·D_t ≈ √N·D_t`.
  - R1's drift bound contains the same `2√(d_excl·D)` factor (§5.1 item 7).
  - Yet the note treats R1 as a working freeze. It only works when D is tiny.
- **Inconsistency 2.**
  - The "Considered and rejected" section, echoed in design doc §3, recommends in-run **quarantine** as the "honest alternative": zero a particle's M-step weight when Λ_i stays low, and re-admit it periodically.
  - That is a behaviour-dependent M-step change, which the round-5 rule forbids. The note's own guardrail says any action on diagnostics must be "a curation decision outside the EM loop".
  - Quarantine must either be deleted or restricted to an **offline, user-approved curation step between runs**.
- **Cost line (minor):** "|S_i|·(K_0/K_max)²" assumes blocks defined by radius, while #20 defines blocks with equal pixel counts (block 0 = 1/m of the work).

### 6.2 Verdict
**MERGE / ARCHIVE.** Keep it as the record of the reasoning:
- move the scope rule and the no-skip lemma into design doc v2 §3;
- delete or reword the in-run quarantine;
- archive the note.

### 6.3 Speedup / measure-first / dependencies / work package
- Speedup: 0 on its own.
- The Λ_i diagnostic costs 0.5 agent-day inside WP-BNB. It is free to compute, because `highres_Xi2`/`sqrtXi2` already exist.
- Depends on R1 and #20.

---

## 7. #20 — Need-Based Sampling Gate (certified shell-block branch-and-bound)
Note: `T3-Need-Based-Sampling-Gate-Branch-and-Bound.md`

### 7.1 Mathematics and framework
- **The per-shell reverse-triangle lower bound is correct:** `‖X_k − CP_k‖ ≥ (a_k − ‖CP_k‖)₊ ≥ (a_k − B_k)₊` whenever `B_k ≥ ‖CP_k‖`. Three corrections:
  - **`c_k(i)` must include `scale_correction²`** (the effective CTF, §1.5), plus the per-particle CTF B-factor and scale factor (already in the CTF array).
  - **`E_k(c,d)` must be computed on this iteration's perturbed grid**, i.e. after `resetRandomlyPerturbedSampling()` in `expectationSetup` (`ml_optimiser.cpp:4014`), not "after the M-step".
  - **Storage is tens of MB per class at fine orders, not "a few MB"**: e.g. 49k directions × ~100 shells × 4 B ≈ 20 MB. Taking the max over ψ needs the whole projection library for those directions. The alternative (max over the continuous shell energy, which does not depend on in-plane rotation, plus an interpolation bound) is looser.
- **The guarantee (item 7) is correct**, relative to baseline RELION (§1.3). Combining it with adaptive_fraction mixes the coarse and fine objectives; say so.
- **Prior-factor error** (§1.2): `pdf_class·pdf_orientation·pdf_offset·pdf_direction` counts the prior twice over.
- **Tightness (§1.1).**
  - The model says pruning happens only at the last block, only in global searches, and only for high-SNR particles.
  - Fine pass: the candidates are children of coarse-significant cells, so the discrimination between them is small. A certified removal of less than 1e-3 total mass removes few samples.
  - The one real fine-pass opportunity: coarse-significant cells that become negligible under the higher-resolution fine objective. M1 must measure this specifically.
- **FP16, C1, C2, C3:** see §1.3-1.4. C2 is incompatible.
- **"Multi-level" is ambiguous.** It means shell blocks and passes, not HEALPix levels (§1.7). Rename it "shell-block branch-and-bound".
- **Formatting:** the YAML frontmatter is duplicated.
- **GPU realism:**
  - A "persistent-thread work queue over (particle, block)" with per-sample survivor lists conflicts with #24's dense batched GEMM.
  - The workable design is pruning per tile, with a separate budget per tile, and ragged GEMMs for the surviving samples (§1.6).
  - Every sample costs at least block 0 (1/m of the full cost), so the saving is at most (1 − 1/m) of the pruned samples' work.

### 7.2 Code spot-check
- ✓ `diff2.cuh:23/192` kernels; the two-pass structure of `getAllSquaredDifferences` (`ml_optimiser.cpp:4557-4617`); CC gating (`acc_helper_functions_impl.h:172-175`).
- ✓ The highres-Xi2 constant beyond `current_size` cancels (`acc_ml_optimiser_impl.h:1287-1295`).

### 7.3 Verdict
**REVISE + MEASURE FIRST:**
- fix the prior product, the `c_k` scale term, the timing and size of `E_k`, the wording on objective and guarantee, and the frontmatter;
- redesign it as a tile-level epilogue inside #24;
- if M1 misses the go threshold, **park** it and keep the lower-bound code as a diagnostic only.

### 7.4 Speedup and measure-first
- Model:
  - 0-15 % of coarse diff2 in G2/G3, for high-SNR particles;
  - ≈0 in L4/L5;
  - fine pass unknown until M1;
  - overall E-step 0-5 % on today's kernels, and less after #24.
- **Experiment M1 (§13) decides.** Go if either:
  - (a) at least 25 % of coarse pixel×sample work can be certifiably pruned in G2/G3 at δ = 1e-3, with FP16 margins included; or
  - (b) at least 20 % of fine-pass work can be pruned in L4/L5.

### 7.5 Dependencies
- **Hard:** #24 (shell-blocked K, ragged survivors, margins) and the radius-sorted layout.
- **Soft:** #6 (`K_max(i)`), #22A (seeds), R1 (seeds), #26 (objective declaration; C3 ring blocks).
- **Consumers:** #28 (catch-up, corrected per §1.7) and #19.

### 7.6 Work package (WP-BNB, only if M1 is a go; built inside #24)
- **Steps:**
  1. Radius-sorted K and shell-aligned blocks in the #24 library and particle builders.
  2. In the epilogue: per-block FP32 partial sums, `½‖X_b‖²`, exact `A_b`, and Cauchy-Schwarz margins.
  3. Seed tiles (previous pose, i.e. R1/#22A ordering) → `d_ref`, `S_lower`.
  4. Budget test per tile, with margins clamped at 0; compaction.
  5. Ragged GEMM for surviving samples.
  6. Certificate metadata: `mass_retained_lower_bound`, shell-depth histogram, Λ_i.
- **Tests:**
  - L1: kernel micro-benchmark replaying captured inputs; survivors' final diff2 must be bit-identical to the unpruned GEMM.
  - L2 at G2/G3/L4/L5 (~1000 particles). Report:
    - per-stage timers (coarse GEMM, epilogue, fine, sort/significance);
    - **discarded-mass audit** against a flag-off exact run: true pruned mass ≤ certified bound for 100 % of particles, with the distribution logged;
    - TV distance to the exact posterior;
    - significant-set Jaccard ≥ 0.999;
    - agreement of the max-posterior pose (fraction identical; angular difference) with the exact run and with job019 poses.
  - L3: FSC 0.143 within 1 shell; iteration count unchanged.
- **Effort:** 12-18 agent-days on top of #24.

---

## 8. #21 — Contribution-Weighted Convergence (S1/S2/S3)
Note: `T3-Contribution-Weighted-Convergence.md`

### 8.1 Mathematics and framework
- **Framework: compliant.** S1-S3 only affect stopping and the schedule.
- **Jensen** `0 ≤ κ_i ≤ ε_i`: correct, given weights normalised over the significant set.
- **S1 changes what RELION's thresholds mean.**
  - RELION's hidden-variable gate is *relative*: it fires when changes are within 3 % of the smallest so far, or below 40 % of the sampling step (`ml_optimiser.cpp:9285-9297`).
  - The κ-weighted mean is dominated by sharp, high-κ particles whose Δθ is small. It falls well below the unweighted mean, so the 0.40-of-step threshold fires much earlier.
  - Those thresholds were tuned for the unweighted statistic. **S1 needs re-tuned thresholds**, or the step-down behaviour changes silently. Risk: local searches start early with a poor reference and lock in the prior centres.
- **S2 is a loose bound on a quantity RELION already computes exactly.**
  - `|FSC_k(t) − FSC_k(t−1)|` can be read directly: the per-iteration FSC is in `model.star`.
  - The arcsin triangle bound is mathematically correct (angle(a, a+δ) ≤ arcsin(‖δ‖/‖a‖); cos is 1-Lipschitz), but strictly weaker than the exact difference.
  - Use the exact ΔFSC instead, or keep `‖ΔV_k‖/‖V_k‖` as a measure of how much the model moved. Do not call it a "certificate".
  - A small one-step change does not prove convergence, because EM can crawl. The note concedes this under "Limits".
- **S3 is ill-defined in gold-standard auto-refine.**
  - tau2 is set from the FSC (`update_tau2_with_fsc`, `backprojector.cpp:1096-1123`). It is not obtained by climbing a fixed objective.
  - RELION does not compute `log p(V|tau2)`.
  - The summed log-likelihood changes with `current_size`, coarse size, `k_lim` (#6) and the grid.
  - So ΔF only means something within a run of iterations where all of these are fixed. Restrict S3 to such windows, or drop it.
- **Cost is understated.** "One complex accumulate per band pixel per significant sample, near-zero" is not accurate:
  - The current wavg kernel is limited by atomics: 3 atomics per pixel per orientation (`wavg.cuh:147-149`).
  - `m_i` needs the reference shifted into the particle frame (one extra phase product per translation) and 2 more atomics per band pixel.
  - The band is ≈40 % of pixels.
  - Model: +10-50 % of wavg time on today's kernel; close to free if folded into #24's wavg GEMM.
- **Formatting:** the YAML frontmatter is duplicated.

### 8.2 Code spot-check
| claim | status |
|---|---|
| wavg accumulates `wdiff2s_AA/XA` per pixel | ✓ (`wavg.cuh:147-149`; SYCL `wavg_impl.h:30`) |
| half-maps written every iteration | ✓ (standard `run_itNNN_half{1,2}_class001.mrc`) |
| sampling-advance and convergence counters | ✓ (`9290-9306`, `10155-10160`) |

### 8.3 Verdict
**REVISE:**
- keep S1, with re-tuned thresholds and the N_eff guard;
- replace S2 with the exact ΔFSC per shell (keep ‖ΔV‖/‖V‖ as a diagnostic);
- restrict S3 to windows with a fixed configuration, or drop it;
- restate the cost;
- MERGE with #5 into WP-SCHED.

### 8.4 Speedup and measure-first
- Model: 0-15 % fewer iterations, depending on the data. The upper bound is about 1 iteration per stage plus the final waiting iteration.
- **Measure first: yes.**
  - **M3 (L0 replay of job019 logs):** unweighted vs proxy-weighted statistics per iteration; exact ΔFSC; the iteration at which each trigger would have fired.
  - **L2 κ dump:** an instrumented build writes κ_i, coh_i and Δθ_i per particle for 3-4 iterations at G3/L4/L5, to calibrate the thresholds.
- Go if the counterfactual saves at least 2 iterations after order 3, or at least 10 % of wall-time (weighted by stage cost).

### 8.5 Dependencies
- #5 (same `if` statement).
- R2 (fallback).
- #24 (where κ goes in the wavg GEMM).
- #6 (S3 is invalid across `k_lim` changes).
- #28 (convergence statistics with newcomers: κ needs no per-particle history, so it fits).

### 8.6 Work package (WP-SCHED = #5 + #21 + R2)
- **Steps:**
  1. The M3 replay tool.
  2. A κ/coh accumulator in wavg (band only), with MPI reduction of Σκ, Σκ², Σκ·Δθ and Σκ·Δoffset.
  3. The weighted statistic, with the N_eff guard, the R2 fallback, and re-tuned thresholds.
  4. The exact ΔFSC per shell, replacing the wait counter. Evaluate #5's slope trigger as an option in the same harness.
  5. Save the new state in `optimiser.star` so runs can be continued.
- **Tests:**
  - L2: check the κ dump (Jensen holds; N_eff).
  - L3: two full auto-refines (flag off / flag on) on the 4501-particle set. Report:
    - iteration count per HEALPix stage;
    - total wall-clock;
    - final FSC 0.143 (Å) and B-factor;
    - angular accuracy against job019 poses (median, 95th percentile);
    - fraction of particles whose final pose differs by more than 1 sampling step.
- **Effort:** 5-7 agent-days.

---

## 9. #22 — Defocus-Cohort Seeding and Prior
Note: `T3-Defocus-Cohort-Seeding-and-Prior.md`

### 9.1 Mathematics and framework
- **Part A (the choice of seed does not affect validity):** correct, with the right preconditions (seeds on the grid, exact scores, per-halfset tables frozen at E-step start).
  - Its value is at most work(default seed) − work(oracle seed). Under #20's model (pruning only at the last block) that is tiny.
  - Seeds also do not need cohorts: after iteration 1, every particle has a previous pose (absolute, remapped through the perturbation).
- **Part B breaks the vault's own round-5 rule.**
  - #19 point 3: "a compute saving may not come from a change to the model or the M-step". The defocus-conditional prior is a new model parameter, estimated in the M-step, offered as a speed-up.
  - **`pdf_class` is not an E-step factor** (§1.2), so "replace `pdf_class[c]`" does nothing in the E-step.
  - The gain is capped by I(direction; defocus_bucket), which enters as −log π. Expect far below 1 nat on average, against pruning thresholds of ~20 nats.
  - Beta-gal (D2) only runs global searches in early iterations.
- **Part C (rejection):** the conclusions agree with §1.1. The "4.8N" figure was not re-derived here, but its direction matches.

### 9.2 Verdict
- **A: MERGE** into WP-BNB as an option for seed ordering (low priority).
- **B: DROP.** It breaks the boundary rule, `pdf_class` has no E-step effect, and the gain is negligible.
- **C:** keep as a record of a rejected idea.
- **ARCHIVE** the note after the merge.

### 9.3 Speedup / measure-first / dependencies / work package
- Speedup ≈0. A is worth at most a few % of #20's own gain.
- A's measure-first is part of M1: record `s_i(r_default) − min s_i` per particle.
- Depends on #20.
- Effort: 0.5-1 agent-day inside WP-BNB.

---

## 10. #23 — Per-Particle HEALPix Order
Note: `T3-Per-Particle-Healpix-Order-Gradient-Certified-Stop.md`

### 10.1 Mathematics and framework
- **Part A's conclusion stands (reject an angular ceiling derived from metadata), but its supporting contrast with #6 is wrong.**
  - It claims #6's cutoff "bounds the forward operator deterministically for every noise realisation via `E_i` (~exp(−B·k²/4))".
  - RELION's forward CTF has no such envelope: rlnCtfBfactor is normally 0, and #6 itself says the likelihood CTF has none.
  - #6 uses an *expected-information* rule, not a deterministic bound.
  - The contrast should rest on a different point: a declared model mask needs no bound, whereas an angular grid is a quadrature, not a model term.
- **Part B's claims are incorrect.**
  - (i) "Does not depend on N_pix at all" is false. The second-order remainder contains `−Re⟨R_c, Q(u)⟩_W ≤ ‖R_c‖_W·‖Q(u)‖_W ≈ √N_pix·½r²·M2`. That still scales with √N; it is only damped by r².
  - (ii) RELION's projector uses trilinear interpolation, which is only continuous (C⁰), not smooth. The gradient jumps at voxel boundaries, so the remainder is **first order** in |u| at those points, which brings back the G2-type √N·Λ term. The proposed "kink correction" is the dominant term, not a correction.
  - Switching to a smooth interpolant would change the forward model of every projection, i.e. a global model change.
  - Net: there is no evidence the bracket ever closes at ε ≪ 1.
- **Part C's rejection is correct** (category error, incidental-parameter collapse, double counting).

### 10.2 Verdict
**ARCHIVE** as a record of rejected ideas:
- A: rejected, with corrected reasoning.
- B: DROP. Revisit only if a future study of a smooth projector appears.
- C: rejected.

### 10.3 Speedup / measure-first / dependencies / work package
- Speedup: 0.
- Optional zero-cost diagnostic, only to close the question: log `B_c(r)` against ε in M1, using exact children.
- No work package.

---

## 11. Stub notes (redirects): identify and archive

| stub file | original # | redirects to | inbound links | action |
|---|---|---|---|---|
| T3-Dynamic-Probability-Pruning.md | #4 | T3-Certified-Partial-Shell-Bound-Pruning | none | ARCHIVE |
| T3-Direction-Dependent-Sampling-and-Box-Size.md | #18 | T3-Certified-Partial-Shell-Bound-Pruning | from T3-Certified-Partial-Shell… and T3-Defocus-Cohort… | ARCHIVE (Obsidian resolves links by filename, so moving the file to `_archive/` keeps them working) |
| T3-Per-Particle-Fourier-Cutoff.md | #6 | T3-Per-Particle-CTF-Envelope-Fourier-Cutoff | none | ARCHIVE |
| T3-Per-Particle-Adaptive-Search-Subsetting.md | #11 | T3-Per-Particle-Adaptive-Budget… | none | ARCHIVE |
| T3-Unified-Quality-Tiered-Resolution-and-Sampling.md | #12 | split between Adaptive-Budget and CTF-Envelope | none | ARCHIVE |
| T3-Composite-Quality-Score-Cohort-Normalized.md | #14 | T3-Per-Particle-Adaptive-Budget… | none | ARCHIVE |
| T3-Quality-Aware-Convergence-and-Late-Iteration-Shrinkage.md | #17 | T3-Per-Particle-Adaptive-Budget… | none | ARCHIVE |

**Active notes that become records of reasoning or of rejected ideas after this review:** #19, #22 and #23, plus #4/18 as the derivation of the lower-bound building block. Move them to `_archive/` once their surviving content is folded into design doc v2.

**Active build candidates**, each gated by its measurement:
- #5 + #21 (WP-SCHED)
- #6/12a (WP-CTF)
- #20 (WP-BNB)
- R1 (WP-R1)

**Stale inbound text to fix when archiving:**
- `99-Implementation-Roadmap.md:84-85, 93` still credits the withdrawn #4/#11/#12/#14 tiering with a ribosome speed-up.
- The `T3-Per-Particle-Adaptive-Budget…` link at line 85 appears twice.

---

## 12. Review of 02-Tier3-Design-Doc.md

**Verdict: REVISE (rewrite as v2).** Errors and gaps:

1. **Section references are off by one throughout.**
   - In the phase graph: "§5 below" for the CTF cutoff is actually §6; "§6" for pruning is §7; "§7" for B&B is §8; "§8" for the FSC schedule points to a section that **does not exist**; "§6-note's R1" is §9; "§9" for convergence is §10.
   - In §7 step 5, "§6's certificate" means §9.
2. **#5 is missing**, although the doc claims "7 active mechanisms". There are only 5 mechanism sections (§6-§10), and #19 appears only as a non-goal. #22 and #23 (added later) are absent.
3. **§7 step 2: `U(z)` double-counts priors** (`pdf_orientation·pdf_direction`, plus `pdf_class`); see §1.2. The same error appears in §8 step 4 via #20.
4. **§9 step 3 (R1):**
   - "|CTF| ≤ 1" is false because of the scale correction.
   - The norm-correction drift and the trilinear band widening are missing.
   - R1 cannot certify by construction (S_i is the adaptive set and δ_reuse = 1 − af).
   - R1 is unsound under per-iteration grid perturbation and offset/window re-centring (§5.1).
   - The list of events that force a full search omits perturbation, changes of the rounded offset, window moves, and `k_lim` changes.
5. **§4.2 cites the CPU sort "at line 8138".** It is at 8159, and the GPU path (the actual target) is `acc_ml_optimiser_impl.h:2269-2270/2497-2498`. On GPU this item belongs to #25.
6. **§4.4's model-history ring** serves two different statistics: R1 needs max |ΔV| (over a widened band), and S2 needs the L2 norm ‖ΔV‖. Store both. S2 itself should become the exact ΔFSC.
7. **§10 S3** is ill-defined when tau2 comes from the FSC in gold-standard refinement (§8.1).
8. **§3 recommends in-run quarantine** as the honest alternative. That contradicts the round-5 rule that freezing and giving up are E-step-only (§6.1).
9. **§1's claims are wrong or misleading.**
   - "Tier 3 is the highest-leverage tier" contradicts 03 (where Tier 3 is build step 9) and §1.1 of this review.
   - "Re-search the whole orientation grid an eleventh time" is misleading: in local searches RELION already searches only a ±3σ window around the previous pose (`ml_optimiser.cpp:5994-6013`).
10. **§8 guarantee wording:** the guarantee is relative to baseline RELION's coarse truncation (§1.3), and "across the whole run" should read "within one iteration".
11. **No co-design with #24/#26/#28.** The doc predates them, and its required refactors ("two-stage diff2 kernels", "persistent-thread work queue") target kernels that #24 replaces (§1.6).
12. **Validation (§11) is incomplete.** It lacks:
    - a discarded-mass audit against an exact run;
    - replays per regime (G2/G3/L4/L5);
    - pose agreement against job019 poses.
    - §12's open questions are the right ones but have no experiments attached. §13 below supplies them.
13. **Phase ordering.** The doc puts the largest refactor (#20) before R1, and puts every build before any measurement. v2 should start with Phase M (§13), then WP-SCHED, then WP-CTF, WP-BNB (inside #24) and WP-R1, each gated.

---

## 13. Measurement program (L0 first; it decides every go/no-go)

All L0 work is Python/NumPy, optionally CuPy on the RTX 2000 Ada (8 GB). It reads job019 outputs only: the per-iteration `run_itNNN_{data,model,optimiser,sampling}.star` files and half-maps. Agents must not write into the dataset directory; copy inputs to a scratch directory first.

**Shared harness H0 (2-3 agent-days).** It must provide:
- STAR and MRC readers;
- the CTF in RELION's convention (including scale, B-factor and phase shift), whitening from `model.star` σ² (per optics group), and norm correction;
- a Fourier central-slice projector with padding 2 and trilinear interpolation, matching RELION;
- HEALPix grids per order, with RELION's psi step and translation grids (`offset_range`/`offset_step` from `sampling.star`);
- the coarse size, per the formula at `ml_optimiser.cpp:5780-5797`;
- the radius-sorted pixel permutation and shell blocks.

**Self-check (mandatory):** reproduce RELION's best pose and pmax for 50 particles at one iteration, with at least 90 % agreeing within one sampling step. If this fails, the harness does not match RELION and every number computed with it is void.

| exp | decides | method | metrics reported | go threshold |
|---|---|---|---|---|
| **M1** shell-block prunability | #4/18, #20, #22A, #23B (diagnostic) | 300 particles, stratified by defocus. Regimes G2 (order 2), G3 (order 3), L4, L5, each using the job019 half-map from a representative iteration (same halfset as the particle). Compute the full coarse diff2 for every sample, both exact (FP32/FP64) and with simulated FP16 (round Y and P; 4M product). Bounds for m ∈ {2, 4, 8}: zero fill; reverse-triangle fill with `B_k` (max over ψ); reverse-triangle fill with the exact `‖CP_b‖` per (particle, orientation). Budgeted prune at δ = 1e-3, with one global budget and with per-tile budgets. Audit against the true posterior. | fraction of samples and of pixel×sample work certifiably pruned, per block, regime and SSNR proxy; FP16 margin distribution; true discarded mass vs bound (must never exceed it); seed gap `s_i(r_default) − min s_i`; for the fine pass, the fraction of coarse-significant cells that are negligible under the fine objective | ≥25 % of coarse work in G2/G3, or ≥20 % of fine-pass work in L4/L5 |
| **M2** R1 certifiability | R1 (and R0) | Pairs of consecutive iterations at a constant HEALPix order (≥3 pairs in L4/L5, 1-2 in G3). Evaluate on a **fixed** grid (no perturbation) and on a perturbed grid. Get D_t from the half-maps (max per widened band, plus L2 norm), norm and scale changes from `data.star`/`model.star`, and σ² ratios. Compare the certificate as written with the fixed version (deep support Δ_store, tail histogram, split of `d`). | pass rate per regime; expected saved fraction Σ(1 − \|S_i\|/N_s); breakdown of D_t (reference vs norm vs scale vs σ²); distribution of \|S_i\| vs Δ_store | ≥30 % pass rate in L4/L5 with ≥20 % saved work in those iterations (fixed grid) |
| **M3** schedule replay | #5, #21, R2 | Parse job019's per-iteration optimiser/model/sampling/data files: HEALPix order, resolution, gate counters and changes per iteration; per-particle pose changes; proxy weights (pmax × frontier-band SSNR from the FSC); exact ΔFSC per shell vs the S2 bound; the iteration at which the slope detector and the weighted statistic would have fired. | which gate was limiting at each step-down; iterations saved per stage (an upper bound, valid only up to the point where the counterfactual run would diverge); wall-time saved, weighted by per-iteration cost from `run.out` timestamps or the #24 cost model | ≥2 iterations after order 3, or ≥10 % wall-time (#21); ≥5 % (#5) |
| **M4** `k_lim` distribution | #6/12a | Metadata only. Defocus distribution; `k_lim` under a coherence envelope (α ∈ {0.005, 0.01, 0.02} mrad) and under a delocalisation-mask overlap model (mask diameter from job019's `note.txt`). | fraction of fine-pass pixel×particle work removed; fraction of M-step CTF² weight removed per shell; σ²-bias bound per shell | ≥15 % of fine work removed with ≤1 % CTF²-weight loss below the FSC 0.143 shell |
| **M5** posterior concentration | sets expectations for all items | Per iteration, from `data.star`: `rlnNrOfSignificantSamples`, `rlnMaxValueProbDistribution`, changes in `rlnNormCorrection`, pose changes; split by defocus tercile. | distributions vs iteration and regime | informational only |

**L2 replay instrumentation**, for any work package that goes ahead:
- per-stage timers at the existing `CTIC/CTOC` labels (diff2 coarse/fine, sort, wavg, BP);
- per-particle dumps of: the certificate; the true discarded mass from a flag-off run on identical inputs (same random seed, same perturbation); significant-set Jaccard; pose change; κ (WP-SCHED only);
- regimes G2/G3/L4/L5, on the same ~1000-particle subset.

Total Phase M: **6-8 agent-days** (H0 2-3, M1 2, M2 1.5, M3 1.5, M4 0.5, M5 0.5).

### 13.1 Model used in §1.1 (reproducible)
- `k = 1..R`; `N_k = πk`; `f = k/318.6 Å⁻¹`; `SSNR_k = s0·exp(−300·f²/4)`.
- Wrong-pose discrimination: `N_k·SSNR_k·0.5`.
- Reverse-triangle slack: `min(2N_k√SSNR_k, N_k(1 + 0.5·SSNR_k))`. Zero-fill slack: `N_k`.
- Block boundaries at equal cumulative N.

This is a crude stand-in for M1. Replace it with M1's numbers.

---

## 14. Revised Tier-3 build order

1. **Phase M** (§13), 6-8 agent-days. No Tier-3 code is written before this.
2. **WP-SCHED (#5 + #21 + R2)**, if M3 is a go. It is the cheapest item, only changes the schedule, and does not depend on #24.
3. **WP-CTF (#6/12a)**, if M4 is a go. Preferably built on #24's per-row K limit.
4. **WP-BNB (#20 + #22A + Λ_i)**, if M1 is a go. Build it **inside** the #24 GEMM work, with shell-blocked K specified from the start (§1.6).
5. **WP-R1**, if M2 is a go, after WP-BNB. It reuses the ragged GEMMs for surviving samples and the reverse-triangle fill.
6. **Not built:** #4/18 on its own, #19, #22B, #23B, and R0 (unless R1 is built).

Rule kept from 02 §5: one flag per work package, each validated on its own before any are combined.

---

## 15. Summary table

| finding # | verdict | revised speedup (model unless measured) | measure first? (experiment) | deps (MOC #) | effort (agent-days) |
|---|---|---|---|---|---|
| 4/18 Certified partial-shell pruning (A' + B) | SUPERSEDED (A' → #20; B → #25) | A' zero-fill ≈0-5 % of coarse diff2; B <2 % of E-step on GPU | yes (M1, zero-fill column) | 20, 24, 25, 26 | 0 (B: 1-2 inside #25) |
| 5 FSC-driven angular schedule | REVISE + MERGE into WP-SCHED | 0-8 % wall-clock (at most 1 iteration per global stage); double-step never fires under defaults | yes (M3) | 21, 13a | inside WP-SCHED |
| 6/12a CTF-envelope cutoff | REVISE (delocalisation/mask model; M-step information loss; round to shell blocks) | coherence model ≈0-3 % of E-step on FEG data; delocalisation model 5-20 % of fine-pass pixels, at some map-quality cost | yes (M4) | 24, 20, 26 (C1), R1, 21 | 8-12 (4-6 on top of #24) |
| 11/12b/14/17 R1 support reuse | REVISE (major); DROP if M2 fails | as written: 0 (never certifies; unsound under perturbation); fixed: 0-5 % overall | yes, mandatory (M2) | 20, 24, 5, 21, 6 | 10-14 |
| 11/12b/14/17 R0 composite score | DROP (unless R1 is built) | 0 | via M2 | R1 | 0 |
| 11/12b/14/17 R2 convergence exclusion | MERGE into #21 as fallback | n/a | via M3 | 21 | inside WP-SCHED |
| 19 Freezing / giving up | MERGE / ARCHIVE (remove in-run quarantine) | 0 | no | R1, 20 | 0 (Λ_i: 0.5 inside WP-BNB) |
| 20 Shell-block branch-and-bound | REVISE + MEASURE FIRST (park if M1 fails) | 0-15 % of coarse diff2 in G2/G3; ≈0 in L4/L5; 0-5 % of E-step | yes (M1) | **24 (hard: shell-blocked K)**, 6, 22A, R1, 26; used by 28 | 12-18 on top of #24 |
| 21 Contribution-weighted convergence | REVISE (re-tune S1; S2 → exact ΔFSC; restrict or drop S3; restate cost) | 0-15 % fewer iterations | yes (M3 + L2 κ dump) | 5, R2, 24 (wavg), 6, 28 | WP-SCHED total 5-7 |
| 22 Defocus cohort (A/B/C) | A MERGE → #20; B DROP; C rejected (keep record); ARCHIVE | ≈0 (A ≤ a few % of #20's gain) | A via M1 seed-gap metric | 20 | 0.5-1 (A) |
| 23 Per-particle HEALPix | ARCHIVE (A and C rejected; B DROP) | 0 | optional diagnostic in M1 | 20 | 0 |
| Stubs #4, #6, #11, #12, #14, #17, #18 | ARCHIVE | n/a | n/a | n/a | 0.25 (move + link check) |
| 02-Tier3-Design-Doc | REVISE (v2) | n/a | n/a | all + 24/25/26/28 | 1-2 (rewrite after Phase M) |
| Phase M (new) | build first | enables all decisions | it is the measurement | shared H0 | 6-8 |

---

## 16. Factual and mathematical errors found (numbered)

**Mathematical / framework**

1. **#4/18's zero-filled lower bound is nearly vacuous.** It drops the pose-independent noise energy of the unevaluated shells (≈1 nat per complex pixel). Pruning then requires the low-shell discrimination to exceed N_{>k1}, i.e. thousands of nats. The MOC and 02 rate it "High".
2. **The prior product in `U(z)` double-counts.**
   - RELION's weights use only `pdf_orientation·pdf_offset` (`ml_optimiser.cpp:8016`), and `pdf_direction` already contains `pdf_class` (`5226-5231`).
   - #4/18 and #20 multiply in `pdf_class`. 02 §7 and #20 also multiply in `pdf_direction` again.
   - `U` is then not an upper bound, and the certificate fails for K>1 or a non-uniform `pdf_direction`.
3. **R1 cannot certify by construction.** With S_i = the adaptive_fraction set and δ_reuse = 1 − adaptive_fraction, the uniform tail bound exceeds δ even with zero drift.
4. **R1 ignores grid changes between iterations that RELION makes by default:**
   - random perturbation of the orientation and translation grids every iteration (`ml_optimiser.cpp:4014`; `healpix_sampling.cpp:167-174, 1810-1827, 1910-1930`);
   - re-centring on the rounded offset (`6105, 6267`);
   - re-centring of the local-search window (`5994-6013`).
   - So its "excluded set" contains poses that were never evaluated.
5. **R1's drift bound assumes |CTF| ≤ 1.**
   - The effective CTF includes `scale_correction` (`acc_helper_functions_impl.h:191-195`, `acc_ml_optimiser_impl.h:1244-1268`).
   - The bound omits the drift of X caused by norm correction (`ml_optimiser.cpp:6260`).
   - It also omits the trilinear ±1-shell widening of the per-shell max.
6. **R1's handling of σ² and image size loses its margin.**
   - It applies `r_min` to a total that is mostly noise floor, losing (1 − r_min)·N nats.
   - An increase in current_size or coarse size makes the certificate fail, because d_S gains ≈N_new nats.
   - R1's text defines diff2 "up to current_size", although it operates in pass 0 (coarse size).
7. **#19 Part 1(i)'s √N vacuity argument applies to R1 too,** yet the vault treats R1 as working.
8. **#20's realistic tightness was never evaluated.** Its own criterion (slack ≈ Σ 2N_k√SSNR_k) implies pruning mostly only at the last block, only in global searches, and only for high-SNR particles. The "High" rating in MOC/02 is unsupported.
9. **The TV-distance guarantee in #20, #19 and 02** holds relative to baseline RELION's coarse-truncated posterior, not the exact posterior. adaptive_fraction only bounds mass under the coarse objective.
10. **#20's reference constants have three errors.**
    - `c_k(i)` must include scale_correction².
    - `E_k(c,d)` must be computed after the per-iteration grid perturbation (in `expectationSetup`), not "after the M-step".
    - Its size is tens of MB per class at fine orders, not "a few MB".
11. **#24's certified FP16 margin is understated.**
    - It is ≈1.6·√N times the RMS error the MOC quotes (0.007-0.07). Model: ≈1.5-3 nats at order-3 coarse size, ≈8-16 nats at order-5 local size.
    - The 2u bound omits the FP32 accumulation term (≈2K·u₃₂ if tensor-core accumulation truncates).
    - It does not hold for the 3M complex method.
    - Approximating the norm term `A` by radial-shell sums voids the certificate.
12. **The partial-shell lower bound in #24's GEMM form has unstated conditions.** None of the notes says that it is valid only if:
    - the per-block `½‖X_b‖²` and `½‖CP_b‖²` terms are restored (the per-pixel GEMM score can be negative);
    - margins are subtracted per block and clamped at 0.
13. **#26 C2 subspace scores admit no lower bound**, so they cannot feed Tier-3 pruning. C1 and C3 certificates hold only with respect to the declared C1 or polar coarse objective. The vault applies "certified only" (Tier 3) and "statistical is OK" (#26) inconsistently.
14. **#28 calls the newcomer descent through HEALPix orders "exactly the multi-level certified B&B of #20".** #20's levels are shell blocks, and excluding cells across orders is exactly what G2 rejects. The descent is uncertified; that is acceptable only as a heuristic for choosing prior centres.
15. **#23 Part B's claim "does not depend on N_pix at all" is false.**
    - The second-order cross term `⟨R_c, Q(u)⟩` carries ‖R_c‖ ≈ √N.
    - With RELION's trilinear projector (continuous but not smooth), the kink term is first order, which brings back the G2 obstruction.
16. **#23 Part A's contrast** says #6's cutoff is a deterministic, envelope-based bound on the operator. RELION's CTF has no envelope, and #6 uses an expected-information rule.
17. **#6/12a's "provable, adaptive_fraction-style" `I_lost` bound** is an expectation under the model, not a deterministic bound. It is not needed anyway, because the mask is a declared model term.
18. **#6/12a's identical E/M truncation discards M-step information.** RELION backprojects unmasked images, which keep delocalised high-resolution signal. The E-step loss (masked image) and the M-step loss (unmasked image) differ, and both must be bounded.
19. **#21's S2 and S3 do not deliver what they claim.**
    - S2 is a looser bound on a quantity RELION computes exactly (the per-iteration FSC), so it is not a useful "certificate".
    - S3's "regularised EM objective" is not a fixed function in gold-standard auto-refine: tau2 comes from the FSC (`backprojector.cpp:1096-1123`), and the objective changes with current_size, coarse size and `k_lim`.
20. **#21's S1 changes the meaning of RELION's hidden-variable thresholds** (3 % of smallest, 40 % of step; `ml_optimiser.cpp:9285-9297`) without re-tuning them.
21. **#22 Part B** is a change to the model and M-step offered as an optimisation (which breaks the round-5 rule), and its `pdf_class` substitution has no E-step effect.
22. **02 §3 and #19 recommend in-run quarantine** (zeroing M-step weights based on particle behaviour), contradicting the round-5 rule that freezing and giving up are E-step-only.
23. **#5 has three problems.**
    - Its stated root cause (a noisy one-iteration stall) argues for a stricter gate, but its fix only adds an earlier trigger.
    - The double-step guard never fires with defaults (start order 2, local order 4).
    - "Never correctness" ignores local-search lock-in after a premature step-down.
24. **03's ×1.5-2.5 algorithmic factor** credits #4/18 and #20 with reductions in fine-pass and wavg work that they cannot deliver. wavg/BP already process only the pass-1 adaptive_fraction support (`acc_ml_optimiser_impl.h:2539, 2784, 3410`; `ml_optimiser.cpp:8554`).

**Factual / citation**

25. **02 §4.2 / #4/18:** the sort is at `ml_optimiser.cpp:8159`, not 8138. The GPU path uses the device sort and scan at `acc_ml_optimiser_impl.h:2269-2270, 2497-2498`.
26. **#4/18:** the class gate (`7186`) runs **before** that class's diff2 (inside `getAllSquaredDifferences`, defined at 7118), not after.
27. **#11/12b/14/17 and 02 §9:** the `sum_changes_*` accumulators are at `ml_optimiser.cpp:9251-9255`, not 9219-9222.
28. **#5 guardrail:**
    - Point 1: `current_resolution` comes from `data_vs_prior_class` (`5615-5630`), which is derived from the half-map FSC in `BackProjector::reconstruct` (`backprojector.cpp:1096-1123`). It is not from "one halfset's wsum_model".
    - Point 4: `5633-5660` is the high-resolution check for an FSC that "dipped and rose", not a phase-randomised correlation.
29. **#5:** `auto_resolution_based_angles` is opt-in (`--auto_resol_angles`, `ml_optimiser.cpp:217/1026`) and forced on only for gradient refinement (`2527`). In default classic auto-refine, the resolution gate is just the 1-stall counter.
30. **02:** section cross-references are off by one in the phase graph and in §7. #5 has no section despite "7 active mechanisms". #22 and #23 are absent.
31. **#20 and #21** each carry a duplicated YAML frontmatter block.
32. **#28 line 45** has newcomers "joining at order 4", contradicting its own rule of reaching 100 % of particles before local searches.
33. **`99-Implementation-Roadmap.md:84-85, 93`** still credits the withdrawn tiering (#11/#12/#14) and contains a duplicated link.

**Confirmed correct (not errors):**
- the gold-standard halfset guard (`ml_optimiser.cpp:5885-5892`);
- the ½ factor in diff2 (`diff2.cuh:308`);
- #19's withdrawal of the null component;
- #22 Part A's argument that the choice of seed does not affect validity;
- #23 Part C;
- G2's √N argument;
- #21's Jensen inequality, the arcsin triangle bound itself, and the S2 angular-metric proof.
