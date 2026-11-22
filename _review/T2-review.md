# Tier-2 Review — Critical Revision of Algorithmic Findings + New #27 (GPU M-step)

> Reviewed against `3dem/relion` @ `afdd81670886e26362bd9d6d006f3e06ab481765` (pinned). All file:line claims were re-verified by direct source inspection (`src/backprojector.cpp`, `src/ml_optimiser.cpp`, `src/ml_optimiser_mpi.cpp`, `src/acc/acc_ml_optimiser_impl.h`, `src/acc/acc_ml_optimiser.h`, `src/mpi.cpp`, `CMakeLists.txt`). This file revises the five Tier-2 notes plus the new #27; it does not modify them.

Verdict vocabulary: **KEEP** (sound, ship), **REVISE** (sound idea, wrong claim/citation, fix then ship), **MERGE** (fold into another finding), **SUPERSEDED** (obsolete after another finding lands), **DROP** (misdiagnosed or no net value).

---

## #2 — Two-Pass "Redundant" CTF/MinVsigma2 Recomputation

### 1. Code-claim spot-check
Every citation is accurate:
- Two-pass loop `for (exp_ipass …)` at `ml_optimiser.cpp:4557`, `getAllSquaredDifferences` at `4581`, `convertAllSquaredDifferencesToWeights` at `4601`, `storeWeightedSums` at `4689`.
- `precalculateShiftedImagesCtfsAndInvSigma2s` **defined** at `6775`; the *call* inside `getAllSquaredDifferences` is at `7179` (note says 7179 — correct).
- Image-size resolution logic at `6822-6840` matches the quoted snippet; `do_ctf_invsig`/`do_masked_shifts` at `6841-6842`; `windowFourierTransform(exp_Fctf,…,fine)` at `6881`; MinVsigma2 rebuild inside `if (do_ctf_invsig)` at `6862-6900`.
- `storeWeightedSums` calls the helper with `(true,true)` at `8310`, and `is_for_store_wsums` forces `exp_current_image_size = image_current_size` (line `6827`), so `do_ctf_invsig=false` there — the note's claim is correct.

### 2. Verdict: **MERGE into #16 / #26 C4** (the standalone diagnosis is wrong)
The mechanism is real but mischaracterised. The note calls pass 1's fine-size `windowFourierTransform`+MinVsigma2 a "redundant recompute … triggered purely because pass 0 left the cache at coarse size". **It is not redundant within an iteration**: the fine pass genuinely needs a fine-resolution CTF and fine-resolution MinVsigma2, which are *different arrays* from the coarse ones pass 0 built. The proposed fix (pre-warm fine before the loop, then `exp_local_Fctf = exp_fine_Fctf` "swap") **saves nothing** — it relocates the fine CTF computation to a pre-loop call but still performs it exactly once per particle per iteration.

The genuinely wasted work is *cross-iteration*, and it is already claimed elsewhere:
- The **full-size** particle FFT+CTF is recomputed every iteration, not cached: `getFourierTransformsAndCtfs` is called at `ml_optimiser.cpp:4503`, *inside* `doThreadExpectationSomeParticles` (per-particle, per-iteration). That is the real "redundant FFT" — #16 (RAM memoization) and #26 C4 (GPU-resident whitened cache) already target it.
- The coarse-size crop (pass 0) is discarded and the fine crop (pass 1) rebuilt every iteration — both are needed *within* the iteration, so only the cross-iteration cache of the full transform removes them.

Note that MinVsigma2 cannot be trivially cached across iterations (it depends on `sigma2_noise`, which the M-step re-estimates every iteration); only the FFT/CTF part is cacheable. #16/#26 already capture the whole saving.

### 3. Revised speedup
~0 as a standalone (the proposed fix removes no FLOPs). The associated saving is already inside #16/#26's "CPU prep / FFT / I/O 5–10×".

### 4. Dependencies
Subsumed by #16 (RAM cache) and #26 C4 (GPU-resident cache). No independent path.

### 5. Work-package spec
None. Do not implement the pre-warm/swap. Implement #16/#26 instead. If a cheap stopgap is wanted before #26, the only real micro-win is caching `exp_Fctf` (the CTF-multiplied transform) per particle rather than the crop logic — which is exactly #16's primary proposal.

---

## #3 — Blocking `MPI_Allreduce` on Backprojected Volumes

### 1. Code-claim spot-check
**Major factual error — the cited Allreduce is dead code in the CUDA build.**
- The `MPI_Allreduce` block the note quotes (`ml_optimiser_mpi.cpp:2052-2064`) sits inside `#ifdef USE_MPI_COLLECTIVE` (line `2050`).
- `USE_MPI_COLLECTIVE` is defined **only** for SYCL and ALTCPU builds: `CMakeLists.txt:243` (`-D_SYCL_ENABLED=1 -DUSE_MPI_COLLECTIVE`) and `CMakeLists.txt:249` (`-DALTCPU=1 -DUSE_MPI_COLLECTIVE`). A standard CUDA build (`relion_refine_mpi` GPU path — the subject of this audit) does **not** define it.
- The path that actually runs in a CUDA build is the manual **ring reduction** at `ml_optimiser_mpi.cpp:2066-2160`: blocking `relion_MPI_Send`/`relion_MPI_Recv` of the full `Msum` from follower to follower. This is O(#followers) latency-bound, not an allreduce tree.
- Same error propagates to `01-Architecture-and-Call-Graph.md`, which also cites `2056` as the Allreduce call site.

**Second error — message size.** The note says "50–400 MB per follower". The packed volume is the BackProjector `data` (complex) + `weight` (real) at `pad_size = 2·(ROUND(padding_factor·r_max)+1)+1` (`projector.cpp:69`, `padding_factor` default 2 from `--pad`, `ml_optimiser.cpp:994`):
- box 256: pad 515 → data 515·515·258 complex (1.09 GB) + weight (0.55 GB) ≈ **1.6 GB/class**.
- box 400: pad 803 → ≈ **6.2 GB/class**.
- box 600: pad 1203 → ≈ **21 GB/class**.
"50–400 MB" only holds for box ≲128 (and 1 class). For the tutorial's box 256 the combine is already ~1.6 GB/class. (`relion_MPI_Allreduce` chunks by `coll_blocksize=64 MiB` default, `mpi.cpp:112`.)

**Third, a test-environment-critical fact the note omits:** `combineAllWeightedSums` early-returns when `(node->size - 1)/nr_halfsets <= 1` (`ml_optimiser_mpi.cpp:2045`). A 2-rank job (1 leader + 1 follower — the natural single-GPU layout) performs **no combine at all**. The async-overlap benefit is therefore *unmeasurable* below 3 ranks; it must be emulated with ≥3 ranks on the single node.

The blocking characterization itself is correct (both the `relion_MPI_Allreduce` wrapper at `mpi.cpp:434` and the ring's Send/Recv are synchronous).

### 2. Verdict: **REVISE**
The *idea* (hide the combine behind CPU work) is sound, but the fix must target the **ring reduction**, not the non-existent CUDA `MPI_Allreduce`. Two distinct opportunities, in order of value:
1. **Ring → collective.** Replace the O(#ranks) blocking ring with `MPI_Allreduce`/`MPI_Iallreduce` by either defining `USE_MPI_COLLECTIVE` for the CUDA build, or rewriting `combineAllWeightedSums` to call the collective directly. At a ~1.6 GB/class message this is likely a *larger* win than overlap alone, because the ring's latency is O(N_ranks) × message.
2. **Overlap** the (now collective) reduction with `symmetriseReconstructions()` / `updateCurrentResolution()` using `MPI_Iallreduce`, the note's original proposal, re-targeted.

Interaction with #24/#26: batching and the GPU-resident cache do not shrink the combined volume (the M-step still accumulates a full-resolution backprojected volume per class); they only make the E-step faster, which *increases* the combine's share. #3 remains necessary.

### 3. Revised speedup
- Single node (the test environment): **≈0** (2-rank layout does no combine; shared-memory reduce is already fast).
- Multi-node (emulated, or production): combine step 2–5× (ring→tree + overlap); end-to-end impact grows with box (1.6 GB@256 → 6–21 GB@400–600) and #27/#24 E-step acceleration.

### 4. Dependencies
Independent. Pairs with **#27** (both remove the serial post-E-step tail). No must-do-together with any Tier-1 item.

### 5. Work-package spec
- **Scope:** `src/ml_optimiser_mpi.cpp` `combineAllWeightedSums()` (~2028–2160); `src/mpi.cpp`/`src/mpi.h` `relion_MPI_Allreduce`; `CMakeLists.txt` (or a runtime switch) to enable the collective for CUDA.
- **Steps:** (1) enable collective path for CUDA; (2) convert to `MPI_Iallreduce` + overlap window (`updateCurrentResolution()` is read-only on `mymodel` — audit for hidden collectives first); (3) keep the ring as `#else` fallback.
- **Test layers:** **L2** (single-iteration regime replay) with **3–4 ranks on one node** (emulated multi-node); measure combine-step wall time and total iteration wall time; report Mpack size actually observed (`MULTIDIM_SIZE(Mpack)` printed at `mpi.cpp`/`ml_optimiser_mpi.cpp:2060` under `DEBUG`).
- **Correctness:** `wsum_model` after `unpack(Msum)` must be **bit-identical or ≤1 ULP** per term vs the ring path on the same subset (MPI_SUM order may differ by ≤1 ULP; document that this is pre-existing across MPI impls); final FSC/resolution unchanged within run-to-run noise.
- **Effort:** 3–5 agent-days.

---

## #9 — `IndexedDataArray` AoS Metadata PCIe Scatter

### 1. Code-claim spot-check
Mostly accurate, minor drift + one harmless over-reach:
- `IndexedDataArray` at `acc_ml_optimiser.h:296`; members `weights` (`AccPtr<XFLOAT>`), `rot_id/rot_idx/trans_idx/ihidden_overs` (`AccPtr<size_t>`) at `299/309` — confirmed.
- `FinePassWeights.rot_id.cpToDevice()` with `//FIXME this is not used` at `1748`; `rot_idx` at `1749`; `trans_idx` at `1750` — confirmed.
- `FPCMasks[*].jobOrigin/jobExtent` `deviceAlloc()+cpToDevice()` at `1687-1690` (note says 1690–1693 — 3-line drift, stale).
- `bundleD2` commented out at `1678-1679` and `1745`; `AllEulers` bundle at `1604-1612`, `pack` at `1739`, `cpToDevice` at `1746` — confirmed.
- **Over-reach:** the note proposes packing `ihidden_overs` into the bundle, but `ihidden_overs` is *not* transferred or consumed in the fine-pass diff2 kernel. `cuda_kernel_diff2_fine` (`src/acc/cuda/cuda_kernels/diff2.cuh:193`) takes `d_rot_idx, d_trans_idx, d_job_idx, d_job_num` — no `rot_id`, no `ihidden_overs`. The launcher at `1805-1809` passes `rot_id/rot_idx/trans_idx/jobOrigin/jobExtent`; `rot_id` is passed through but never read by the kernel (the `FIXME` is correct), so "drop rot_id" is safe **provided** the launcher argument is also removed. Packing `ihidden_overs` is pointless for this path.
- The "~63 µs/particle" estimate is likely high: these are sub-KB H2D copies whose cost is dominated by launch overhead, which on the RTX 2000 Ada (CUDA 13) is ~1–3 µs/launch, not ~7 µs.

### 2. Verdict: **SUPERSEDED by #24**
The finding is real but micro: it is per-particle DMA-setup overhead under the one-particle-per-thread driver. **#24 (batched GEMM E-step driver) eliminates the per-particle transfer setup wholesale** by processing B×T particles in one kernel launch with one metadata upload, making the `AccPtrBundle` consolidation moot. Keep #9 only as a low-effort stopgap if #24 is deferred; otherwise drop it.

### 3. Revised speedup
<1% end-to-end. Even at 4501 particles × ~4 local-search iterations × ~9 launches saved ≈ 1.6 M launches × ~2 µs ≈ 3 s *per whole run*, against an E-step of tens of seconds *per iteration*. The "Low-Medium impact" in the MOC overstates it; it is Low.

### 4. Dependencies
Independent; superseded by #24 (must not be done *together with* the #24 driver rewrite — the batched driver obsoletes it). Overlaps #25 (fusion/graphs already amortize launch overhead).

### 5. Work-package spec (stopgap only, if #24 not imminent)
- **Scope:** `src/acc/acc_ml_optimiser_impl.h` (fine-pass section ~1600–1760), `src/acc/acc_ptr.h` `AccPtrBundle`.
- **Steps:** (1) remove the `rot_id` transfer + launcher arg (verified unused); (2) bundle `rot_idx/trans_idx` + `jobOrigin/jobExtent` into one `AccPtrBundle`, mirroring `AllEulers`.
- **Test layer:** **L1** (kernel micro-benchmark) + **L2**; measure H2D launch count (nsys) and fine-pass wall time at ~1000-particle subset, before/after.
- **Correctness:** device `rot_idx/trans_idx/jobOrigin/jobExtent` bit-identical (read back via `cpToHost`) on one particle; fine-pass weight array bit-identical; FSC unchanged.
- **Effort:** 1 agent-day.

---

## #13 (VDAM note) — three sub-findings, three citation errors

### 1. Code-claim spot-check — **three factual errors**

**(i) The `updateSubsetSize()` auto-refine schedule is misquoted.** The note labels this as "(do_grad && do_auto_refine branch, `10020-10031`)":
```cpp
if (iter < grad_ini_iter) { subset_size = grad_ini_subset_size; }
else if (iter < grad_ini_iter + grad_inbetween_iter) { … linear ramp … }
else { subset_size = grad_fin_subset_size; }
```
That is the **`gradient_refine && !do_auto_refine`** branch. The actual `do_auto_refine` branch (`ml_optimiser.cpp:10013-10017`) is:
```cpp
subset_size = grad_ini_subset_size * std::pow(2, auto_subset_size_order);
subset_size = XMIPP_MIN(subset_size, grad_fin_subset_size);
```
i.e. the subset **doubles with each HEALPix-order advance** (`auto_subset_size_order++` at `ml_optimiser_mpi.cpp:3743`), capped at `grad_fin_subset_size` — a *more aggressive* schedule than the note's quoted linear ramp. (The note's own finding A text elsewhere describes the `2^auto_subset_size_order` behaviour correctly; only the code quote is mislabeled.)

**(ii) The default subset sizes are from the wrong branch.** The note quotes `XMIPP_MAX(XMIPP_MIN(dataset_size*0.005,10000),200)` → `XMIPP_MAX(XMIPP_MIN(dataset_size*0.05,100000),1000)`. Those are the **2D-classification** defaults (`ml_optimiser.cpp:2545-2567`). For **3D classification / auto-refine** (the note's stated context), the defaults are `XMIPP_MAX(XMIPP_MIN(dataset_size*0.1,100000),200)` initial and `XMIPP_MAX(XMIPP_MIN(dataset_size*0.1,100000),1000)` final (`ml_optimiser.cpp:2557-2567, 2572-2581`). So the note understates the auto-refine initial subset by 20× (0.005→0.1).

**(iii) `grad_ini_resol`/`grad_fin_resol` default is `-1`, not "35 Å → 15 Å".** The CLI defaults at `ml_optimiser.cpp:866-867` are `"-1"` (auto). The 35→15 values are the optimiser-STAR read-back fallback (`EMDL_OPTIMISER_SGD_INI_RESOL`/`FIN_RESOL`) at `ml_optimiser.cpp:1231-1234`. Minor, but the note cites `866-867` for "defaults 35→15", which is the wrong line for those numbers.

Everything else checks out: `--grad` at `842`; `grad_pseudo_halfsets = gradient_refine && !do_split_random_halves` at `1786`; `reconstructGrad` at `backprojector.cpp:1998`; Adam-style `reweightGrad/getFristMoment/getSecondMoment/applyMomenta` at `ml_optimiser.cpp:5403-5430`; `Igrad1/Igrad2` at `ml_model.h:105-106`; `--fast_subsets` guard at `2505-2512`; `grad_em_iters` transition at `3340`; `gridding_nr_iter` defaults at `574/1070/1306`; `gradient_refine ? 0 : gridding_nr_iter` at `5029`. One imprecision: `5029` is only reached when `do_grad` is false (the EM tail of a `--grad` run); the actual VDAM iterations call `reconstructGrad` at `5017`, so "VDAM calls `gradient_refine ? 0 : gridding_nr_iter`" slightly misattributes which line VDAM's main path uses.

### 13a — reduce (not eliminate) `gridding_nr_iter` once stable
**Verdict: KEEP** (with the note's own low-risk framing). Safety: `reconstruct()`'s `max_iter_preweight` drives the Pipe & Menon iterative preweighting loop (`backprojector.cpp:1615`); 10 iterations is conservative, and reducing to 2–3 for a *stable* class changes only the numerical accuracy of the gridding-correction weight kernel, **not** which particles contribute, their weights, or the estimator form — so it is a precision trade, not a gold-standard/framework violation. The gate (`nr_iter_wo_large_hidden_variable_changes >= 1`) is the right signal. Residual risk: gridding artifacts at high resolution; mitigate by never reducing below 2–3 and validating FSC.

**Interaction with #27:** if the GPU M-step lands, the gridding iterations become cheap cuFFT passes and #13a's CPU-motivated saving mostly evaporates. **#13a is the cheap CPU-only fallback if #27 is deferred**; they are alternatives, not complements.

### 13b — VDAM warm-start inside auto-refine
**Verdict: KEEP as a benchmarking spike** (the note already scopes it this way). With the corrected schedule (×2 per HEALPix order, default init 0.1·N), the subset ramp is faster than the note implies, so the "does not scale with MPI" caveat (small batch / many ranks) is *more* likely to bite early; benchmark the ratio before committing. Guardrails 2–4 in the note are correct and verified (`grad_pseudo_halfsets` and `use_fsc = do_split_random_halves` at `5017-5027`).

### 13c — confidence-weighted subset composition
**Verdict: MERGE into #28** (its "Optional smart subsets" section is the same idea). Do not maintain two notes for it.

### 4. Dependencies
13a independent (overlaps #27); 13b independent; 13c → #28.

### 5. Work-package spec (13a, the shippable one)
- **Scope:** `src/ml_optimiser.cpp` maximization call site (`3142` and `5029`); a `gridding_nr_iter` override keyed on the dataset-wide stability signal.
- **Steps:** add a small helper `effectiveGriddingIter(iclass)` returning 2–3 when `nr_iter_wo_large_hidden_variable_changes >= 1` (and `!has_converged`), else 10.
- **Test layers:** **L2** (per-stage timers + output comparison) at regimes G3/L4; **L3** full auto-refine on 4501 particles.
- **Measurement to report:** M-step wall time per iteration (nsys/CPU timer) before/after; per-shell FSC difference vs 10-iter baseline.
- **Correctness:** final resolution within 0.05 Å of baseline on L3; map FSC (0.143) within run-to-run noise; no per-particle pose changes (the M-step only changes map amplitude/phase, not the E-step inputs).
- **Effort:** 2–3 agent-days.
- **13b spike:** 3–5 agent-days, L2/L3 with `--grad --auto_refine --split_random_halves`, reporting subset-size-to-rank ratio and FSC vs classic-EM baseline.

---

## #27 — GPU M-step (`BackProjector::reconstruct` is CPU-only)

### 1. Code-claim spot-check — accurate
- `BackProjector::reconstruct` at `backprojector.cpp:1382`; `max_iter_preweight` (the gridding count) at `1383`; the iterative loop `for (iter < max_iter_preweight)` at `1615`, each iteration doing `convoluteBlobRealSpace(transformer, false)` (an FFT round-trip) at `1633`; final `griddingCorrect(vol_out)` at `1802`.
- Default `gridding_nr_iter = 10` at `ml_optimiser.cpp:574, 1070, 1306`; passed to `reconstruct` at `3142` and (with `gradient_refine ? 0 : gridding_nr_iter`) at `5029`.
- CPU-only: the reconstruction path uses `FourierTransformer`/`convoluteBlobRealSpace` (FFTW), no CUDA; there is no `_CUDA_ENABLED` branch inside `reconstruct`. Correct.
- The forward scatter (E-step backprojection) *is* GPU (`acc_backprojector`), but the gridding reconstruction is not — so the full-resolution volume must be copied GPU→CPU (`getMdlData`, `ml_optimiser_mpi.cpp:1712`) before this runs, then the reference is used for the next E-step.

### 2. Verdict: **KEEP** (new; the synthesis doc's placement is right)
This becomes a genuine serial bottleneck once the E-step is accelerated (#24/#26) — and it is likely *already* non-trivial at box 256.

### 3. M-step wall-time share and cuFFT speedup (model, to be replaced by nsys+ncu)
Model: per class per iteration the reconstruction does ≈ 21 FFT round-trips (`10 iters × 2 + griddingCorrect`) of a padded volume `pad_size = 2·(ROUND(padding_factor·r_max)+1)+1 ≈ 2·box`, double precision, on CPU:

| box | pad | vol (voxels) | ~sec/FFT (1 CPU core, FFTW, est.) | ~M-step/class/iter | Mpack (data+wgt) |
|---|---|---|---|---|---|
| 256 | 515 | 1.37e8 | ~1–3 s | ~20–60 s | 1.6 GB |
| 400 | 803 | 5.18e8 | ~4–10 s | ~80–200 s | 6.2 GB |
| 600 | 1203 | 1.74e9 | ~12–30 s | ~250–600 s | 21 GB |

Assumptions and caveats: (a) FFTW thread count is **unverified** — if the M-step FFTW runs multi-threaded (via `--j`), divide the M-step time by roughly `nthreads/2`; the synthesis doc's "M-step+MPI = 10%" is an assumption that profiling must replace. (b) For the tutorial (box 256, 1 class, D2, one RTX 2000 Ada, E-step ~10–30 s/iter), the single-core M-step share is plausibly **20–50%**, not 10%; at box 400–600 it dominates. (c) Multi-class (Class3D) multiplies the M-step by K.

cuFFT speedup: the FFT kernels alone are ~10–30× faster on-GPU than single-core FFTW; additionally a GPU M-step avoids the 1.6–21 GB GPU→CPU round-trip per iteration (and the subsequent re-upload of the reference). Conservatively **5–20× on the M-step itself**; the synthesis doc's 2–4× is a safe floor. End-to-end: ~10–40% at box 256, larger at 400–600, once #24/#26 shrink the E-step.

### 4. Dependencies
Pairs with **#3** (both remove the serial post-E-step tail; do them in the same milestone). **Supersedes #13a's motivation** if built (gridding iterations become cheap GPU FFTs; #13a is the fallback if #27 is deferred). Prerequisite: the GPU-resident backprojected volume from #26 C4 / #16 makes the port cleaner (no H2D), but #27 can be built standalone by keeping the volume in device memory through `getMdlData`.

### 5. Work-package spec
- **Scope:** `src/backprojector.cpp` `reconstruct()` (~1382–1810): `convoluteBlobRealSpace`, the iterative preweighting loop, `griddingCorrect`; plus a device-side `BackProjector` accumulate path (`src/acc/acc_backprojector.*`) so the volume never leaves the GPU.
- **Steps:** (1) L0 offline spike — reproduce RELION's gridding preweighting (Pipe & Menon Eq. 14) in NumPy/cuFFT against a dumped `wsum_model.BPref.data/weight`, verifying the corrected map matches CPU `reconstruct()` to <1e-5; (2) implement `convoluteBlobRealSpace` + `griddingCorrect` on cuFFT (batched, in-place, double→float where safe); (3) route the M-step through the GPU when `_CUDA_ENABLED`; (4) keep CPU path as fallback.
- **Test layers:** **L0** (numerical equivalence of the gridding math), **L2** (per-stage M-step timer, box 256 and a synthetic 400–600 box regime), **L3** (full auto-refine, final resolution within 0.05 Å).
- **Measurement to report:** M-step wall time before/after per box; FFT count and sizes; GPU→CPU bytes eliminated.
- **Correctness:** map **FSC (0.143) identity** vs CPU baseline (bit-closeness at the 1e-5 level on L0; run-to-run FSC match on L3); final resolution within 0.05 Å; pose agreement unchanged (M-step must not touch the E-step inputs).
- **Effort:** 8–12 agent-days.

---

## #28 — Subset Warm-Start for Auto-Refine

### 1. Code-claim spot-check — accurate (one citation corrected against the VDAM note)
- `--fast_subsets` at `ml_optimiser.cpp:918`; schedule (`1500/class ≤5`, `3× ≤10`, `max(3×,30%) ≤15`, else full) at `9989-10006` — confirmed (`min_parts_per_class = 1500` for 3D, `100` for 2D).
- Forbidden with `--auto_refine` at `2509-2510` — confirmed.
- VDAM auto-refine subset `grad_ini_subset_size · 2^auto_subset_size_order` at `10013-10017` — confirmed (**correct**, unlike the VDAM note's misquote).
- `randomiseParticlesOrder(random_seed+iter, do_split_random_halves, subset_size)` — correct at `ml_optimiser_mpi.cpp:3921` (MPI path) and `ml_optimiser.cpp:3386` (single-process path); respects half-sets.
- `selectOrientationsWithNonZeroPriorProbability` local-search prior at `5983/6000-6036` — confirmed.
- Coarse box formula: `coarse_resolution = (angular_sampling/360)·π·particle_diameter / 1.2` (3D) at `5782-5787` — confirmed (the "coarse box is set by angular step, not reference resolution" claim is correct).
- `autosampling_hporder_local_searches` default 4 at `738` — confirmed.

### 2. Verdict: **KEEP**
The argument is sound and framework-compliant (subsets change only the *path* to the full-data fixed point; ≥2 full-data iterations and full-data convergence before `has_converged`). The user's two concerns are correctly answered (boxes grow only along a pruned hierarchical descent, not the whole global search; FP16 relative error falls as the reference improves). The main engineering cost is auto-refine control logic (per-particle pose flag, catch-up pre-pass, convergence statistics), and the main dependency is #20.

### 3. Revised speedup — unchanged, but flag the dependency
~×2 E-step on today's kernels, ~×1.5 on top of #24/#26 (overlapping), as modelled. The note's own caveat stands: **without #20 the catch-up degrades to a full order-3 global search (~2.7 GMAC/newcomer) and roughly halves the benefit.** The "5% survival" assumption for #20's B&B is the most sensitive parameter; measure it before committing to the headline number.

### 4. Dependencies
- **Must-be-done-together:** #20 (certified branch-and-bound) for cheap catch-up. Optional alternative for convergence stats: #21 (κ-weighted / FSC-certificate) instead of "average only over particles aligned in both iterations".
- Independent of: #24/#26 (they shrink the remaining E-step but don't change the subsetting logic); #13c merges here as "smart subsets".

### 5. Work-package spec (incl. testing without the full benchmark)
- **Scope:** `src/ml_optimiser.cpp` `updateSubsetSize()` (new state-based schedule), the `--auto_refine` guard at `2509`, `expectationSomeParticles` (per-particle pose flag + catch-up pre-pass), `updateOverallChangesInHiddenVariables`; `src/ml_optimiser_mpi.cpp` subset draw/stratification.
- **Steps:** (1) lift the `2509` guard for a new mode; (2) schedule: grow 5%→20%→100% on the #5 FSC-plateau signal, always reach 100% **before** `autosampling_hporder_local_searches` (default 4); (3) per-particle "has pose" flag → catch-up descent (orders 2→3 via #20) producing prior centres only (never M-step posteriors); (4) convergence stats over both-iteration-aligned particles only, or switch to #21; (5) stratify by optics/micrograph group.
- **How to test without the full benchmark (L2-style):** run the **global phase only** (orders 2–3) on a 10–20% subset from the `job019` reference checkpoints, then a **single catch-up pass** on the held-out particles; measure (a) catch-up wall time per newcomer, (b) pose agreement (rotation/translation error) of newcomers vs their `job019` ground-truth orientations, (c) the #20 survival fraction actually observed, and (d) the resulting map FSC vs the full-data global phase at the same iteration. This isolates the subset + catch-up mechanics without a full 4501-particle auto-refine.
- **Test layers:** **L2** (global-phase subset + catch-up, per-stage timers, pose vs `job019`), then **L3** (full auto-refine milestones only).
- **Correctness:** final resolution within 0.05 Å of `job019`'s 3.93 Å on L3; newcomer pose agreement within the local-search prior width (no locked-in wrong minimum — report the fraction of newcomers whose true pose is inside the retained cell union); FSC (0.143) unchanged within run-to-run noise.
- **Effort:** 10–15 agent-days (control-logic heavy; #20 is a separate, larger effort).

---

## Summary Table

| # | Finding | Verdict | Revised speedup (stage, assumptions) | Deps (by MOC #) | Effort (agent-days) |
|---|---|---|---|---|---|
| 2 | Two-pass "redundant" CTF | **MERGE → #16/#26 C4** | ~0 standalone (misdiagnosis); real saving already in #16/#26 (CPU-prep/FFT/I-O 5–10×) | subsumed by #16, #26 | — (drop standalone) |
| 3 | Blocking Allreduce | **REVISE** (dead code in CUDA; actual path is ring reduction) | combine 2–5× multi-node (ring→collective+Iallreduce); ≈0 single-node; grows with box (1.6 GB@256 → 21 GB@600/class) | independent; pairs with #27 | 3–5 |
| 9 | AoS metadata PCIe scatter | **SUPERSEDED by #24** | <1% end-to-end (was "63 µs/particle", overstated) | independent; superseded by #24; overlaps #25 | 1 (stopgap) |
| 13a | Reduce `gridding_nr_iter` once stable | **KEEP** (low-risk, safe) | M-step 3–5× CPU; ~2–5% end-to-end@256, more@400–600; superseded-by-#27 | independent; overlap #27 | 2–3 |
| 13b | VDAM warm-start in auto-refine | **KEEP (spike, fix 3 citations)** | unmeasured; needs MPI-ratio benchmark | independent | 3–5 (spike) |
| 13c | Confidence-weighted subset composition | **MERGE → #28** | — | with #28 | 0 (folded) |
| 27 | GPU M-step (CPU-only `reconstruct`) | **KEEP** (new) | M-step 5–20× (cuFFT 10–30× + skip 1.6–21 GB H2D); end-to-end ~10–40%@256, larger@400–600 | pairs with #3; supersedes #13a motivation | 8–12 |
| 28 | Subset warm-start auto-refine | **KEEP** | E-step ×1.5–2 (today) / ×1.5 (on #24/#26); halved w/o #20 | **must-do-together: #20**; alt stats #21 | 10–15 |

---

## Factual errors found (for the parent agent / note owners)

1. **#3 (and 01-Architecture):** the `MPI_Allreduce` at `ml_optimiser_mpi.cpp:2052-2064` is `#ifdef USE_MPI_COLLECTIVE`-gated and **not compiled in CUDA builds** (only SYCL/ALTCPU, `CMakeLists.txt:243,249`). The CUDA combine path is a blocking O(#ranks) ring reduction (`2066-2160`). The note's `MPI_Iallreduce` patch targets code that never runs.
2. **#3:** "50–400 MB/follower" understates the packed volume ~10–40×; it is ≈1.6 GB/class at box 256, ≈6.2 GB at 400, ≈21 GB at 600 (`pad_size ≈ 2·box`, `--pad` default 2).
3. **#3 (omission):** `combineAllWeightedSums` returns early when `(node->size-1)/nr_halfsets <= 1` (`2045`) — a 2-rank (1 leader+1 follower) job does **no combine**, so the overlap speedup is unmeasurable below 3 ranks (must be emulated).
4. **#13/VDAM:** the `updateSubsetSize()` code quote labeled "(do_grad && do_auto_refine, 10020-10031)" is the **non-auto-refine** branch; the auto-refine branch is `grad_ini_subset_size · 2^auto_subset_size_order` (`10013-10017`).
5. **#13/VDAM:** default subset sizes quoted (0.005→10000→200 / 0.05→100000→1000) are the **2D-classification** branch; auto-refine defaults are 0.1→100000→200 / 0.1→100000→1000 (`2557-2581`).
6. **#13/VDAM:** `grad_ini_resol/grad_fin_resol` CLI default is `-1`, not "35→15 Å" (that fallback is at `1231-1234`, not `866-867`).
7. **#2:** the "redundant recompute in pass 1" is not redundant within an iteration (pass 1 needs fine-size CTF/MinVsigma2); the proposed pre-warm+swap fix saves nothing. The real cross-iteration recompute (full FFT at `getFourierTransformsAndCtfs`, `ml_optimiser.cpp:4503`) is #16/#26's territory.
8. **#9 (minor):** `ihidden_overs` is not used by the fine-pass diff2 kernel (no `ihidden_overs`/`rot_id` in `cuda_kernel_diff2_fine`); bundling it is pointless. `FPCMasks` line numbers drift by ~3 (1687-1690 vs quoted 1690-1693). "~7 µs/launch" is high for CUDA 13 (~1–3 µs).
