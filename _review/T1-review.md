# T1 Review — Critical Revision of All Tier-1 Compute Findings

Review against `3dem/relion` @ `afdd81670886e26362bd9d6d006f3e06ab481765` (verified HEAD == that commit). Every `file:line` below was re-checked against the pinned source with `sed`/`grep`. No code was built or run; all speedups remain model estimates. Test environment referenced throughout: **1× RTX 2000 Ada (sm_89, 8 GB, mma.sync FP16/TF32/BF16/FP8 available; NO wgmma/TMA/clusters), CUDA 13.2, 22 CPU / 30 GB RAM, OpenMPI 5.**

**Environment-driven constraints that several notes under-weight (flagged in each section):**
- The test GPU is **8 GB**, so the GEMM note's "precomputed FP16 projection library" (order-4 = 4.1 GB/class) does **not** fit for local searches; only global (order 2–3) libraries fit. Local searches must use on-the-fly projection tiles.
- The test GPU is **Ada (sm_89)** — no `wgmma`/TMA/clusters/`sm_90a`. The GEMM path must target **CUTLASS `mma.sync` sm_80/89** kernels. Everything in the notes that assumes Hopper/Blackwell (`wgmma`, clusters+DSMEM, `sm_90a`/`sm_100a`, `tcgen05`) is untestable here.
- The vault's cost-model example is **box 360 / 1.05 Å**; the test dataset is **box 256 / 1.2445 Å, 4501 particles**. Absolute GMAC/coarse-box numbers in the notes must be recomputed against the real `image_coarse_size` values from the fixed L2 checkpoints before any work-package budget is committed.

---

## Finding #1 — Backprojector/Wavg Atomic Scatter (`T1-Backprojector-Atomic-Scatter.md`)

**Code spot-check.** Substance is correct; line citations are stale.

- "24 atomics/pixel in backproject3D (3 arrays × 8 trilinear corners)": **confirmed** at `BP.cuh:355–399` (`dd000…dd111` × `g_model_real/imag/weight`). The note cites `BP.cuh:233–274`, which is actually the index-computation / WAVG-accumulation region, not the atomics. **Stale.**
- 12 atomics/pixel in backproject2D at `BP.cuh:155–169` (3 arrays × 4 corners) — present, not cited.
- A second identical 24-atomic block exists in `cuda_kernel_backproject3D_SGD` (`BP.cuh:407`, atomics `607–649`) — the note omits that the SGD kernel needs the same fix.
- wavg 3 atomics/pixel: **confirmed** at `wavg.cuh:147–149`. The note cites `wavg.cuh:97–100` / `95–101`. **Stale.**
- wavg translation loop at `wavg.cuh:124`: **correct.**
- Double-precision CAS-emulated atomic at `cuda_device_utils.cuh:8–18`: **correct** (note says 7–18; off by one).
- "with `orientation_num` blocks, every pixel accumulates `orientation_num × 3` atomics": **correct** — wavg grid is `bid = blockIdx.x` over orientations (`wavg.cuh:126`, `g_weights[bid * translation_num + itrans]`), each block writes every pixel. Maximal contention claim holds.

**Verdict: SPLIT.** wavg Strategy A (warp-reduce before atomic) is a cheap, durable-until-#24 interim win — **KEEP, do now**. BP atomics (Strategies B/C) are **KEEP — never superseded**: the E-step reconstruction scatter (`BP.cuh`) is *not* reformulated as a GEMM by #24, and it is distinct from the M-step gridding that #27 targets (that is `backprojector.cpp`, CPU). Note `BP.cuh` is the E-step `storeWeightedSums` accumulation path; #27 does not touch it.

**Revised speedup (target stage: wavg / BP within `storeWeightedSums`).** wavg: 1.5–3× on the wavg kernel *if atomic-bound* (large `orientation_num`); ~5–10% of E-step wall-time. BP: 1.2–2× *if* `ncu` confirms atomic/L2 contention (random scatter + double-CAS); can be ≈0 if memory-bound. Assumption: current kernels are atomic/contention-bound at the tutorial's translation counts — **unmeasured, must be confirmed with `ncu` before committing**.

**Dependencies.** Independent of everything except: Strategy B uses `__match_any_sync`/`__reduce_add_sync` (sm_70+, fine on Ada). wavg warp-reduce is **superseded** by #24's wavg-GEMM (last #24 milestone). No must-be-done-together coupling.

**Work-package spec.**
- *Scope:* `src/acc/cuda/cuda_kernels/wavg.cuh` (Strategy A); `BP.cuh` + `cuda_device_utils.cuh` (Strategies B/C).
- *Steps:* (1) `ncu --set full` on `cuda_kernel_wavg` and `cuda_kernel_backproject3D` to measure atomic throughput vs memory throughput; (2) implement warp-reduce in wavg; (3) implement warp-convergent aggregation in BP (both 2D and 3D and `_SGD` variants); (4) staging buffer only if (1) shows BP is contention-bound and the merge pass is still net-positive.
- *Test layers:* **L1** — replay captured per-particle inputs through old vs new wavg/BP kernel; report `ms/particle` and max output deviation. **L2** — single-iteration `relion_refine` replay at L5; compare `wsum_model`/`wdiff2s` arrays and final maps against baseline.
- *Acceptance:* wavg/BP outputs within `1e-5` relative (tree-reduce order change) or bit-exact (staging buffer); FSC curve (0.143) unchanged; no cross-halfset leakage.
- *Effort:* 1.5–3 agent-days (A: 0.5–1; B: 1–2).

---

## Finding #7 — Diff2 Coarse Kernel Memory Layout (`T1-Diff2-Kernel-Memory-Layout.md`)

**Code spot-check.** Substance correct; several line numbers stale; one completeness gap.

- `ceilfracf` off-by-one: **confirmed** at `cuda_device_utils.cuh:42` — `return (int)(a/b + 1);` over-counts by 1 when `a % b == 0` (the commented `__float2int_ru(__fdividef(...))` is the correct original). Note cites line 42 correctly.
- `ceilfracf` used at `diff2.cuh:65` (`max_block_pass_pixel`), **not** line 57 as the note claims (57 is the `__shared__` decl region). **Stale.**
- Bank-conflict read phase: the `s_ref_real[eulers_per_block * i + j]` access is at `diff2.cuh:178–179`, **not** `124–131` (124–131 are the `project2Dmodel`/`project3Dmodel` *write* phase `s_ref_real[eulers_per_block * (tid/prefetch_fraction) + i]`). **Stale.** The 2-way-conflict analysis itself is correct (stride `eulers_per_block`=16/32 → threads i and i+16 hit the same bank).
- Global atomics: `cuda_atomic_add(&g_diff2s[...])` is a single line `diff2.cuh:188`, not `148–151`. **Stale.**
- CUB `BlockReduce` commented out at `diff2.cuh:217–218` and `489–490` (note says 218/490; off by one).
- Instantiation `acc_helper_functions_impl.h:1174` (DATA3D `<true,true,…>`) and `:1193` (REF3D `<true,false,…>`): **correct.** Note's table is incomplete — there are also `eulers_per_block=1` variants (`:1214,1230`) and 2D variants (`:1572,1588,1608,1624`) not listed.

**Verdict: REVISE → SPLIT into (B) trivial + (A/C) superseded.**
- **Fix B (ceilfracf)** is a 2-line utility fix used by *both* coarse and fine kernels (`diff2.cuh:240,381,513`) and `BP.cuh` (`ceilf`); it survives the GEMM rewrite. **KEEP as a zero-risk Phase-1 cleanup** (mostly correctness-of-intent; perf is ≈1% — one wasted pass iteration only when `image_size % block_sz == 0`, guarded harmless by `diff2.cuh:147`).
- **Fix A (transpose SMEM) and Fix C (block reduce)** target only `cuda_kernel_diff2_coarse`, which **becomes dead code when #24's coarse GEMM lands**. The fine kernel has a different layout (one block per orientation, chunk_sz translations) and is *not* addressed by these fixes. Do them **only** as a stopgap if #24 is deferred ≥ a few weeks; otherwise skip.

**Revised speedup (stage: coarse diff2).** Fix A+C ≈ 1.2–1.5× on the coarse kernel (2-way conflict + `eulers_per_block` global atomics), i.e. ~3–8% of E-step; Fix B ≈ 1%. Assumption: coarse kernel is at ~30–50% FP32 peak and the conflicts/atomics are the top stall (unmeasured). All of this is **obviated** by #24's 10–30× coarse GEMM.

**Dependencies.** None. Fix B independent. Fix A/C are *not* required by #24 (the GEMM path replaces the kernel outright).

**Work-package spec.**
- *Scope:* `cuda_device_utils.cuh` (B); `diff2.cuh` (A/C, coarse kernel only).
- *Steps:* (1) fix `ceilfracf` → `(int)((a + b - 1) / b)`; (2) *only if #24 deferred*: transpose `s_ref_real/imag` with +1 padding, swap index order in write/read phases; (3) activate CUB `BlockReduce` (already present commented at 217–218).
- *Test layers:* **L1** (old vs new `diff2_coarse` at G3; report `ms/particle` + max diff2 deviation) for A/C; **L2** for B (pose/pmax/nr-significant identical).
- *Acceptance:* diff2 bit-exact or ≤1 ULP×log₂(block_sz); identical significant-sample sets; FSC unchanged.
- *Effort:* 0.5 agent-day (B only); +1–2 agent-days (A+C) if done at all.

---

## Finding #8 — Stream Sync Bottlenecks (`T1-Stream-Sync-Bottlenecks.md`)

**Code spot-check.** **Most accurate note in the vault — every line number verified exact.**

- `DEBUG_HANDLE_ERROR` defined at `cuda_settings.h:38–41`, expands to `(err)` in non-debug builds (call still executes). **Correct.**
- All 20 `cudaStreamSynchronize` sites listed (`acc_ml_optimiser_impl.h:675, 1305–1306, 1372–1373, 1758–1759, 1826[commented], 1847–1848, 2031, 2047, 2213, 2334, 2337, 2363–2364, 2451–2452, 2480, 2748, 2819, 3156–3157, 3266–3267, 3450–3451, 3454`) **all confirmed present at exactly those lines.** The source comment at 1373 ("does not appear to be NEEDED FOR NON-BLOCKING CLASS STREAMS…") is verbatim. The multi-rank warning at 3267 is correct.

**Verdict: KEEP — but reframe as an enabler, not a standalone headline.** The double-barrier `classStreams + perThread` stalls are real host-side serialization. Its *standalone* value is moderate (E-step is launch/sync-bound mainly at small boxes); its *real* value is as a **hard prerequisite** for #24 batching (which must not sync per particle) and #25 S4 CUDA Graphs (which cannot capture blocking syncs).

**Revised speedup (stage: E-step host-launch/sync overhead).** ~10–20% wall-clock at small/medium boxes (K=1–4, order 2–3), ~0–5% at large boxes where kernels dominate. Assumption: current per-particle sync stalls are ~10% of E-step (per the synthesis §3 "weights/sort/syncs 10%" share — unmeasured).

**Dependencies.** Must-be-done-together: **#25 S4** (graphs need events), **#24** (batching needs no per-particle syncs). Independent otherwise. The line-1373 removal must be re-validated on **multi-rank-per-GPU** configs (comment at 3267).

**Work-package spec.**
- *Scope:* `src/acc/acc_ml_optimiser_impl.h` (sync sites); `cuda_ml_optimiser.cu` (pre-allocate `cudaEvent_t` with `cudaEventDisableTiming`).
- *Steps:* (1) replace double-barrier with `cudaEventRecord`/`cudaStreamWaitEvent` + single `cudaStreamSynchronize`; (2) replace sync-bracketed single DtoH copies (2031/2047/2334/2337/2480) with synchronous `cudaMemcpy` or pipelined copies; (3) remove 1373 after multi-rank validation; (4) pool events.
- *Test layers:* **L2** at all four regimes (G2/G3/L4/L5); report per-stage timers (coarse/fine/weights/storeWeightedSums) vs baseline; **L3** one full auto-refine milestone.
- *Acceptance:* identical numerical output (event ordering changes no arithmetic); no deadlock on 2- and 4-rank runs; nsys timeline shows fewer host stalls.
- *Effort:* 2–3 agent-days (race-audit heavy).

---

## Finding #9 — AoS Metadata PCIe Scatter (`T2-AoS-Metadata-PCIe-Scatter.md`, Tier-2 — reviewed only because the task asks whether it survives the GEMM rewrite)

**Code spot-check.** `IndexedDataArray` members, the `FIXME: "this is not used"` on `rot_id`, the commented `AccPtrBundle` pack, and `AllEulers` already being bundled — all consistent with `acc_ml_optimiser_impl.h:1604–1750`. Not re-verified line-by-line (out of Tier-1 scope).

**Verdict: KEEP the two free cleanups; the rest is subsumed by #24.** The "63 µs/particle of fragmented DMA" problem *is* the per-particle launch/transfer overhead that #24's `accDoExpectationParticleBatch(B)` eliminates by construction (one metadata transfer per batch). Two pieces survive independently: (a) **drop the unused `rot_id` transfer** (a genuine dead transfer, zero risk); (b) **bundle the index arrays** — the *pattern* stays correct for the batched fine pass even after #24. Priority is low; it is the smallest-impact item reviewed.

**Revised speedup (stage: fine-pass PCIe metadata).** <1–2% of E-step (matches the MOC's "Low-Medium"). Not worth a dedicated effort beyond the `rot_id` drop.

**Dependencies.** `rot_id` drop: none. Bundling: superseded by #24 batching.

**Work-package spec.**
- *Scope:* `acc_ml_optimiser_impl.h:1748` (delete `rot_id` transfer).
- *Test layers:* **L2** at L4/L5 (bit-exact output expected; confirm no regression).
- *Acceptance:* identical fine-pass weights; nsys shows one fewer H2D per particle.
- *Effort:* 0.5 agent-day.

---

## Finding #10 — Mixed Precision Feasibility (`T1-Mixed-Precision-Feasibility.md`)

**Code spot-check.** All storage/compute-precision facts verified exact: `XFLOAT=float` at `acc/settings.h:13`; `translatePixel` sincos at `cuda_device_utils.cuh:110/124`; diff2 accumulation at `diff2.cuh:178–180`; `castPage2T` at `image.h:582` with `half2float` read path `:712–716` and `float2half` write path `:779–783` (note's "~747" write-path cite is stale by ~30 lines); `float16.h:97/145`; `RFLOAT` at `macros.h:71–77`; `write_float16`/`Float16` write at `preprocessing.cpp:57,1343,1370,1372`. The FP16-storage-is-I/O-only conclusion is sound and independently re-confirmed.

**Verdict: SUPERSEDED by #24** (already self-declared in the note). The note's central verdicts — "FP16 unsafe", "Tensor Cores not applicable" — are retracted by #24's reformulation and should not be cited as current. Two residuals survive and should be **MERGED elsewhere**: (a) the fast-math opportunities (`__sincosf` in `translatePixel`, `__frsqrt_rn` in the CC path) → merge into **#25 S3/S5**; (b) the storage-vs-compute precision distinction → already absorbed by **#26 C4**.

**Revised speedup.** Fast-math only: ~1.5–2× on the phase-generation `sincosf` fraction of diff2 (i.e. low single-digit % of E-step), risk low. No FP16-compute claim survives here (that now lives under #24).

**Dependencies.** Fast-math residual depends on #25 (apply inside specialized variants, not globally — keeps the FP32 default path bit-stable).

**Work-package spec.** None as a standalone finding. Fold `__sincosf`/`__frsqrt_rn` into #25's per-variant flag set (0.5 agent-day as part of #25).

---

## Finding #15 — Multi-Resolution Particle Stack I/O (`T1-Multi-Resolution-Particle-Stack-IO.md`)

**Code spot-check.** Verified: full-box `img.read(fn_img)` at `ml_optimiser.cpp:6192`; `rescale(Ipart, scale)` at `preprocessing.cpp:1303`; `do_rescale`/`scale` at `preprocessing.h:139–140` and `preprocessing.cpp:298–299`. One citation error: the note quotes `rwMRC.h:524–527` (`fseek(fimg, offset + datasize * img_select, SEEK_SET)`) as proof the *read* path does slice-level seeking — **that line is `writeMRC`** (WRITE_REPLACE branch at 526–527). The read path (`readMRC:252` → `readData`) does seek per slice, so the *claim* is true, but the quoted code is write-side. **Cosmetic mis-attribution.**

**Verdict: KEEP (cheap interim), subsumed long-term by #26 C4.** Option A (pre-binned stacks via existing `rescale()`) is correct, low-risk, and gives real I/O savings *until* #26 C4 puts the whitened Fourier cache GPU-resident (after which per-iteration disk reads vanish entirely and per-tier files are moot). Option B (pyramid container) is **not justified** — #26 C4 and #16 Step 2 both supersede it.

**Revised speedup (stage: per-iteration particle I/O / CPU-prep).** ~5–10% of E-step in early global iterations (coarse-tier particles read ≤1/64 the bytes), ~0 in late full-box iterations. Assumption: I/O+prep ≈ 10% of E-step and most iterations read coarse tiers. Data-dependent, unmeasured. Note: this is **fully replaced** by #26 C4's "I/O+prep 5–10×" once GPU residency lands — do not build both.

**Dependencies.** Soft: plugs into the per-particle `resolution_tier` of **#6/12a (T3 Per-Particle-CTF-Envelope)** for which file to open. Superseded by **#26 C4**. Independent of #24.

**Work-package spec.**
- *Scope:* `ml_optimiser.cpp:6192` read path; `preprocessing.cpp` (emit per-tier stacks).
- *Steps:* (1) one-time N-pass `rescale()` to produce `particles_tier*.mrcs`; (2) tiered file selection keyed on the static per-particle cutoff; (3) guard: `storeWeightedSums` backprojection always reads full-resolution (already mandated by #6/12a's guardrail).
- *Test layers:* **L2** at G2/G3 (measure bytes-read + per-stage timers vs baseline); **L3** FSC unchanged.
- *Acceptance:* final FSC/pose agreement with baseline; reconstruction reads full-res.
- *Effort:* 2–3 agent-days.

---

## Finding #16 — Precomputed Fourier Particle Stacks (`T1-Precomputed-Fourier-Particle-Stacks.md`)

**Code spot-check.** Verified: `transformer.FourierTransform(img(), Faux)` recomputed per iteration at `ml_optimiser.cpp:6399`; `getFourierTransformsAndCtfs` at `:5860`; callers at `:7179` and `:8310`; `expectation()` inside `iterate()` at `ml_optimiser_mpi.cpp:3928` (loop `:3867+`); `--preread_images` at `ml_optimiser.cpp:476`; `ExpParticle` raw-pixel-only field `img` at `exp_model.h:103` (class `:92–121`); preread path `:6169`; MRC mode-3/4 hard rejection at `rwMRC.h:209–212` (note says 208–211, off by one); `fftw.h:83` half-transform comment. **Confirmed** zero hits for `do_ctf_refine/refine_defocus/fit_defocus` in `ml_optimiser.cpp` and zero `.mtz`/`MTZ` anywhere in `src/` — the "FFT is a provable iteration-invariant" and "MTZ is a structural mismatch" claims are **correct**. The disk-size analysis (mode-4 half-transform is size-neutral vs mode-2 real) is arithmetically correct.

**Verdict: KEEP Step 1 (RAM cache) as a top-priority durable win; deprioritize Step 2.** Step 1 is a pure memoization, low risk, and is the **direct prerequisite** for #26 C4 (the INT8/FP16 GPU-resident cache is exactly Step 1's cache moved to HBM and quantized). Step 2 (on-disk mode-4 stacks) is largely **obviated by #26 C4** (GPU residency avoids the disk round-trip entirely); keep it only as a RAM-scaling fallback for datasets too large for GPU/HBM residency.

**Revised speedup (stage: CPU prep / FFT / I/O).** Step 1 removes the 20–30× redundant forward FFT, i.e. a large fraction of the ~10% "CPU prep/FFT/I/O/H2D" share → ~5–10× on that stage, ~3–6% end-to-end, and it unblocks the 5–10× stage gain from C4. Assumption: FFT (not disk read or H2D) dominates the prep stage. Memory: +1 half-transform (`(N/2+1)×N` complex ≈ same bytes as the real image) per particle — for the 4501-particle test set at box 256 that is ≈1.2 GB, fits easily in 30 GB RAM.

**Dependencies.** Must-be-done-together: **#26 C4** builds directly on Step 1's cache. Coupled to **#15** (both reduce the same prep stage; C4 subsumes #15). Independent of #24.

**Work-package spec.**
- *Scope:* `src/exp_model.h` (add `MultidimArray<Complex> Fimg_cache` + validity flag); `src/ml_optimiser.cpp:6399` (memoize); new `--cache_ffts` flag.
- *Steps:* (1) add field + flag; (2) cache on first compute, reuse subsequently; (3) invalidate flag on any path mutating `img` (none today — confirmed).
- *Test layers:* **L2** at all four regimes; **L3** full auto-refine. Report: per-stage `getFourierTransformsAndCtfs` timer before/after, and bit-identical `exp_local_Fimgs_shifted`/diff2.
- *Acceptance:* **bit-identical** diff2/outputs (pure memoization must be zero-diff); FSC unchanged; RAM profile documented.
- *Effort:* 2–3 agent-days.

---

## Finding #24 — Tensor-Core GEMM Reformulation of diff2/wavg (`T1-TensorCore-GEMM-Diff2-Batched-Particles.md`)

**Code spot-check.** The *algebra* is sound and the load-bearing code citations are all correct:

- Coarse kernel `cuda_kernel_diff2_coarse` at `diff2.cuh:23–24`; per-thread translation `tid % translation_num` at `:58–60`; tex3D projection `:98–128`; FP32 accumulation `:178–180`; global atomics `:188`. Fine kernel at `diff2.cuh:192–193`. All **exact.**
- `eulers_per_block=16` at `cuda_settings.h:96`; `D2F_CHUNK_REF3D=7` at `:108`. **Exact.**
- wavg template `wavg.cuh:13`, translation loop `:124`, 3 atomics `:147–149`. **Exact.**
- One-particle-per-host-thread at `cuda_ml_optimiser.cu:284` (`accDoExpectationOneParticle<...>` in the `for ipart` loop). **Exact.**
- **CTF division**: `pixel_correction /= op.local_Fctf[img_id].data[i]` at `acc_ml_optimiser_impl.h:1260` (block `:1252–1268`), guarded by `refs_are_ctf_corrected`. **Confirmed** — the "X/ctf near zeros → huge dynamic range → FP16 hopeless in current form" diagnosis is correct.
- `corr_img = Minvsigma2 · ctf² · scale²` in `buildCorrImage`, `acc_helper_functions_impl.h:164–196`. **Confirmed** (note the comment there: ctf² is applied to make GPU arithmetic equal to CPU, `refs_are_ctf_corrected` branch).
- `adaptive_fraction` at `ml_optimiser.cpp:1002` (default 0.999); coarse-size rule at `:5775–5797` (inside `updateImageSizeAndResolutionPointers`, `:5704`; `coarse_resolution = (ang/360)·π·D / 1.2`); local-search HEALPix order-4 default at `:738`. All **exact.**
- Reformulated algebra (expand square, whiten with `w_k=1/σ²_k`, put CTF on particle side, cross term = dense complex GEMM `[B·T × N]·[N × O]`, `A[b,o]` term has no T dimension) — **mathematically correct**.
- **One unstated source of residual error to nail down:** the note's FP16 error bound is `u·√2·√E_s` assuming *inputs* are rounded and accumulation is FP32; but the certified bound `|δC| ≤ 2u Σ_k |Y_k||P_k|` is the per-entry **deterministic** bound the validation plan actually relies on. The two are different guarantees (statistical vs worst-case); the work package below must test the *deterministic* bound, not the σ-based table, for the "provably no worse than FP32 selection" claim.

**Verdict: KEEP (headline).** This is the correct strategic direction and the vault's own synthesis ranks it first. The "supersedes #10" claim is valid. The 10–30× coarse / 3–6× fine / 2–4× wavg numbers are **model-only, unmeasured** — keep as targets, not commitments. **Two environment corrections are mandatory for the implementation spec:** (i) on the 8 GB Ada test GPU the *precomputed FP16 projection library* only fits for global searches (order-2 ≈ 4 MB/class, order-3 ≈ 133 MB/class); local orders 4–5 (≈ 4.1 GB/class) **must use on-the-fly projection tiles**; (ii) the tensor-core path must be **CUTLASS/cuBLASLt `mma.sync` sm_80/89**, not `wgmma`/TMA/clusters.

**Revised speedup (stage: coarse/fine diff2, wavg).** Coarse: 10–30× (global/Class3D; requires B≥8–32 and tensor-core utilization >50%); local coarse (order 4–5, on-the-fly tiles): 5–15× — lower than the headline because tile generation and the union-of-caps wasted-work factor eat into it. Fine: 3–6× (split-FP16/3×TF32). wavg: 2–4×. Assumptions: current kernels run 20–40% of FP32 peak (unconfirmed); Ada FP16 tensor peak ≫ FP32 CUDA peak; H100/B200 figures in the note overstate what the test GPU will show.

**Dependencies.** Must-be-done-together: **#25** (S1 fused epilogue is *required* for the batched coarse GEMM's min/exp/top-k epilogue; S3 shape-specialization is *required* to keep MMA utilization >50% across K=226…13 585; S5 arch-native enables the sm_89 path), **#16 Step 1 → #26 C4** (GPU-resident whitened cache is what "makes batching possible" — the note itself says so in the synthesis build order), **#8** (no per-particle syncs). Not coupled to the Tier-3 algorithmic items (they stack multiplicatively on top).

**Work-package spec.**
- *Scope:* new batched E-step driver `accDoExpectationParticleBatch(B)` replacing the per-particle loop at `cuda_ml_optimiser.cu:276–284`; CUTLASS GEMM for the cross term; `buildCorrImage`-side refactor so CTF goes on the particle (remove `X/ctf` at `acc_ml_optimiser_impl.h:1260`, move `ctf·w` into `Y`); wavg GEMM; certified-margin epilogue; per-iteration precision schedule keyed on `healpix_order/current_size/has_converged`.
- *Steps:* (1) **L0** offline spike: NumPy/CuPy reformulated diff2 (FP32) vs FP16 on real particles — verify the deterministic per-entry bound holds; (2) build `Y` construction kernel; (3) coarse GEMM + epilogue for global searches; (4) on-the-fly tile path for local searches; (5) fine tiled MMA + split-FP16; (6) wavg GEMM; (7) wire the schedule + FP32 final iteration.
- *Test layers:* **L0** first (offline numerical, no RELION change). **L1** micro-benchmark: old `diff2_coarse` vs new GEMM, `ms/particle` at G3 + max diff2 deviation vs the certified bound. **L2** single-iteration replay at G2/G3/L4/L5: per-stage timers, pose/pmax/nr-significant/log-likelihood and maps vs baseline. **L3** full 4501-particle auto-refine milestone.
- *Acceptance:* significant-sample sets identical; max diff2 deviation ≤ certified bound (deterministic `2uΣ|Y||P|`, not the σ estimate); final FSC/B-factor/accuracy within run-to-run noise; final iteration bit-comparable to FP32.
- *Effort:* **15–25 agent-days** (largest Tier-1 item; split across 3 milestones above).

---

## Finding #25 — Kernel Specialization / JIT / Fusion / Graphs (`T1-Kernel-Specialization-JIT-Fusion.md`)

**Code spot-check.** Verified: template parameter lists at `diff2.cuh:23,192`, `wavg.cuh:13`, `BP.cuh:174` (note says `BP.cuh:174` — actual `template<bool DATA3D, bool CTF_PREMULTIPLIED>` at 174); tile `#define`s at `cuda_settings.h:92–141`; runtime `%`/`/` index math at `diff2.cuh:73–82,156–166` and `wavg.cuh:59–66`; `AccProjectorKernel` by-value runtime dims at `acc_projectorkernel_impl.h:15–31`; `cudaFilterModeLinear` at `acc_projector_impl.h:96`; CMake arch fallback 50/75 at `CMakeLists.txt:188–202`; fast-math flags **only in comments** in `cmake/BuildTypes.cmake` (the `--default-stream per-thread` is at `BuildTypes.cmake:6`, i.e. base flags, *not* Release — minor). **Confirmed** zero `nvrtc`/`cudaGraph`/`StreamBeginCapture` hits in `src/`. The convert-weights kernel chain (`getMaxOnDevice:2200 → exponentiate:2207 → filterGreaterZero:2240 → sort:2269 → arrayOverThreshold:2330–2344`) matches the note's `1893–2440` range. The "9-bit fixed-point" texture-interpolation claim is standard hardware behavior (not source-verifiable).

**Verdict: KEEP — reframe as the enabling layer for #24, with standalone value only in S1/S5.** S1 (fused epilogue + histogram-select adaptive_fraction) is the highest-leverage piece and is a **hard prerequisite** for #24's batched coarse pass. S3 (shape specialization) is the second prerequisite. S4 (CUDA Graphs) is nice-to-have, needs #8 first. S5's Hopper/Blackwell targets (`sm_90a`/`sm_100a`, `wgmma`, clusters+DSMEM) are **untestable and not deliverable on this Ada GPU** — the testable slice of S5 is `sm_89` builds + `-ftz`/`__sincosf` in specialized variants.

**Revised speedup (stage: weights/sort/sync + current-kernel micro).** S1: weights/sync stage 3–5× (≈10% → ≈2–3% of E-step). S3: +15–30% on current CUDA-core kernels; larger once diff2 is a GEMM (keeps MMA utilization >50%). S4: +5–15% at small boxes. S5 (Ada-slice): +5–10%. Assumptions: convert-weights chain is launch/sync-bound (small boxes) — unmeasured.

**Dependencies.** Must-be-done-together: **#24** (S1/S3 are its epilogue/tiling); **#8** (S4). Independent: S5 fast-math slice.

**Work-package spec.**
- *Scope:* `diff2.cuh`/`wavg.cuh`/`BP.cuh` (S1 fused epilogue + S2 wavg+BP fusion), NVRTC/AOT variant table (S3), `acc_ml_optimiser_impl.h` (graph capture), `CMakeLists.txt`/`BuildTypes.cmake` (sm_89 + per-variant `-ftz`/`__sincosf`).
- *Steps:* (1) S5-Ada: sm_89 build + fast-math only inside specialized phase kernels (keeps default FP32 path bit-stable); (2) S1: fused coarse GEMM epilogue with histogram-select (exact up to bin granularity + conservative bin); (3) S3: AOT bucket table keyed on `(sm, shape, precision)` (~10–30 variants/run); (4) S4 after #8: capture per-batch sequence.
- *Test layers:* **L1** (specialized vs generic kernel, `ms/particle` + bit-diff); **L2** (per-stage timers, pose/pmax/nr-significant identical); **L3** milestone.
- *Acceptance:* shape specialization bit-identical up to FMA contraction order; fused epilogue's significant-set identical to FP32 baseline (histogram granularity + conservative bin); no FSC change.
- *Effort:* 8–15 agent-days total (S5-Ada 1–2; S1 3–5; S3 3–5; S4 2–3).

---

## Finding #26 — Particle Compression: Subspace + Quantization (`T1-Particle-Compression-Subspace-and-Quantization.md`)

**Code spot-check.** Verified: C0 baseline (coarse Fourier crop exists — `windowFourierTransform(op.Fimg[img_id], Fimg, exp_current_image_size)` at `acc_ml_optimiser_impl.h:1249`, coarse-size rule at `ml_optimiser.cpp:5775–5797`); C1 soft-mask (`my_mask_radius = particle_diameter/(2·pixel_size)`, `softMaskOutsideMap` at `ml_optimiser.cpp:6312–6391`); `selectOrientationsWithNonZeroPriorProbability` at `ml_optimiser.cpp:6023` (range 6000–6036); `--float16` I/O-only precedent at `preprocessing.cpp:57`. All correct. The C1 "exact up to mask/delocalisation" and C2 "error ~ N(0,‖P⊥‖²)" arguments are mathematically sound; C4's quantization-variance table (`Δ²/12`) is correct.

**Verdict: KEEP — but gate C2/C3 behind their offline experiments before committing budget.** C0 is already deployed (not a new finding). C1 is exact-until-mask, recommended, medium effort. C2 is **explicitly gated** on the singular-spectrum experiment (its "2–5×" is unmeasured and the rank `r(ε)` is unknown for real maps). C3 is the highest-value global-search win and stacks multiplicatively with #24 (both compress the same `[B·T × O]·[O × N]` cross term). C4 is the I/O/prep endgame and depends on #16.

**Revised speedup (stage: coarse diff2 FLOPs + I/O/prep).** C1: 1.5–3× early/mid, ~1–1.5× late (shrinks as delocalisation grows). C2: 2–5× coarse FLOPs **iff** `r(ε)` is small — unmeasured, could be ~1× if the whitened projection library is full-rank. C3: up to ÷n_ψ (24–96) in FLOPs → realistic 5–20× on the global coarse pass (the order-3 2.7 GMAC/particle term), ~3–5× for local searches. C4: 5–10× on I/O/prep. Assumptions: C3's polar-resampling ranking agrees with Cartesian (to be confirmed by L0); C2's spectrum decays (to be confirmed by L0).

**Dependencies.** C4 must-be-done-together with **#16 Step 1** (it is the cache's quantization+residency extension) and subsumes **#15**. C1/C2/C3 compose multiplicatively with **#24** (the compressed problem is still a GEMM). C1 interacts with **#6/12a** (same per-particle forward-model discipline).

**Work-package spec.**
- *Scope:* `ml_optimiser.cpp` (C1 crop + σ² re-estimation; C3 polar resampling), `acc_ml_optimiser_impl.h` (C2 projection; C4 cache), `preprocessing.cpp` (C4 INT8 writer, optional).
- *Steps:* (1) **L0** experiments *first*: (a) singular spectrum of whitened order-4/5 projection libraries → decide C2 `r(ε)`; (b) polar-resampling ranking agreement → decide C3; (2) C1 Shannon box; (3) C3 polar ψ-FFT for global searches; (4) C4 INT8/FP16 GPU-resident cache (after #16); (5) C2 only if (1a) shows low rank.
- *Test layers:* **L0** gates C2/C3 (no RELION change). **L1** for C1/C3 kernels (`ms/particle` + max output deviation). **L2** at G2/G3 (C3), L4/L5 (C1/C2), per-stage timers + pose/pmax/nr-significant/maps vs baseline. **L3** final FSC.
- *Acceptance:* C1 exact (cropped sum == full sum when mask+CTF·P support ⊆ D′); C3 ranking agreement (identical top-K coarse significant set within margin); C2 fine pass always exact (posteriors reaching M-step uncompressed); C4 0.02% SNR loss for INT8 (per the table); final iteration FP32.
- *Effort:* 15–25 agent-days (C1 3–5; C3 5–8; C4 4–6 after #16; C2 5–8 *only if* L0 passes).

---

## `_cuda-file-inventory.md`

**Code spot-check.** Line counts verified exact: `diff2.cuh` 613, `BP.cuh` 826, `wavg.cuh` 154, `cuda_device_utils.cuh` 311, `cuda_settings.h` 155, `cuda_ml_optimiser.cu` 299. Purpose summaries are accurate (e.g. `cuda_ml_optimiser.cu` indeed holds `doThreadExpectationSomeParticles` and the per-particle `accDoExpectationOneParticle` loop; `BP.cuh` holds 2D/3D/`_SGD` backprojection kernels — the `_SGD` variant is a *useful* addition the inventory omits). No factual errors found.

**Verdict: KEEP as-is** (optionally add the `_SGD` BP kernel and the `eulers_per_block=1`/2D diff2 instantiations for completeness).

---

## Final Summary Table

| # | Finding (note) | Verdict | Revised speedup (target stage, assumptions) | Deps (MOC #) | Effort (agent-days) |
|---|---|---|---|---|---|
| 1 | Backprojector/Wavg atomics | **SPLIT** — wavg warp-reduce KEEP (interim); BP atomics KEEP (durable, never a GEMM) | wavg 1.5–3×; BP 1.2–2× (if atomic-bound — ncu-first) | wavg→#24; BP independent | 1.5–3 |
| 7 | Diff2 memory layout | **SPLIT** — Fix B (ceilfracf) KEEP trivial; Fix A/C SUPERSEDED by #24 (stopgap only) | A+C 1.2–1.5× coarse; B ≈1% | none (A/C dead after #24) | 0.5 (B); +1–2 (A/C) |
| 8 | Stream syncs | **KEEP** — reframe as #24/#25 enabler | 10–20% small boxes, ~0 large (launch/sync-bound) | #25-S4, #24 (must-together) | 2–3 |
| 9 | AoS PCIe scatter | **KEEP** free cleanups only; else SUPERSEDED by #24 | <1–2% | #24 subsumes | 0.5 |
| 10 | Mixed precision | **SUPERSEDED** by #24; residuals MERGE→#25 (fast-math), #26 (storage) | fast-math only: low single-digit % | →#25 | 0.5 (folded) |
| 15 | Multi-res stack I/O | **KEEP** (cheap interim), subsumed by #26 C4 | 5–10% early iter, ~0 late | #6/12a (soft); →#26 | 2–3 |
| 16 | Precomputed Fourier stacks | **KEEP Step 1** (top durable win + prereq for C4); Step 2 deprioritized | 5–10× prep stage, 3–6% e2e | #26 C4 (must-together); →#15 | 2–3 |
| 24 | TensorCore GEMM diff2/wavg | **KEEP** (headline) | coarse 10–30× (global) / 5–15× (local, on-the-fly); fine 3–6×; wavg 2–4× (model) | #25, #16/#26, #8 (must-together) | 15–25 |
| 25 | Kernel spec/JIT/fusion/graphs | **KEEP** — enabling layer for #24 | S1 3–5× weights/sync; S3 +15–30%; S4 +5–15%; S5-Ada +5–10% | #24, #8 | 8–15 |
| 26 | Particle compression | **KEEP** — C2/C3 gated on L0 | C1 1.5–3×; C2 2–5× (gated); C3 5–20× global; C4 5–10× prep | #16 (C4); #24 (multipl.); #6/12a (C1) | 15–25 |

## Factual errors / stale citations found in the vault

1. **#7 line numbers stale:** read-phase bank-conflict loop is `diff2.cuh:178–179` (not 124–131, which is the projection/write phase); `ceilfracf` usage is `diff2.cuh:65` (not 57); global atomics are `diff2.cuh:188` (not 148–151); CUB BlockReduce at 217–218 / 489–490 (not 218/490). Table omits `eulers_per_block=1` and 2D instantiations.
2. **#1 line numbers stale:** 24-atomics block is `BP.cuh:355–399` (not 233–274); wavg atomics are `wavg.cuh:147–149` (not 95–101). Note omits the `cuda_kernel_backproject3D_SGD` duplicate 24-atomic block (`BP.cuh:407/607–649`) and the 2D 12-atomic block (`155–169`).
3. **#10 write-path cite stale:** `image.h` `float2half` write path is `:779–783`, not "~747".
4. **#15 mis-attributed quote:** the `fseek(fimg, offset + datasize * img_select, SEEK_SET)` cited at `rwMRC.h:524–527` is in **`writeMRC`** (WRITE_REPLACE), not `readMRC`; the read-path slice-seek claim is true but the quoted line is write-side.
5. **#16 off-by-one:** MRC mode-3/4 rejection is `rwMRC.h:209–212`, not 208–211.
6. **#25 minor:** `--default-stream per-thread` lives in base `RELION_NVCC_FLAGS` (`cmake/BuildTypes.cmake:6`), not the Release-specific flags, and the note's H100/B200 `wgmma`/clusters/`sm_90a`/`sm_100a` assumptions are untestable (and partly undeliverable) on the actual Ada 8 GB test GPU.
7. **#24/#26 environment mismatch (not an error in the code, but a spec-relevant gap):** the cost-model tables assume box 360 / 1.05 Å and H100/B200-class GPUs; the implementation/test environment is box 256 / 1.2445 Å on a single 8 GB Ada — the order-4 "4.1 GB/class projection library" does not fit, and `wgmma`/TMA/clusters are unavailable. All coarse-box/GMAC figures must be recomputed against the L2 checkpoints' real `image_coarse_size` values.

*No mathematical/algebraic errors were found in the GEMM reformulation (#24), the compression reframing (#26), or the "FFT is an iteration-invariant / MTZ is a mismatch" argument (#16).*
