---
type: "releases"
aliases: ["REL-v1", "Releases"]
---

# Releases

One entry per release, newest first. Each entry records:
- **Tag and exact commit:** the peeled SHA in the testbed repository `/opt/relion-opt-tools/testbed/src/relion`.
- **Build receipt:** where available.
- **Release notes:** what changed for a user, how to enable it, and the measured effect.
- **Evidence and limitations.**

Only changes actually shipped in the tagged commit belong in an entry. Integration branches that are not tagged are not releases; see the unreleased section.

| Release | Tag | Commit | Date | Headline (test scope as stated) |
|---|---|---|---|---|
| v20 | `relion-opt-v20` | `87d9269a7a99137dfd589fa6e40ac28b719133f2` | 2026-12-16 | v19 + POL-M05/M09/M10/M11 fast deterministic CPU Bayesian polishing fit (fused loader, single-precision fast path, concurrent movie workers, socket placement); user-reported **40× fitting speed-up** on the R430 cluster for the code-identical candidate `9cbd788c`; local fit loop 59.70 → 3.47 s/movie (`--j 14`), exact-mode bitwise = stock, layout-invariant fast path; CPU/CUDA archive, cubin, CTF/recombination parity and Ada-regression gates PASS. |
| v19 | `relion-opt-v19` | `2ebac63d0ba3e9d72d57495727b8aa79461e6d78` | 2026-12-14 | v18 + I100 one read-only projector copy per node (file-backed mmap) for MPI CTF refine / polishing; exact parity, dispatch/engagement, CPU/CUDA archive, cubin, Ada-regression and memory/reproduction gates PASS; v18 control OOM-killed at 4 ranks on a 400³ fixture while v19 stayed flat. Memory/robustness, no speedup claim. |
| v18 | `relion-opt-v18` | `dccc9bdd11e227147172ffc1811a5fadaa61bb05` | 2026-12-14 | v17 + I99 leader-only `Transforming references ...` transform with MPI broadcast for CTF refine and Bayesian polishing; exact output parity and CPU/CUDA archive, dispatch, cubin and Ada-regression gates PASS; transform-phase whole-node peak −35.3% on small fixtures. Memory/robustness, no speedup claim. |
| v17 | `relion-opt-v17` | `175731e2c0a38e9e76fa0eef8e1e191578b94fa2` | 2026-12-14 | v16 + I72 device tail on by default and mask-cache ownership fix, plus inline BP8 backprojection by default on Pascal; dispatch/leak/parity/Ada-regression gates PASS, P100 postprocess masked-FSC gate for BP8 still outstanding. |
| v16 | `relion-opt-v16` | `8f018c20d92e7fe0c6af5e0f30de6bcd22a021cc` | 2026-12-11 | v15 + I95 CUDA no-alignment 3D classification/projector admission; installed default classification 190.6 s, native floor gates PASS. Donor 3.90× vs earlier native CPU; no P100 timing claim. |
| v15 | `relion-opt-v15` | `8fd32445bd98e47bb8c6f15a1062746e25c9034f` | 2026-12-11 | v14 + `opt/int24` CUDA refinement (multi-body, back-projection tables, active-pixel scoring, packed transfers, start-up) and release log lines; FIX-BG-L3 57.2 s from the archive build, strict FSC pass. |
| v14 | `relion-opt-v14` | `40481766e428415c70441417dc0f252c74285eb7` | 2026-12-10 | CPU polishing: parallel TIFF/recombination and reference FFTs, lower cold RAM and exact resume skip; no tiling or new CUDA refinement claim. |
| v13 | `relion-opt-v13` | `5119645236dad3e59ba3e5432452261801a40655` | 2026-12-09 | Exact fine-job bitmap reuse and Fourier scoring-window logs; strict masked FSC; no reliable wall gain claimed. |
| v12 | `relion-opt-v12` | `d2f7f0a03d2ff7d7f5989c850ceb91631d458c0e` | 2026-12-08 | Exact inverse-noise grid reuse; strict FSC in three Ada pairs; local median paired wall −0.90% near repeat spread. |
| v11 | `relion-opt-v11` | `3701edccc2592562e76692584e1d1fb82933dc52` | 2026-12-07 | Standard CMake source release; H15 fix and Pascal compatibility. No new speedup credited. |
| v10 | `relion-opt-v10` | `3b5f1654c19226f79a765a97ff484d834c02de19` | 2026-12-07 | 64.2 s twice at n3/j8, 9.36× vs pinned 601.0 s; strict FSC pass |
| v9 | `relion-opt-v9` | `3aa22d60` (full SHA: `git rev-parse relion-opt-v9^{}`) | 2026-12-04 | v8 + batched cross-correlation first iteration: TRPV5-50K −11.0% vs v7 (first iteration 177 → 35 s), beta-gal L3 −3.3%; resolution matched |
| v8 | `relion-opt-v8` | `d297a0b1` (full SHA: `git rev-parse relion-opt-v8^{}`) | 2026-12-04 | v7 + allocator polling and packed reference fetch: beta-gal L3 −3.4%, TRPV5 order-6 iteration −6.5%; resolution matched |
| v7 | `relion-opt-v7` | `a2456f26` (full SHA: `git rev-parse relion-opt-v7^{}`) | 2026-12-04 | v6 + broad-posterior back-projection/fine pass: beta-gal L3 −6%, TRPV5-50K −14%; resolution matched |
| v6 | `relion-opt-v6` | `a8add8f37203e99618244e194a67cc030b443461` | 2026-12-03 | v5 + large-box/host fixes: beta-gal L3 ≈164 s → ≈138 s (−16%), RIB-30K −22.8%; resolution matched |
| v5 | `relion-opt-v5` | `717ec45879dc5ba616a57578d2a80a8b5420471f` | 2026-12-03 | v4 + faster global search: global-phase E-step −22…−36% (L2), RIB-30K −25% for A2 alone; resolution matched |
| v4 | `relion-opt-v4` | `b9a7673b33dd2c8fbbcfc2e0baf88d4653d0c178` | 2026-11-25 | v3 + runtime features: ≈186 s → ≈166 s; resolution matched |
| v3 | `relion-opt-v3` | `7f4a018db1bdafdab9ca10ceebf6009350329903` | 2026-11-25 | v2 + compiler fixes: ≈233 s → ≈186 s (−19.7%); resolution matched |
| v2 | `relion-opt-v2` | `c1424c86df508d99f4d008b0228553b6aa442331` | 2026-11-25 | ~234 s default; ~227 s with the opt-in CTF cache (−4.5%), resolution matched |
| v1 | `relion-opt-v1` | `ac37b9d83430d4f4ade8265adea1c06aa3f90c16` | 2026-11-22 | 601 s → 234 s (~2.57×), resolution matched |

---

## Unreleased

The next work is tracked in [[02-Roadmap]] and [[04-Backlog]].

- None. The experimental POL-M05 (`8cc8e01`) and POL-M11 (`9cbd788c`) cluster-test sources are superseded by v20; their packages remain under `MotionRefine-speedup/` for provenance.

## v20 — relion-opt-v20

- **Tag:** annotated `relion-opt-v20` peels to `87d9269a7a99137dfd589fa6e40ac28b719133f2` (`release/relion-opt-v20`, worktree `src/wt/REL20`). It is branched from the v19 tag `2ebac63d` and adds three commits:
  - `12ba39f2`: the net code change v19 → `9cbd788c` (POL-M05, POL-M09, POL-M10, POL-M11) as one commit.
  - `42dbb2f1`: `RELION_VERSION_SUFFIX` `-relion-opt-v20` and the v20 section of `README-opt.md`.
  - `87d9269a`: the NEON CPU policy test updated for the automatic correlation crop.
  - The source tree equals the cluster-tested `9cbd788c` apart from the version string, the docs and that test.
- **Source artifact:** `/workspace/projects/relion-opt-releases/relion-opt-v20.tar.gz`, SHA-256 `38e0cc3ba0171f5d3bbc362765348ffd6c39b3f569d564f6bc5ef148e5aa8365` (adjacent `.sha256`). Regenerated from the tag and byte-identical. The R430 batch script `relion-opt-v20-polish_fit_r430.sbatch` sits beside it; it is the cluster-tested script with only the version check and install path updated.
- **Changes (CPU `relion_motion_refine[_mpi]` only):**
  - [[POL-M11]]: fused frame-batched fit loader and a single-precision fast path, on by default.
  - [[POL-M05]]: `--mg_workers` concurrent movies, `--cc_crop_radius`, streamed frames.
  - [[POL-M10]]: one-open TIFF session, cached metadata and defect mask, exact extraction.
  - [[POL-M09]]: opt-in `--scratch_dir` staging.
  - Socket-level worker placement (`--mg_bind`).
  - Review fixes from [[EXP-POL-M11-REVIEW]].
  - v19 per-node projector sharing and all CUDA paths are unchanged.
- **Enable / opt-out:** on by default; `--j` and `--mg_workers` select the layout. `RELION_M11_EXACT=1 RELION_M11_STOCK_RNG=1` gives output bitwise equal to stock `--j 1`. `RELION_M11_LOADER=0` restores the v19 fitting numerics. `README-opt.md` documents options, markers and memory.
- **Measured effect:**
  - **Cluster (user-reported, logs not supplied):** 40× speed-up of the fitting step on the R430 nodes (2 × E5-2660 v3) for the code-identical candidate `9cbd788c`.
  - **Local ([[EXP-POL-M11-FIT]], [[EXP-POL-M11-PLACEMENT]]):** 4 real 8192²×40 LZW movies with the real 600 px reference. The fit loop took 59.70 s/movie with stock `--j 1` and 27.69 s/movie with stock `--j 14`, against 3.47 s/movie for v20 at `--j 14`. With 4 movie workers on a 24-movie replica, v20 ran at 2.73–2.92 s/movie.
- **Gates run for this tag (`runs/REL20/gates.log`, exit 0, no `GATE_FAIL`):**
  - G1: affinity unit test, NEON CPU policy test, scratch-stager test (including its TSan build), I99/I100 dispatch tests (default and `=0`).
  - G2: fast path engaged and output bitwise equal to `9cbd788c` (16/16 files).
  - G3: exact mode bitwise equal to stock `--j 1` (16/16).
  - G4: 2 MPI ranks × 2 workers bitwise equal to a single process (16/16).
  - G5: `RELION_M11_LOADER=0` engages the stock path.
  - G6: v19-vs-v20 frame recombination identical (4/4 files).
  - G7: v19-vs-v20 CTF refine parity (digest `7d54ae5f…`).
  - G8: polishing from the full CUDA-suite build bitwise equal to the CPU build (16/16).
  - G9: v19-vs-v20 Ada refinement regression, identical printed Å (last resolution 8.31724 Å).
  - Clean non-Git **CPU** archive build (`build-cpu.out`): `5.1.1-relion-opt-v20`, no commit suffix, new options present.
  - Clean non-Git **CUDA** archive build with the user's configure line (DoublePrec_CPU, POLISH_FFTW_THREADS, haswell, PASCAL_FP32_GEMM, `CUDA_ARCH=60;89`, CUDA 12.9.1): 122 installed binaries; `cuobjdump` shows 7×sm_60 and 7×sm_89 cubins.
- **Limits:**
  - The 40× figure is user-reported; its baseline arm and logs are not in this record.
  - No masked-FSC qualification of a refinement after v20 polishing.
  - Frame recombination speed is unchanged.
  - Non-default `--first_frame` is unverified ([[POL-M08]]).
  - Unsupported inputs (EER, MRC, IMOD 4-bit, upsampling) take the stock path.
  - Not built locally with GCC 7.4.
  - Exact mode forces one movie worker.
  - GitHub publication status: [[08-GitHub-Publication]].

## v19 — relion-opt-v19

- **Tag:** annotated `relion-opt-v19` peels to `2ebac63d0ba3e9d72d57495727b8aa79461e6d78` (`release/relion-opt-v19`, worktree `src/wt/REL19`), branched from the v18 tag `dccc9bdd` and carrying only the qualified net [[I100]] change (`9ee86bcb`) plus the version/docs commit (`2ebac63d`). The `wp/I100` MPI shared-window prototype (`cf1b42cc`) was **not** shipped. Local project release, not published upstream.
- **Source artifact:** `/workspace/projects/relion-opt-releases/relion-opt-v19.tar.gz`; SHA-256 `dd407bc3ea18b35e7a20c68369adcc5e98a85dd89b6002450234ca7f5c8908b3` (adjacent `.sha256`). Regenerated from the tag and byte-identical to the branch-head export used for the archive builds.
- **Changes:** [[I100]] **one read-only projector copy per node.** `ReferenceMap::load` gained an optional `Complex* const* externalProjectors` so rank 0 builds the two Fourier volumes directly into a cache file created next to the postprocess STAR; every rank then `mmap`s it read-only and aliases `Projector::data` through `MultidimArray::alias` (`destroyData=false`). All ranks on a node share one physical page-cache copy. The cache file is unlinked after every rank has mapped it. No `/dev/shm`, MPI-3 shared-window or new dependency; file/mmap failure falls back to the v18 broadcast. `CtfRefiner`/`MotionRefiner` hooks, the leader-only transform, serial behaviour, [[POL-M04]] resume skip, projector precision/padding, FSC weights and all prediction/fitting arithmetic are unchanged.
- **Enable / opt-out:** on by default in `relion_ctf_refine_mpi` and `relion_motion_refine_mpi`, no flag needed. `RELION_I100_NODE_SHARE=0` restores v18's per-rank broadcast copies; `RELION_I99_REF_BCAST=0` still restores the v17 per-rank transform. `tests/i100_ref_share_mode.cpp` pins default and `=0`. Engagement: ` + Reference projectors built on rank 0 and shared read-only by N ranks.` (v18 printed ` + Reference projectors built on rank 0 and broadcast to N ranks.`). `README-opt.md` documents the change.
- **Measured effect ([[EXP-I100-NODE-SHARE]]):** installed-archive 400³ double pad-2 synthetic fixture, 1–4 ranks on one 24 GiB cgroup — v18 (`=0`) control whole-node peak 15.517 / 22.033 / 23.875 GiB at 2/3/4 ranks and **OOM-killed at 4 ranks (exit 137)**; v19 12.038 / 12.115 / 12.141 GiB (flat, exit 0). Per-rank `VmHWM` at 4 ranks: v18 12.057 / 7.353 / 6.545 / 6.397 GiB vs v19 12.056 / 0.028 / 0.028 / 0.028 GiB. On the installed-archive 256³ CTF fixture the transform-phase process-RSS peak at 3 ranks fell 6.207 → 3.258 GiB (−47.5%). Exact `particles_ctf_refine.star` digest `7d54ae5fa05df4b1087388ad15271ccacdc1671f8ebbf3c04b5083c35d3f73c7` across 1–4 ranks, the `=0` control and the installed v18/v19 binaries; identical `tracks.star`, three FCC maps, polished-stack pixels/header/STARs and frame B factors on the polishing cold/resume fixtures.
- **Gates run for this tag (`runs/REL19/gates.log`, exit 0):** `i99`/`i100` dispatch mode tests (default + `=0`), engagement counters on installed binaries, v18-vs-v19 Ada refinement regression with identical printed Angstrom values (last resolution 8.31724 Å), v18-vs-v19 CTF refine parity, installed-archive memory + exact parity, and the installed-archive 400³ OOM reproduction. Clean non-Git **CPU** archive build/install reports `5.1.1-relion-opt-v19` with no commit suffix, four CPU tools plus `refine`/`refine_mpi`, `--reference_threads`/`--skip_log_pdf` intact and FFTW threads linked. Clean non-Git **CUDA** archive build (`CUDA_ARCH=60;89`, CUDA 12.9.86, `PASCAL_FP32_GEMM=ON`) reports `5.1.1-relion-opt-v19` with 7 `sm_60` + 7 `sm_89` cubins. Receipts in `runs/REL19/` and `runs/I100/`; `check_vault.py --testbed` validates the row SHA against the peeled tag.
- **Limits:** memory/robustness fix, not a speedup — no wall-time, FSC or 10× credit. No masked-FSC, final-map, production 600³ or P100 measurement; the 600³ production figures in [[I100]] are conditional geometry estimates, and the Ada check is a regression, not new qualification. The cache file needs ~2 × projector volume free on the postprocess STAR's filesystem during startup, and other nodes read it through the shared filesystem. CUDA refinement/classification paths unchanged.

## v18 — relion-opt-v18

- **Tag:** annotated `relion-opt-v18` peels to `dccc9bdd11e227147172ffc1811a5fadaa61bb05` (`release/relion-opt-v18`, worktree `src/wt/REL18`), branched from the v17 tag `175731e2` and carrying only the two qualified [[I99]] commits (`ceb0f9c6`, `63cf6e02`) plus the version/docs commit (`dccc9bdd`). Local project release, not published upstream.
- **Source artifact:** `/workspace/projects/relion-opt-releases/relion-opt-v18.tar.gz`; SHA-256 `3be1ed1228f4370065c98d273d44e12911a986abceea3a92adfa454f49544c2c` (adjacent `.sha256`). Regenerated from the tag and byte-identical to the branch-head export used for the archive builds.
- **Changes:** [[I99]] **leader-only reference transform + MPI broadcast.** In `relion_ctf_refine_mpi` and `relion_motion_refine_mpi` only rank 0 performs ` + Transforming references ...` (mask, two padded 3D FFTs, two Fourier projectors); the projector geometry and Fourier volumes are broadcast through `MpiNode::relion_MPI_Bcast` (chunked), and followers reconstruct identical `Projector` state via `initialiseData` before receiving. `CtfRefiner`/`MotionRefiner` gained a virtual `loadReference` hook; serial programs, the [[POL-M04]] recombination-only resume skip, projector precision/padding, FSC weights and all prediction arithmetic are unchanged. New header-only helper `src/jaz/single_particle/reference_map_mpi.h` + policy `i99_ref_bcast_policy.h`; no new dependency or user-facing flag.
- **Enable / opt-out:** on by default in the two MPI programs, no flag needed. `RELION_I99_REF_BCAST=0` restores the v17 per-rank transform. `tests/i99_ref_bcast_mode.cpp` pins default and `=0` modes. Engagement: the leader prints ` + Reference projectors built on rank 0 and broadcast to N ranks.`; ` + Transforming references ...` appears once. `README-opt.md` documents the change.
- **Measured effect ([[EXP-I99-REF-BCAST]], 256³ double pad-2 CPU fixtures, 1–4 MPI ranks):** CTF refine transform-phase whole-node peak 3.187 / 6.398 / 9.597 GiB at 1/2/3 ranks for the v17 / `=0` control versus 3.187 / 4.139 / 6.207 / 8.276 GiB at 1/2/3/4 ranks for v18 (−35.31% at 2 ranks, −35.33% at 3 ranks). Per-rank `VmHWM`: leader 3.199 GiB (transform scratch), followers 2.456 GiB (projectors only); control 3.199 GiB on every rank. Polishing cold total CPU at 4 ranks 54.66 → 31.24 s (−42.8%, duplicate FFT work removed); wall time similar. Exact `particles_ctf_refine.star` digest `7d54ae5fa05df4b1087388ad15271ccacdc1671f8ebbf3c04b5083c35d3f73c7` in all CTF arms, and identical `tracks.star`, three FCC maps, polished-stack pixels/header/STARs and frame B factors across all polishing arms, including the `=0` control, the v17 CPU binary and the installed archive binaries.
- **Gates run for this tag (`runs/REL18/gates.log`, exit 0):** dispatch policy default + `=0`; engagement counters on installed binaries; v17-vs-v18 Ada refinement regression with identical printed Angstrom values (last resolution 8.31724 Å) and no Pascal marker on Ada; v17-vs-v18 CTF refine parity; installed-archive CTF memory + exact parity. Clean non-Git **CPU** archive build/install reports `5.1.1-relion-opt-v18` with no commit suffix, four CPU tools plus `refine`/`refine_mpi`, `--reference_threads`/`--skip_log_pdf` intact and FFTW threads linked. Clean non-Git **CUDA** archive build (`CUDA_ARCH=60;89`, CUDA 12.9.86, `PASCAL_FP32_GEMM=ON`) reports `5.1.1-relion-opt-v18` with 7 `sm_60` + 7 `sm_89` cubins. Receipts in `runs/REL18/` and `runs/I99/`; `check_vault.py --testbed` validates the row SHA against the peeled tag.
- **Limits:** a memory/robustness fix, not a speedup — no wall-time, FSC or 10× ledger credit. Each rank still holds its own copy of both Fourier projectors, so steady-state projector memory still scales with rank count; per-node read-only sharing ([[I99]] design 2, [[POL-M05]]) remains open. Broadcast costs a small amount of startup time at many ranks on one node. No masked-FSC, final-map, production 1600³ or P100 measurement; CUDA refinement/classification paths are unchanged and the Ada check is a regression, not a new qualification.

## v17 — relion-opt-v17

- **Tag:** annotated `relion-opt-v17` peels to `175731e2c0a38e9e76fa0eef8e1e191578b94fa2` (`release/relion-opt-v17`, worktree `src/wt/REL17`). v16 tag `8f018c20` plus the I72 mask-cache ownership fix (`8f0ee25e`, cherry-picked without the experimental tail slab), the Pascal BP8 default (`1a3e410c`), release docs/version/profile text (`693174d2`, `97b392e9`) and the I72 device-tail default (`175731e2`). The initial local tag at `97b392e9` was **superseded**: v17 is local-only, not published upstream, and its tarball was regenerated from the final tag.
- **Source artifact:** `/workspace/projects/relion-opt-releases/relion-opt-v17.tar.gz`; SHA-256 `517f4d1f8636f160e631c104c63f87a9ddb6238d432f5d794fb8bff47468933d` (adjacent `.sha256`). Local project release, not published upstream.
- **Changes:**
  - [[I72]] **Mask-geometry ownership fix.** The other-body soft-mask table was a header-level `thread_local` keyed to OpenMP threads, with three `cudaMalloc`s per slot and no owner; a failed allocation left the slot half-initialised. It is now owned by its optimiser worker (`MaskBank` in `MlOptimiserCuda`), one aligned block per slot, key invalidated before reallocation, and NULL-on-pressure so the host subtraction path runs instead of aborting. Cache keys, eviction order and arithmetic unchanged.
  - [[I72]] **Device tail on by default.** `RELION_I72_DEV` now defaults to 1, so the masked FFT tail of the other-body subtraction stays on the GPU rather than downloading the G1 sum to the host. `RELION_I72_DEV=0` restores the v16 host tail; the per-call eligibility guards and fallback are unchanged. Because this path is now the default, the mask-geometry fix below is engaged in ordinary multi-body runs instead of lying dormant.
  - [[I96]] **Inline BP8 by default on Pascal.** v16 admitted BP8 only through the Volta warp-matching gate, so every compute 6.x device ran the scalar tiled kernel. v17 selects the same inline BP8 kernel on Pascal single precision. BB7 warp matching still requires compute 7.x; the Pascal shifted-image table variants stay off; calls with more than `BP8_CAP_PAIRS` (512) translations still take the scalar tiled kernel. Each process prints `PASCAL_BP8 inline engaged` once.
- **Enable / opt-outs:** all three changes are on by default where they apply. `RELION_I72_DEV=0` restores the v16 host tail; `RELION_PASCAL_BP8=0` restores the v16 scalar backprojector on Pascal; `RELION_BP8=0` still disables BP8 on every architecture. The mask fix has no switch: it changes ownership only.
- **Measured improvement (P100 cluster, job 680291):** global iteration-2 expectation 14.35 → 14.02 min (−2.3%, one matched pair, [[EXP-I96-I72-P100-680291]]). A production local-search iteration was reported at roughly 1 h → 25 min by the user; that boundary was not checked. The multi-body device-tail continuation in the same job fell 2.25 h → 1.64 h (−27%) with per-body corrected-FSC crossings within 0.0067 Å; that G2 path is the default in this release.
- **Gates run for this tag (Ada `sm_89` runtime, `sm_60` build):** dispatch policy 6 cases + Volta floor in three `RELION_CUDA_PROFILE_MAJOR` profiles; mask-cache worker-lifetime repro **28,565,248 bytes in 96 allocations (v16) → 0 bytes, 0 errors (v17)**; I72 `RELION_I72_DEV=2` parity on the multi-body fixture, 26 calls, maxrel 1.25e-14; v16-vs-v17 Ada regression on the same checkpoint with identical printed Angstrom values (last resolution 8.31724 Å) and no Pascal marker on an Ada device; clean-environment runs show `I72_DEV tails` with zero `host_tails`, `RELION_I72_DEV=0` shows the inverse, and `tests/i72_dev_mode.cu` pins the default/0/2 modes. Builds: `sm_89` only in the Ada binary, `sm_60` only in the Pascal binary (CUDA 12.9.86, `PASCAL_FP32_GEMM=ON`), both reporting `5.1.1-relion-opt-v17`. Receipts in `runs/REL17/`.
- **Limits:** no P100 runtime for the *BP8* default (sm_60 cubins/configure are build coverage), so its [[POL-GATES]] masked-FSC qualification is **outstanding**; the release note records it as a performance default with an opt-out, not a quality claim. The I72 device tail (G2) was A/B tested on P100 in job 680291 and is now default-on: 76 device-tail counters, 2.25 → 1.64 hrs, identical per-body estimated resolutions and internal corrected-FSC crossings within 0.0067 Å ([[EXP-I96-I72-P100-680291]]). That is one pair; the strict `relion_postprocess` L3 gate on the missing MRCs and alternating repeats are still open (`tools/slurm/p100-i72-g2-repeat-fsc.sbatch`). Everything else is Ada only. The experimental sparse-translation table and tail slab are **not** in this release.

## v16 — relion-opt-v16

- **Tag:** annotated `relion-opt-v16` peels to `8f018c20d92e7fe0c6af5e0f30de6bcd22a021cc` (`release/relion-opt-v16`, worktree `src/wt/REL16`). Includes both v15 and the qualified I95 stack through `844ae2e7`; preserves v14 CPU polishing and v15 release logging.
- **Source artifact:** `/workspace/projects/relion-opt-releases/relion-opt-v16.tar.gz`; SHA-256 `94dfb2f65a5cafd719b994706d81e10459f4c8f181bd2698d99c311d4a231880` (adjacent `.sha256`). Exact tested archive copied and verified at delivery path. Local release, not published upstream.
- **Changes:** [[I95]] CUDA 3D classification without alignment: correct fixed pose/shift indexing and fine-pass posterior normalization, plus capacity-aware projector admission to avoid transient-memory CPU FFT fallback. Existing CUDA scoring/backprojection pipeline, not a new GEMM/batched-particle driver. No new dependencies or sampling/padding/Pascal GEMM policy changes.
- **Enable:** normal `--skip_align` plus `--gpu` (or GUI GPU acceleration), no `RELION_*` opt-in. Qualified default is single-body non-helical SPA, 2D particles/3D reference. Other backends, no GPU request, `--skip_rotate`, unsupported geometries and helical/multi-body no-alignment retain CPU behavior. Normal `I95_GPU rank=...` markers confirm the supported route.
- **Opt-outs:** `RELION_I95_SKIPALIGN_GPU=0` restores CPU-only no-alignment execution; `RELION_I95_PROJECTOR_ADMISSION=0` restores previous projector admission. Truly insufficient device capacity still falls back. GPU particle arithmetic is single precision vs host double; classification is floor-qualified, not bitwise CPU identical.
- **Measured donor improvement:** FIX-RIB-CLS, 6000 particles, 288 px, K4, 25 iterations, LSU mask, n3/j8: I95 192.2/190.5 s (191.35 mean) vs earlier native 749.1/744.8 s (746.95 mean): **3.90×, −74.38% wall**. Vs earlier optimized CPU 502.3/502.6 s: **2.63×, −61.92%**. Those CPU/native ratios span sessions. The projector change alone has a same-session interleaved same-binary gain **−22.89%, 1.297×**. j12/j16 do not beat j8 ([[EXP-I95-PROJECTOR]]).
- **Archive qualification:** [[EXP-I95-V16-RELEASE]], `runs/REL16/stage-v16.sh`: clean non-Git standard full CMake build/install, CUDA 12.9.1, Release/Haswell, `CUDA_ARCH=60;89`; native images checked in both refinement executables; Pascal-only configure A2 off; installed version `5.1.1-relion-opt-v16`.
  - Installed **default classification 190.6 s** (integration observation, not a new timing campaign), native agreement 97.43%, main occupancy 0.8518 vs 0.8522, equal 9.65 Å resolution and map rel-RMS 5.607e-3: gates PASS. Prior GPU agreement 99.98%, main-map rel-RMS 6.165e-7.
  - Installed **BG L3 57.9 s**, strict corrected masked FSC PASS vs pinned baseline and earlier native; 21 Fourier-box records. **L2-MBSMOKE PASS**, zero I49 fallback lines.
  - Default GPU/rank engagement, zero projector CPU fallback in diagnostic default, old-projector-policy fallback, CPU opt-out, missing `--gpu` and `--skip_rotate` rollback checks PASS.
  - Full per-iteration reports/gates and build/installed hashes retained; maps and rebuildable build/export trees cleaned.
- **Limits:** runtime was Ada only; sm_60 cubins/configure are build coverage, not native P100 runtime or cluster speed. Minor-class differences against native predate I95 and remain under investigation. Particle batching was not implemented; multi-body release check is one update, not a fresh full-map transfer.


---

## v15 — relion-opt-v15

- **Tag and artifact:**
  - Annotated `relion-opt-v15` peels to `8fd32445bd98e47bb8c6f15a1062746e25c9034f`: `opt/int24` @ `80eba324` merged with `relion-opt-v14`, plus one release commit.
  - Source-only `/workspace/projects/relion-opt-releases/relion-opt-v15.tar.gz`; SHA-256 `e4f4a45aebe10ca1cb7736b1c9a7a572722df0cfedfdee52e260f89ea2c129e3` (adjacent `.sha256`).
  - Local project release, not published upstream.
- **Changes since v14 (CUDA refinement; v14's polishing is unchanged):**
  - **Multi-body:**
    - [[I66]] body-prior direction selection;
    - [[I67]] fused mask × reference and COM translation;
    - [[I72]] other-body subtraction on the GPU and host plan/mask reuse;
    - [[I77]] no GPU turns in multi-body iterations;
    - [[I78]] concurrent leader FSC;
    - [[I91]] single interleaved projector copy.
  - **Back-projection:**
    - [[I86]] translated-image tables, grouped weighted averaging, BP8 per-thread column;
    - [[I88]] wide-translation calls to BB7;
    - [[I61]] fine-job slot fix.
  - **[[I93]]:**
    - active-pixel lists for coarse diff2 and weighted averaging;
    - row-packed volume and projector-map transfers;
    - threaded pre-read, leader host list and overlapped initial low-pass;
    - FFTW clean-up fix.
  - Every change has a `RELION_*=0` opt-out; `README-opt.md` has the table.
- **Release logging:**
  - The leader prints `RELION-OPT build:` (compiler, build type, host `-march`, CUDA toolkit, `CUDA_ARCH`, profile, A2 compiled in or out, `PASCAL_FP32_GEMM`), `RELION-OPT MPI:` (library and ranks) and `RELION-OPT host CPU:`.
  - It also prints `RELION-OPT environment:`, which is either "no overrides" or one line per set `RELION_*`/`CUDA_*` variable; site paths are excluded.
  - Each follower prints `RELION-OPT device:` (name, `sm_XY`, SMs, clock, memory, driver and runtime, and the paths that device uses).
  - Logging only, no computation change.
- **Verification** (`testbed/runs/REL15/stage`, `stage-v15.sh`):
  - **Archive build:** fresh non-Git extraction; CMake configure, build and install with CUDA 12.9.1 and `'-DCUDA_ARCH=60;89'`. The `-DCUDA_ARCH=60` configure compiles the A2 scorer out.
  - **Binaries:** cubins `sm_60` and `sm_89` in both refinement executables; `--version` reports `5.1.1-relion-opt-v15`.
  - **FIX-BG-L3 from the installed default:** 57.2 s. Strict FSC pass against the pinned baseline (Δ −0.003 / −0.001 Å) and against the same-session native NAT.1 of 2026-12-10 (Δ +0.005 / −0.007 Å). Fourier-box log check passed (21 records); I93 engagement lines present.
  - **L2-MBSMOKE** (`runs/I66/l3.py --updates 1`): `L2_CANDIDATE_FIRST_UPDATE_PASS`, no I49 fallback.
  - **Log lines:** present in both runs.
  - **Draft found and fixed:** the first build printed the MPI library string with its trailing NUL (`stage-r1-nul`). That build was not tagged.
- **Limitations:**
  - Runtime was tested on Ada only. P100 was checked by native `sm_60` cubins and the `CUDA_ARCH=60` configure only.
  - The 10.4× figure is local and relative to the pinned 601 s baseline.
  - The multi-body 2.24× is from `opt/int23` qualification ([[EXP-I93-EXT]]); v15 itself ran only the one-update smoke.

---

## v14 — relion-opt-v14

- **Tag and artifact:** annotated `relion-opt-v14` peels to `40481766e428415c70441417dc0f252c74285eb7`. Source-only `/workspace/projects/relion-opt-releases/relion-opt-v14.tar.gz`; SHA-256 `6ab185a528a4e3156d8eb40782b5a8711480f03c74937ff3425b2aa5a20eda6e` (adjacent `.sha256`). Local project release, not published upstream. It includes v13, not the separate in-progress CUDA integration branches.
- **Changes:** [[POL-M01]] parallelizes single-frame extraction; [[POL-M03]] uses bounded strip threads for eligible TIFFs (`RELION_POLISH_SERIAL_TIFF=1` opts out); [[POL-M04]] skips unneeded reference projectors on complete resumes and uses precision-matched threaded FFTW for required transforms (`--reference_threads 1` or `-DPOLISH_FFTW_THREADS=OFF`); [[POL-M05]] releases no-longer-needed real reference buffers. [[POL-M02]] writes the particle STAR before the report and supports `--skip_log_pdf`. [[POL-M06|Movie tiling]] was screened, not implemented. MPI still distributes whole movies. CUDA scoring defaults, scientific settings and reference padding/precision defaults are unchanged.
- **Evidence:** [[EXP-POL-V14-RELEASE]] verified the archive's clean CPU/headless CMake build and install, exact native TIFF particle outputs in serial/MPI, cold tracks/FCC parity and report ordering/opt-out. Reviewed functional delta matches the tested polishing donor; display version and documentation are the only extras. [[EXP-POL-RECOMBINE]], [[EXP-POL-TIFF]], [[EXP-POL-REFERENCE]] and [[EXP-POL-RAM]] are the donor-stage timings/memory evidence. No production FSC, 1600³ or P100 performance result. The archived GPU path was configured for local `sm_89`, not newly CUDA-built or run.
- **Deployment:** bundled `README-opt.md` has the CPU-only and inherited CUDA recipes. Keep one rank per 64 GB node until peak RAM with the intended thread count and production stages is known. Test two ranks of `--j 20`, one bound to each socket, only with measured headroom (aim for 29–30 GB each and check the node/job peak). A recombination-only resume skips reference construction but does not guarantee the later per-rank peak fits.

---

## v13 — relion-opt-v13

- **Tag and artifact:** annotated `relion-opt-v13` at `5119645236dad3e59ba3e5432452261801a40655` in the shared testbed repository. Source-only `/workspace/projects/relion-opt-releases/relion-opt-v13.tar.gz`; SHA-256 `15a0de171bcf92aada2aa63e37d1f6b1e95d6942f2175d8a8e537b9a94b8059b`. Not published upstream.
- **Changes:** [[I82]] reuses scalar bitmaps in eligible short-translation, single-body 2D CUDA fine-job construction. `RELION_I82_FINE_JOBS=0` restores the legacy builder. [[I60]] logs actual Fourier scoring windows per optics group; no crop, sampling, rescoring, or Pascal GEMM policy change. No multi-body optimization included. Use bundled `README-opt.md` for the cluster CMake recipe; keep the previous GEMM selection.
- **Verification:** [[EXP-I82-FINE-JOB-RUNS]] records exact same-call GPU worklist audits and three paired local strict FSC passes. The release archive built and installed from a fresh non-Git extraction and its installed default and opt-out passed a fourth scientific comparison and the 21-iteration Fourier-box oracle. Native `sm_60` and `sm_89` images were checked; runtime tests were on Ada only. Wall differences were near run-to-run variation; no P100 or production wall claim. [[I81]] tracks the normal production runs.

---

## v12 — relion-opt-v12

- **Tag and artifact:** annotated `relion-opt-v12` at `d2f7f0a03d2ff7d7f5989c850ceb91631d458c0e` in the shared testbed repository. Source-only `/workspace/projects/relion-opt-releases/relion-opt-v12.tar.gz`; SHA-256 `80a8ec3211ded76ea3dc81576c94b09694087e7f063ce6849a5565cd6fee7a56`. Not published upstream.
- **Change:** [[I85]] reuses rank-local inverse-noise grids in ordinary single-body 2D CUDA likelihood refinement. `RELION_I85_NOISE_GRID=0` restores the legacy loop. No change to Pascal GEMM defaults, sampling, posterior, or MPI layout. The bundled `README-opt.md` gives the P100 CMake recipe (CUDA 12, `-DCUDA_ARCH=60`, `-DRELION_NATIVE_ARCH_VALUE=haswell`; keep `-DPASCAL_FP32_GEMM=ON` only if matching an already GEMM-enabled build).
- **Verification:** [[EXP-I85-NOISE-GRID]] records paired scientific checks, byte-exact live audits and the clean archive build/install receipts (`runs/I85/v12-stage/`). The release's installed MPI executable passed a local G3 smoke. Its serial executable passed the local 96-particle 600 px extraction smoke, not a 600 px active scoring grid or a production FSC result. Both `sm_60` and `sm_89` device images were built and checked; runtime validation was on Ada only. The production transfer is the user's normal refinement and log ([[I81]]); no P100 runtime or speed claim.

---

## v11 — relion-opt-v11

- **Tag:** annotated `relion-opt-v11` at `3701edccc2592562e76692584e1d1fb82933dc52` in the shared testbed repository; not published to GitHub.
- **Source download:** `/workspace/projects/relion-opt-releases/relion-opt-v11.tar.gz`; SHA-256 `ea4415e8e22b59b8ccf33ffa7757fc0d1ed803201e2994d50d68cf9d3c45cdc9`. Build and install with standard `cmake -S`, `cmake --build`, and `cmake --install`; the bundled `README-opt.md` documents toolkit and CPU prerequisites.
- **Changes:** [[H15]] worker-stream lifetime fix; [[C1]] architecture-selected defaults via `-DCUDA_ARCH`, including CUDA 12 `60`/`61`/`62` and mixed lists like `'-DCUDA_ARCH=60;89'`. Pascal stays on the non-GEMM scorer by default; `-DPASCAL_FP32_GEMM=ON` opts in to FP32 coarse GEMM with likelihood rescoring. The opt-in does not affect newer GPUs or enable the unsupported paths on Pascal. The qualified modern defaults require no `RELION_*` environment settings.
- **Verification:** [[EXP-V11-RELEASE]] lists exact build receipts and limits. The v11 default candidate passed strict beta-gal quality gates against same-session v10 and the pinned reference; no new speedup credited. The tagged opt-in build compiled both native `sm_60` refinement cubins and engaged the FP32 path in an Ada PTX-JIT smoke. No native Pascal runtime, comparison, or speedup claimed.

### Build and install on Pascal

Use **CUDA 12.x**, not CUDA 13.x, and a compatible NVIDIA driver and host compiler. Install the [standard RELION build prerequisites](https://relion.readthedocs.io/en/release-5.1/Installation.html) first. From the extracted `relion-opt-v11` source directory, run the following for a Tesla P100 (`sm_60`). Replace `/usr/local/cuda-12.9` with your CUDA 12 installation path. For other Pascal cards, use the card's compute capability (`61` or `62`) instead of `60`.

**Default build (per-particle coarse scoring, no GEMM):**

```sh
cmake -S . -B build-pascal \
  -DCUDAToolkit_ROOT=/usr/local/cuda-12.9 -DCUDA_ARCH=60 \
  -DCMAKE_INSTALL_PREFIX="$HOME/opt/relion-v11-pascal" -DFETCH_WEIGHTS=OFF
cmake --build build-pascal --parallel 8
cmake --install build-pascal
```

**Experimental build (FP32 coarse GEMM with likelihood rescoring):** use a separate build directory and install prefix so the two builds can be compared without overwriting either one.

```sh
cmake -S . -B build-pascal-gemm \
  -DCUDAToolkit_ROOT=/usr/local/cuda-12.9 -DCUDA_ARCH=60 \
  -DPASCAL_FP32_GEMM=ON \
  -DCMAKE_INSTALL_PREFIX="$HOME/opt/relion-v11-pascal-gemm" -DFETCH_WEIGHTS=OFF
cmake --build build-pascal-gemm --parallel 8
cmake --install build-pascal-gemm
```

No runtime tuning variables are needed for either build. `-DFETCH_WEIGHTS=OFF` skips model-weight downloads for an offline build; it does not disable refinement. Add `-DGUI=OFF` if building without FLTK/X11, or `-DRELION_NATIVE_ARCH=OFF` for an x86-64 host older than x86-64-v3. For a single binary targeting both P100 and Ada, use CUDA 12 and pass `'-DCUDA_ARCH=60;89'` as one quoted argument in a fresh build directory.

---

## v10 — relion-opt-v10

- **Tag:** `relion-opt-v10`, annotated (2026-12-07) in the shared testbed Git repository, on `opt/int13` at `3b5f1654c19226f79a765a97ff484d834c02de19`. Descends from v9; not published to GitHub.
- **Build receipt:** `testbed/builds/H7FineDefault` (`source.sha` = `bca0d4902e7a69d68285e1650ff2ddab2f587e12`, Git tree `6aeea25ecf95c437a79e6cb81cce2ea662b3ee6d`, identical to the tag). Both executable hashes verified; both report RELION 5.1.1 with double base precision and single CUDA-ACC precision. Benchmarking build, CUDA 13.2, RTX 2000 Ada (`sm_89`).

### Release notes

v10 reduces GPU allocation and transfer overhead and speeds up the reconstruction and reference-build stages. The changes below are on by default in their applicable CUDA paths; no feature flags are needed to enable them.

- **Reconstruction and M-step ([[I49]], [[I59]]).** GPU double-precision reconstruction and eligible device symmetrisation, solvent-mask reuse, leaner reference-volume setup, and asynchronous writes of per-iteration half maps. Parallel initial noise estimation and, when safe, overlap of the angular-accuracy estimate with the particle loop. Key opt-outs: `RELION_I49_RECON=0`, `RELION_I49_SYMM=0`, `RELION_I49_REFBUILD=0`, `RELION_I49_ASYNCWRITE=0`, `RELION_I59_ACCASYNC=0`.
- **GPU and MPI coordination ([[H7]], [[H8]], [[H10]], [[H11]]).** Cache per-thread allocations and cuFFT plans, stage selected readbacks, and keep eligible particle transforms and CTF data on the device. The two followers sharing a GPU take turns in both global and local iterations; the MPI leader sleeps between polls. Key opt-outs: `RELION_H7_S10=0`, `RELION_H7_FFTCACHE=0`, `RELION_H8_TCACHE=0`, `RELION_H10_TURNS=0`, `RELION_H11_LEADER_SLEEP=0`.
- **Fine scoring and remaining host work ([[H7]], [[H13]]).** Group supported fine-scoring jobs, compute only their required shifted images, remove redundant pixel-pass barriers, parallelise selected host loops, cache eligible preread images on device, and sum per-shell residuals there. The image-cache reservation barrier makes pool sizing account for both followers' reservations. Key opt-outs: `RELION_H7_FINE_ELIDE_BARRIERS=0`, `RELION_H13_FD3=0`, `RELION_H13_SHIFTLIST=0`, `RELION_H13_HOSTPAR=0`, `RELION_H14_IMGCACHE=0`, `RELION_H14_WDIFF=0`.

| Qualification | Result | Corrected masked FSC 0.143 / 0.5 |
|---|---|---|
| Beta-gal L3, n3/j8 | **64.2 / 64.2 s**; 9.36× vs the pinned 601.0 s baseline, **4.1 s above the 60.1 s goal** | Strict pass in both runs vs pinned baseline; Δ −0.00205 / −0.00281 Å and −0.00198 / −0.00069 Å |
| TRPV5-50K, n3/j4 | Full from-scratch refinement; quality transfer only | Strict pass vs `opt/int12` (Δ +0.00759 / −0.00824 Å) and frozen v9 (Δ +0.01005 / −0.01079 Å) |
| RIB-30K, n3/j4 | Full from-scratch refinement; quality transfer only | Strict pass vs frozen RIB reference; Δ −0.00084 / +0.00495 Å |

### Evidence and limitations

- Qualification: [[EXP-H7-FINE-DEFAULT]] · [[EXP-H7-INT13-TRPV5]] · [[EXP-H7-INT13-RIB]]. Release preflight reran the L5, G3 and RE2 L2 parity screen (`testbed/runs/REL-V10-l2`) and re-scored the retained L3 FSC outputs.
- The fine-barrier default was wall-neutral against the two same-session `opt/int12` controls (63.9 / 64.0 s). There is no new matched v9 wall comparison, and the two larger fixtures were qualified for quality, not speed. The 9.36× figure is relative to the pinned historical baseline, not a per-component or universal speedup.
- [[H7]] and [[I49]] are closed for the delivered work. Not shipped: the I49 host Fourier-buffer retention pilot ([[EXP-I49-WARM-REF]]), further particle-pipeline redesigns that did not qualify, or [[C1]] legacy GPU work. [[H15]] remains open: the intermittent CUDA/NVTX profiling teardown crash is not claimed fixed. No compatibility claim beyond the tested Ada configuration.

---

## v9 — relion-opt-v9

- **Tag:** `relion-opt-v9`, annotated (2026-12-04), on `opt/int5` @ `3aa22d60` (v8 + `wp/A9-ccgemm`), descends from v8.
- **Build receipt:** `testbed/builds/A9` (`source.sha` = the tagged commit, `executables.sha256`); the qualified build is the tagged commit.

### Release notes

relion-opt v9 is round 2 of the 10× plan ([[02-Roadmap]]): one change, on by default with an opt-out.

- **Batched cross-correlation first iteration ([[A9]]).** With `--firstiter_cc`, iteration 1 used to bypass the batched global search and run the untiled CC kernel (one block per orientation × translation). It now goes through the [[A2]] batched GEMMs with a CC epilogue (the two CC sums are exactly the GEMMs' cross and reference-norm terms), in FP32 with no rescoring. TF32 stays off for this iteration: it was not the cause of the slow first iteration, and a hard argmax would make it change poses. Opt-out: `RELION_A9_CC_BATCH=0`.

| test | reference | v9 | FSC gate |
|---|---|---|---|
| TRPV5-50K full run (one session each) | v7 `bp8-50k-r1` 1702 s (it1 177.0 s); v6 1981.8 s | **1514.6 s** (it1 34.7 s; same 19 + 1 iterations; final iteration 209.7 s) | corrected masked 0.143 / 0.5 = 3.627 / 4.211 Å; vs v7 r1 Δ −0.007 / −0.0002 Å, vs v7 r2 Δ −0.014 / +0.002 Å, vs v6 Δ −0.012 / +0.005 Å: pass, strict pass |
| beta-gal L3 (2 + 2 balanced runs, one session) | v8 130.3 / 129.6 s | 125.5 / 125.8 s (−3.3%; it1 6.2 → 3.8 s) | vs session v8 and pinned v1: pass, strict pass |
| TRPV5 iteration 1 (from scratch, 2 + 2) | v8 162.9 / 162.1 s | 34.2 / 36.1 s | 49,988 / 49,988 identical poses |

### Evidence and limitations

- [[EXP-A9-CCGEMM]] (L2 parity, TRPV5 iteration 1, BG L3 qualification); TRPV5 full run `testbed/runs/EMPIAR-10256/int5-50k-r1` (scored with `tools/fsc_metrics.py --gate`).
- The TRPV5 full-run gain over v7 also contains v8's changes (H8, I38-S1), which had no full TRPV5 run of their own; it2–it19 changed by −1…−3% per iteration, the final iteration by −15.4 s.
- Not in v9: [[A8]] (no rescoring; rejected, [[EXP-A8-RESCORE]]).

---

## v8 — relion-opt-v8

- **Tag:** `relion-opt-v8`, annotated (2026-12-04), on `opt/int4` @ `d297a0b1` (merge of `wp/H8-alloc` @ `f04163f6` and `wp/I38-tex2` @ `28a6e482` onto v7), descends from v7.
- **Build receipt:** `testbed/builds/INT4` (`source.sha` = the tagged commit, `executables.sha256`); the qualified build is the tagged commit.

### Release notes

relion-opt v8 is round 1 of the 10× plan ([[02-Roadmap]]): two efficiency changes, both on by default with an opt-out.

- **Lazy reclaim of deferred GPU frees ([[H8]]).** The custom allocator polls the events of deferred frees only when an allocation misses the free list, instead of on every call; `cudaEventQuery` calls −69% on beta-gal L3. Opt-out: `RELION_H8_LAZY=0`.
- **Packed reference fetch ([[I38]] S1).** Every `project3Dmodel` consumer reads one float2 texel per complex reference sample instead of two scalar fetches; fine diff2 1.25× and weighted averaging 1.13× faster on the TRPV5 order-6 replay. Opt-out: `RELION_I38_TEX2=0`.

| test | v7 | v8 | FSC gate |
|---|---|---|---|
| beta-gal L3 (2 + 2 balanced runs, one session) | 137.9 / 137.6 s | 132.9 / 133.1 s (−3.4%) | vs session v7: Δ0.143 −0.004 Å, Δ0.5 −0.0001 Å; pass, strict pass (also vs pinned v1 baseline) |
| TRPV5 order-6 iteration (replay, 2 + 2) | 127.3 / 122.6 s | 116.7 / 116.9 s (−6.5%) | — |
| TRPV5 final joined iteration (replay, 1 + 1) | 239.3 s | 226.2 s (−5.5%) | — |

### Evidence and limitations

- [[EXP-X10-WP1]]; L2 parity G3/L5 at the floor (identical poses and offsets).
- TRPV5 numbers are single-iteration replays from the v6 trunk checkpoints, not full runs; no full-run FSC gate on TRPV5, RIB or HA for v8.
- Rejected this round: [[H9]] (int32 shared-hash back-projection), [[H7]] S1 (separate back-projection stream: the waits moved to the next sync).

---

## v7 — relion-opt-v7

- **Tag:** `relion-opt-v7`, annotated (2026-12-04), on `opt/int3` @ `a2456f26` (fast-forward of `wp/BP8`), descends from v6.
- **Build receipt:** `testbed/builds/BP8` (`source.sha`, `executables.sha256`; build removed after v8, rebuild from the tag). Qualified build `1ee13206`; the tagged source differs only by the optional multi-call back-projection capture (`RELION_BP8_DUMP_N`/`_STEP`, off unless set).

### Release notes

relion-opt v7 targets broad posteriors at large image sizes ([[H6]], low-SNR membrane protein, FIX-TRPV5-50K). Both changes are on by default with an opt-out.

- **Orientation-looped back-projection (BP8).** One thread per image pixel walks all significant orientations of the particle and keeps the trilinear sums of its two most recent voxel cells in registers, writing them to the 3D volumes only when a third cell displaces one. Global atomics per broad-posterior particle drop ~2.3×; summation is closer to a double-precision reference than the tiled kernel. Opt-out: `RELION_BP8=0`.
- **Fine-pass shifts once per particle (FD1).** Translated images for the fine pass are computed once per (image, translation) instead of per scoring job. Opt-out: `RELION_FD1=0`.

| test | off (v6 kernels) | v7 | FSC gate |
|---|---|---|---|
| FIX-TRPV5-50K full auto-refine | 1981.8 s (v6 run) | 1702.2 / 1706.6 s (−14%) | masked 0.143 3.639 → 3.634 / 3.641 Å; pass, strict pass |
| beta-gal L3 | 143.4 / 140.5 s | 134.1 / 132.6 s (−6%) | pass, strict pass |
| TRPV5 order-6 iteration E-step | 161.3 s | 110.3 s (−32%) | — |
| TRPV5 final iteration (box 256) | 308.9 s | 234.0 s (−24%) | — |

### Evidence and limitations

- [[EXP-H6-BP8]]; L2 parity G3/RG3/RE2/L5/RL5 clean (no pose changes). The RE2 iteration-map gap on/off (1e-4) is the v6 tiled kernel's rounding; BP8 is 5× closer to a double reference on the summed volumes.
- TRPV5 full runs: two v7 runs vs one v6 run (n = 2 for the L3 pairs); gains concentrate in local, broad-posterior iterations.
- Rejected this round (no gain): orientation-looped wavg, block-shared voxel hash (shared-memory float atomics are CAS loops on sm_89), per-thread shared voxel cache, register fine sums.

---

## v6 — relion-opt-v6

- **Tag:** `relion-opt-v6`, annotated (2026-12-03), on `opt/int3` @ `a8add8f37203e99618244e194a67cc030b443461` (tree `0d010c7f`), descends from v5.
- **Build receipt:** `testbed/builds/INTB` (`source.sha` = the tagged commit, `executables.sha256`; build removed after v8, rebuild from the tag).

### Release notes

relion-opt v6 targets large boxes and host bottlenecks found by profiling the final, full-box (360 px) iteration of the 30k ribosome ([[H4]]). All changes are on by default; each has an opt-out.

- **MPI ranks get enough CPUs (BB6).** Open MPI binds each rank to one core (two hardware threads) for small `-np`, which left `--j 4` worker threads waiting for a CPU 30–40% of the time. A rank bound to fewer CPUs than `--j` + 1 now widens its affinity to the CPUs of its cgroup and prints a `NOTE` line. This is the largest gain and affects every iteration. Opt-out: `RELION_BB6_AFFINITY=0`; explicit bindings with enough CPUs are left alone.
- **Exact culled orientation-prior search (BB1).** Local searches scanned all directions per particle (196 608 at the finest order, 21% of thread time). Blocks of 64 directions are now skipped when provably outside the prior cutoff; the selection is identical (self-check `RELION_BB1_CHECK=1`). Opt-out: `RELION_BB1_CULL=0`.
- **Per-thread caches for per-particle host sums (BB2, BB3).** The log-likelihood normaliser (identical for all particles) is cached, and direction-weight sums touch only used directions; bitwise identical. Opt-outs: `RELION_BB2_DLL_CACHE=0`, `RELION_BB3_SPARSE=0`.
- **Warp-aggregated GPU back-projection (BB7).** Lanes writing the same voxel add first and issue one atomic; only the (already nondeterministic) atomic order changes. Opt-out: `RELION_BB7_BPAGG=0`.
- **Testbed hooks (off by default):** `RELION_STAGE_TIMERS=1` sub-stage timers; `RELION_TEST_REPLAY_FINAL=1` replays the final joined iteration from the last checkpoint with `--continue`.

Measured (same binary, all five switches off vs defaults, `testbed/runs/INTB`):

| test | off | v6 | FSC gate |
|---|---|---|---|
| FIX-RIB-30K full auto-refine | 1929.7 s | 1489.9 s (−22.8%) | masked 0.143 3.7797 → 3.7731 Å, 0.5 4.8076 → 4.8045 Å; pass, strict pass |
| beta-gal L3 | 161.7 / 167.0 s | 137.8 / 138.9 s (−16%) | pass, strict pass |
| RIB final iteration (box 360) | 152.6 / 152.2 s | 110.0 / 109.0 s (−28%) | — |

### Evidence and limitations

- [[H4]]; L2 parity G3/RG3/RE2/L5 pass at floor, RL5 flagged identically in its off/off floor.
- The off arm is the v6 binary with its switches off (equivalent to v5 code paths), not the v5 binary.
- `--pad 2` at box 360 does not fit an 8 GB GPU with two follower ranks (≈1.5 GB padded reference + ≈2.3 GB back-projection arrays per rank); not addressed in v6.
- Rejected during this round (no wall gain): pinned staging of pageable copies, pixel-tiled fine diff2.

---

## v5 — relion-opt-v5

- **Tag:** `relion-opt-v5`, annotated (2026-12-03), on `opt/int3` @ `717ec45879dc5ba616a57578d2a80a8b5420471f` (tree `532b2829`), descends from v4.
- **Build receipt:** `testbed/runs/INTA/campaign.out` (`BUILD_OK 717ec458`); the `builds/INTA` binaries were removed after v6 superseded them (rebuildable from the tag).

### Release notes

relion-opt v5 speeds up the global (coarse) search, which dominates early auto-refine iterations. All on by default with opt-outs; results stay within the project's quality limits.

- **Coarse kernel texture pipelining ([[A3-SINGLE]] slice 1).** Bitwise identical; coarse kernel −16.5%.
- **Batched global coarse scoring ([[A2]]).** Eight particles' coarse scores are computed as one SGEMM against shared projections (`RELION_A2_BATCH=8`, `0` disables), with exact zero-column compaction (`RELION_A2_KCOMPACT=0`), a per-worker orientation-prior cache (`RELION_A2_PRIOR_CACHE=0`) and faster coarse-weight kernels (`RELION_A2_WKERN=0`). RIB-30K −25% for the batched driver ([[EXP-A2-S1]]).
- **Shape-tuned cuBLASLt GEMMs ([[A7]]).** Only kernels with output bitwise identical to the default GEMM are adopted. Opt-out `RELION_A7_LT=0`.
- **TF32 tensor cores with exact rescoring ([[A0]] slice 1).** The GEMM cross term runs in TF32; every score that can lie within 30 of the minimum is recomputed in FP32 using a rigorous error bound, so all entries carrying more than e^-30 of the peak weight are exact. A speed policy falls back to FP32 for broad posteriors. Opt-out `RELION_A0_TF32=0`.
- **Opt-in only:** high-priority image-prep stream ([[I56]], `RELION_PREP_PRIORITY=1`); [[D2]] signal gate (`RELION_D2_SIGNAL_GATE=1`, default off after a RIB transfer loss).

Measured: L2 global E-step −36% (G3) / −22% (RG3) for the final A2/A7/A0 step; integration run (`testbed/runs/INTA`, same binary vs those opt-outs) beta-gal L3 −1.1%, RIB-30K −0.5% wall, FSC gates pass. Full runs in that session were host-bound at HEALPix order 2, which v6 later traced to MPI CPU binding.

### Evidence and limitations

- [[A3-SINGLE]] · [[A2]] · [[EXP-A2-S1]] · [[A7]] · [[A0]] · [[EXP-A3-S1]].
- No single v4 → v5 timing pair was run; components were qualified as they landed, each against the then-current head.

---

## v4 — relion-opt-v4

- **Tag:** `relion-opt-v4`, annotated (2026-11-25). At the user's direction, v3 carries the compiler fixes and v4 the runtime features.
- **Commit:** `b9a7673b33dd2c8fbbcfc2e0baf88d4653d0c178` (`rel/v4`). It is a merge of `rel/v3` whose tree is **byte-identical** to the qualified `d90621db` (tree `6e5b0598`). Lineage: v2 → v3 → v4. `opt/int3` descends from it.
- **Build receipt:** `testbed/runs/DEF1/build` (source `d90621db`, same tree).

### Release notes

relion-opt v4 adds runtime improvements on top of v3. Measured on beta-gal L3: about 186 s → 166 s.

- **Fewer GPU→CPU round trips per particle ([[Q5b]] slices 1–2, default on).**
  - Slice 1: each particle's coarse and fine significance scalars (sum of weights, threshold, significant weight, best orientation) are computed on the GPU and read back once per pass. Disable with `RELION_SIGFINAL=0`.
  - Slice 2: folds the minimum score into an existing readback and keeps the single-class fine-pass maximum on the GPU. Disable with `RELION_SCALAR_BATCH=0`.
  - Measured: slice 1 −3.3% (on the unoptimised build, [[EXP-Q5B-S1]]); slice 2 within spread.
- **CTF cache on by default ([[Q6]]).** Opt-out: `RELION_CTF_CACHE=0`. −2.8% on the optimised build ([[EXP-Q6-O3]]).
- **Combined defaults** (I55 default-on + Q6 + Q5b slice 2) vs the `-O3` build: −5.4%, bitwise-equivalent at L2 ([[EXP-DEF1]]).

### Evidence and limitations

- [[EXP-Q5B-S1]] · [[EXP-Q6-O3]] · [[EXP-DEF1]].
- The runtime features were qualified on development commits rather than as one v3 → v4 pair. v4's tree is identical to the `EXP-DEF1` candidate, and v3's build files are identical to it, so the difference between v3 and v4 is exactly the Q5b and Q6 code.

---

## v3 — relion-opt-v3

- **Tag:** `relion-opt-v3`, annotated (2026-11-25).
- **Commit:** `7f4a018db1bdafdab9ca10ceebf6009350329903` (`rel/v3` = `relion-opt-v2` + cherry-picks of I54 `987c84d1` and I55 `146333d3`, `d90621db`). Only `cmake/BuildTypes.cmake` and `CMakeLists.txt` differ from v2.
- **Build receipt:** `testbed/runs/RELV3/build` (plain CMake defaults; `-O3` and `-march=x86-64-v3` verified).

### Release notes

relion-opt v3 is a build-system release: no runtime behaviour changes. GPU auto-refinement is **about 20% faster than v2** on beta-gal L3 (≈233 s → ≈186 s).

- **Optimised host code in GPU builds ([[I54]]).** RELION's CMake build passed no optimisation level to nvcc for host code, so the CPU side of the GPU expectation step was compiled unoptimised in every build type, including Release. It is now compiled with `-O3` (`-O2` for RelWithDebInfo). Upstream RELION has the same defect.
- **CPU tuning for modern x86 ([[I55]], default on).** Host code is compiled for `x86-64-v3` (AVX2/FMA: Intel Haswell / AMD Zen or newer), with floating-point contraction off, so results match the portable build. Use `-DRELION_NATIVE_ARCH=OFF` for older CPUs, or `-DRELION_NATIVE_ARCH_VALUE=native` for a single machine type.
- **Build recipe:** do not pass `-DRELION_NVCC_FLAGS_BENCHMARKING`; the CMake default carries `-O3` ([[05-Test-Environment]]).

### Evidence

[[EXP-REL-V3]]: exact L2 parity vs v2. L3 **−19.67% median** (3 pairs, −19.6 to −21.3%); strict FSC pass. Component evidence: [[EXP-I54]] (−21.4%), [[EXP-I55]] (−1.8%).

---

## v2 — relion-opt-v2

- **Tag:** `relion-opt-v2`, annotated (2026-11-25), at the user's direction ("release Q6").
- **Commit:** `c1424c86df508d99f4d008b0228553b6aa442331` (branch `opt/int3`, based on v1 `ac37b9d8`).
- **Build receipt:** `testbed/runs/I52/build` (`builds/I52`, Benchmarking, CUDA 13.2, sm_89). Its source `bc7668ed` has a `src/` tree byte-identical to the tag.

### Release notes

relion-opt v2 adds two improvements to GPU auto-refinement on top of v1, without changing results beyond the project's quality limits.

- **Faster accuracy estimation (default on, [[I27]]).** In the final angular-accuracy estimate, RELION re-projected the reference for each probe; v2 reuses the nominal projection where that is exactly equivalent. Scope: one image per particle, 2D data with a 3D reference, follower rank 1. Measured on beta-gal L3: **−1.8% wall time** (3 alternating pairs vs the opt-out). Disable with `RELION_T1_ACCURACY_REUSE=0`.
- **CTF coefficient cache (opt-in, Q6: [[I40]] + [[I52]]).** Set `RELION_CTF_CACHE=1`. Each follower keeps the ordinary 2D CTF arrays it has already computed and reuses them when particle, optics, defocus and Fourier grid match exactly. The cache returns byte-identical coefficients (verified by recompute on every hit). It is bounded to 512 MiB per follower, and entries from older iterations are evicted first. Measured on beta-gal L3: **−4.5% wall time** (3 pairs; about 227 s instead of 236 s). On the 30k ribosome it engages fully (98.8% hits), but its single timed pair showed no wall-time gain because the two runs took different refinement schedules (30 vs 28 iterations), so it stays opt-in.

Quality: every scored run passes the corrected masked FSC limits (0.10 Å at 0.143 and 0.5) against its matched control and the pinned references.

Known limitations:
- No same-day v1 vs v2 timing was run; the v1 headline (234.3 s) was a single historical measurement.
- `--j 8` instead of `--j 4` is not faster on this workstation ([[EXP-J8]]).
- The cache does not cover padded, premultiplied, tomographic or multi-image data; those always use the uncached path.

### Evidence

| Change | Evidence |
|---|---|
| [[I27]] default-on reuse | [[EXP-INT3]] (3 pairs, −1.6/−1.8/−2.2%, gates pass) |
| [[I40]] bounded CTF cache (opt-in) | [[EXP-INT3]] (cache-on run passes gates), [[EXP-Q6-PARITY]] (byte parity), [[EXP-Q6-BG]] |
| [[I52]] generation eviction, 512 MiB cap | [[EXP-I52]] (beta-gal −4.52% median, 3 pairs; ribosome engaged, one pair, schedule divergence) |

---

## v1 — relion-opt-v1

- **Tag:** `relion-opt-v1`, an immutable annotated tag (2026-11-22).
- **Commit:** `ac37b9d83430d4f4ade8265adea1c06aa3f90c16` (branch `opt/int2`).
- **Reference source:** `opt/base` at `7fcce36385c9ea72f24cb2c102fad37190b2ffa2`; upstream is RELION `afdd8167` (5.1.1).
- **Build:** `testbed/builds/INT2-bench` (Benchmarking, CUDA 13.2, sm_89). Historical exact build receipts are incomplete ([[EXP-V1-CODE]]).

### Release notes

relion-opt v1 speeds up GPU (CUDA) 3D auto-refinement in RELION 5.1.1 **without changing scientific settings or results**. On the beta-galactosidase L3 benchmark (4,501 particles, 2 MPI followers × 4 threads, one RTX 2000 Ada GPU, unchanged flags), a full auto-refine takes about **234 s instead of about 601 s (~2.57× faster)**. Final resolution is unchanged: corrected masked FSC 3.0099 Å at 0.143 and 3.4939 Å at 0.5, within the project's 0.10 Å limit. No new command-line options are required; the improvements are on by default in the CUDA path.

What changed:
- **Faster coarse GPU scoring ([[K1]]):** a register-tiled kernel replaces the original coarse difference kernel. This was the largest GPU cost.
- **Faster back-projection and weighted averaging ([[K2]]):** better GPU launch utilisation, from 659 → 29 µs (backprojection) and 338 → 7.7 µs (wavg) per particle in the measured case.
- **Fewer GPU synchronisations and copies ([[Q5]]):** 63 → 17 synchronisations per particle in the measured scope.
- **Event recycling ([[Q0]]):** CUDA events are pooled instead of created and destroyed per allocation, which removes driver lock waits.
- **Faster local-search prior selection ([[H2]]):** allocation-heavy host code is replaced; E-step −27% in the local-search regime.
- **Parallel angular-error setup ([[H1]]):** this serial host step now runs on OpenMP threads, deterministically.

Notes and limitations:
- The isolated gains above don't add up to the headline; only the integrated 234 s measurement is the release claim.
- The tag annotation's "4.39×, 137 s" figure used extra flags, MPS and more MPI ranks ([[EXP-V1-SETUP]]). It is a setup result, not a code-only speedup, and is not claimed.
- Schedule experiments that are present in the tree are not accepted defaults. For example, [[D1]] subset warm-start is not enabled by default.
- Not in v1: [[I14]]/[[I16]] (descendant candidate), the [[I40]]/[[I52]] CTF cache, and [[I27]] accuracy reuse.

### Evidence

| Accepted change | Limitation / effect as reported | Evidence |
|---|---|---|
| [[Q0]] | Driver waits around per-allocation events; event recycling. Historical L5 isolated E-step −13% at j8, not integrated n3/j4 attribution. | [[EXP-V1-ISOLATED]] |
| [[Q5]] | Excess waits and copies; 63 → 17 syncs/particle in recorded scope, not a wall estimate. | [[EXP-V1-ISOLATED]] |
| [[H1]] | Serial angle-error setup; deterministic OpenMP path; no separate wall credit. | [[EXP-V1-ISOLATED]] |
| [[H2]] | Allocation-heavy local prior selection; L5 E-step −27% in the measured regime. | [[EXP-V1-ISOLATED]] |
| [[K1]] | Coarse CUDA scoring; isolated G3/L5 kernel and E-step gains do not add to the headline. | [[EXP-V1-ISOLATED]] |
| [[K2]] | Poor backprojection/wavg launch utilization; L5 E-step −13.8%; backprojection 659 → 29 µs and wavg 338 → 7.7 µs per particle in the reported fixture. | [[EXP-V1-ISOLATED]] |

Headline measurement: pinned L3 control 601.2 / 603.4 s versus one integrated 234.3 s run ([[EXP-V1-CODE]]).
