---
type: issue
id: POL-M10
title: Low-memory CPU polishing built on NEON's movie-reader refinements
area: cpu-polishing
state: closed
decision: accept
milestone: now
priority: 1
owner: architect
parent: null
discovered_in: null
blocked_by: []
work_packages: []
test_environment: "[[05-Test-Environment]]"
test_ids: []
fixture_id: FIX-POL-CPU-922371
base_sha: 4bdf6c09b10e0c44f9c938bf3ec8f4eae49eefc9
---

# POL-M10 — Low-memory CPU polishing on top of NEON's refinements

Consolidated proposal for the CPU polishing path. The implementation exists as an **unreleased preview** (`64f92fac`, branch `pol/neon-cpu-v20-preview`); it has local exactness evidence only and no cluster qualification. History and raw records stay in [[POL-M09]] (reader, staging) and [[POL-M05]] (A/B1); this note is the single current description of the design.

## Rationale

- **Constraint.** Production polishing (600 px box, 64 GB nodes) runs under a Slurm step cap of 60000 MiB (≈58.59 GiB). One rank uses roughly 30 GiB at one micrograph worker, of which ≈26 GiB is the double-precision projector pair (600 px, pad 2; [[I100]]). Kills and memory pressure are recorded in [[POL-M05]]. Memory, not CPU, decides how much concurrency a node can run.
- **Donor.** NEON `neon-a` `1b25dc428f1f1b8bcf823c8bc410cfc4c03b2a22` ([[NEON-Polishing-Transfer]]) speeds polishing in two ways. (a) Reading and decoding: one-open movie session, TIFF IFD index, parallel strip decode, per-movie metadata reuse. (b) Keeping raw movie bytes in RAM: whole-movie payload cache, one-ahead asynchronous prefetch, `MemAvailable` batch sizing. Group (b) is unsafe here. `MemAvailable` is host-wide, not the step limit. The per-rank budget is not divided by ranks on the polishing call path. The prefetchers never receive a RAM cap. The donor itself switches (b) off under `--sbs`. NEON also builds projectors on every rank, which our v19 already avoids.
- **Proposal.** Keep group (a). Replace each group (b) mechanism with a bounded or disk-backed equivalent. Keep v19's node-shared projectors. Make the memory-raising options (A) and memory-saving options (B1) independent and opt-in.
- **Hypotheses, not measured.** (1) On the cluster, scratch staging saves the time ranks currently spend reading movies from shared storage. (2) The one-open session speeds per-frame loads on network storage. Neither is measurable on the local testbed, where the movies are on local NVMe.

## Designs

**Principle.** Per-rank memory = one projector pair per node (shared) + one fitting working set per active micrograph worker. No RAM term grows with prefetch depth or movie size. Prefetched data lives on node-local disk.

| Layer | NEON mechanism | Low-memory adaptation | RAM cost per rank | State, switch |
| --- | --- | --- | --- | --- |
| Fitting input | Frame-batched decode; full-movie particle data | `--sbs` stream: one corrected frame at a time into the particle × frame Fourier movie (`8cc8e01`) | One frame (8192² float = 0.25 GiB) instead of the stack (40 frames = 10 GiB). Sampled RSS 15.99 GiB (v19) → 4.11 GiB, 1 movie, 40 frames, `--j 8`, proxy reference | Stock flag `--sbs`, engaged by `8cc8e01` |
| TIFF reader | One-open session, IFD index, parallel strip decode | Same, per micrograph worker: ≤ `min(--j,16)` private handles, ≤ 1 MiB strip scratch each, no decoded-frame cache. 8-bit LZW stripped TIFF only; other layouts, EER and MRC use the v19 readers | ≤ 16 MiB plus file mappings (shared page cache) | Default on (`04f797e4`); `RELION_POLISH_TIFF_SESSION=0` = v19 reader |
| Movie metadata | Per-movie reuse | Movie STAR parse and gain-combined defect mask once per movie per worker, not per frame | One mask per worker (64 MiB at 8192²) | Default on (`61e44474`) |
| Prefetch | `AsyncMoviePrefetcher`: next movie's raw bytes in RAM | `ScratchMovieStager`: one background thread per rank copies upcoming movies to node-local disk, starting before reference setup. Look-ahead `--scratch_ahead` (2; K+1 with A) | 8 MiB copy buffer. Each copy is flushed and dropped from the page cache, so libtiff mmaps fault it in like the original | Opt-in `--scratch_dir DIR` (`a2b9eaf0`) |
| Reuse fit → recombination | RAM payload reuse (alternating `--B_parts`) | Every fitting-pass copy is kept for recombination while space allows (`--scratch_keep_gb`, −1 = no limit). A prefetch that needs room evicts kept copies, the one recombination needs last first, so prefetch never stops while kept copies exist. In recombination the stager waits for used copies to be deleted rather than evicting; a waiting reader is never stalled (reads in place). Per-rank cap: equal share of the free space per node-local rank above `--scratch_reserve_gb` (10 GiB); `--scratch_max_gb` overrides (`c297883b`) | 0 | With `--scratch_dir` |
| Projectors | `loadProjectors` on every rank | Unchanged v19: leader builds one file-backed pair, all ranks on the node map it read-only (`reference_map_mpi.h`) | One pair per node (≈25.96 GiB at 600 px, pad 2, double) | v19 behaviour |
| Correlation maps (B1, [[POL-M05]]) | — | 129×129 cropped CC patches, released before FCC. Full-map retry if a track leaves the crop | Lower fitting peak (3.88 vs 4.30 GiB locally) | Opt-in `--cc_crop_radius 64` |
| Micrograph concurrency (A, [[POL-M05]]) | — | K `std::thread` workers splitting `--j` | Adds about one working set per worker (≈4–5 GiB at 600 px, rough estimate from two observations) | Opt-in `--mg_workers K`, default 1 |
| Recombination particle work | Particle-parallel fused extraction → r2c → crop/normalise → separable phase shift → weighted sum; batch frame decode with reused buffers; buffered stack writer; optional exact-FP64 GPU pass 2 (`--gpu`) | Exact extraction fast path: crop before normalising, no window-sized placeholder per particle-frame (`64f92fac`). Proposed: reuse the decoded-frame buffer across frame loads (exact); fused separable shift only as an FSC-gated opt-in (not bitwise). GPU pass 2 not pursued (assessment below) | Less allocator traffic; no new resident memory | Default on (`64f92fac`), bitwise identical |
| Memory admission | `MemAvailable` heuristic | **Proposed, not implemented:** admit K from the step/cgroup limit minus the shared pair and measured per-worker peaks; fail closed to K=1 | — | Proposal |

**Proposed low-memory configuration (to be qualified).** One rank per node, `--j` = allocated CPUs, `--sbs`, `--scratch_dir <node-local dir>`, K=1. Add B1 to lower the fitting peak. Add A (K=2, then 4) only when the measured step charge leaves room.

**Invariants.**
- Readers get bytes identical to the original. A staged copy is used only if complete, size-matched and made from the exact `_rlnMicrographMovieName` the reader asked for; otherwise that movie is read from its original path.
- Frame order, per-particle normalization, gain/defect correction and first-frame origin are unchanged. Every layer except A is bitwise exact. A changes only the per-movie thread count, and so the reduction order in `GpMotionFit`.
- Scratch is per rank (`relion_polish_<host>_<pid>`); copies are deleted after their last use and the directory at exit. RSS does not grow.
- Errors in worker threads reach the main thread and RELION's error handler. `ZIO::makeDir` uses `mkdir(2)` (`7e70f54d`).

**Trade-offs and risks.**
- Scratch space per rank ≈ (ahead + 1 + K) × movie size, plus kept copies. A killed rank leaves its directory behind unless the scratch is job-private (`$TMPDIR` cleaned by Slurm).
- If shared storage is fast or already cached, staging gains little and adds a local write. It also drops the source's pages from the page cache.
- Copies are reused only when fitting and recombination cover the same micrographs on the same rank (default `--B_parts`). Otherwise they are staged again.
- A multiplies the per-worker memory; K=6–8 likely exceeds the cap at 600 px.

**Not ported (deliberate).** NEON's RAM payload cache, RAM prefetch and `MemAvailable` sizing (replaced above). DefectPlan, because it changes how many random numbers defect repair draws. EER/MRC sessions (staging still covers those formats because it copies bytes). Rank-grouped FCC `MPI_Reduce` ([[POL-M07]], it changes the addition order). The rest of NEON's fused recombination (separable shift, bounded writer) is a follow-up candidate (see the assessment below). GPU pass 2: assessed and not pursued.

## Work package

- **Owner:** architect. **Source:** worktree `MotionRefine-speedup/source-neon-cpu-v20`, branch `pol/neon-cpu-v20-preview` @ `64f92fac81c3527c724904a53f1bef0b3767ba27`, base `4bdf6c09`. **Scientific control:** `relion-opt-v19` `2ebac63d`. **Package:** `MotionRefine-speedup/runs/neon-cpu-v20-package/relion-neon-cpu-v20-preview-64f92fac.tar.gz`, SHA-256 `e7d29f7cdee927571c037b9a9e57a5452c7b811df58748c8bf5bd80f38ec4214` (supersedes `a2b9eaf0`, `0464680f…ced3`; outputs bitwise identical to it). Build with `-DRELION_NATIVE_ARCH_VALUE=haswell`; instructions in `CLUSTER-TEST.md`.
- **Steps.**
  1. Cluster screen, same node type and `--j`, one rank per node. Arms: v19 control; preview with `--sbs`; plus `--scratch_dir`; plus B1; then A at K=2 → 4. Record argv, SHA, phase walls, whole-job wall, `sacct` MaxRSS/MaxRSSNode/Elapsed, step memory charge, the ` + POL-M10 recombination` phase line and the ` + POL-M09 scratch (rank N)` lines. Read away from the critical path ≈ staged GiB ÷ copy rate − reader wait.
  2. Memory acceptance: the proposed configuration's step charge stays below 60000 MiB with headroom on the production job.
  3. Speed acceptance: at least two alternating repeat pairs against the v19 control at the same settings. Credit staging from its own log line as well as wall time, and separate code effects from rank-layout or scheduler effects.
  4. Science: exact layers need a cluster spot-check that tracks, FCC and `shiny.star` are identical. A needs masked-FSC 0.143 and 0.5 crossings Δ ≤ +0.10 Å against the matched `--j` control ([[POL-GATES]]).
  5. Integration per [[POL-INTEGRATION]]. Exact layers with a measured local gain and no regression become defaults with an opt-out. `--scratch_dir` stays a flag: defaulting to `$TMPDIR` needs a site guarantee that it is node-local and large enough, which is a user decision. A stays opt-in until memory admission exists.
- **Next slices (proposed, not started):** step-limit-based admission for K; EER/MRC one-open sessions; fused recombination writer if recombination is the peak.
- **Stop/reopen:** stop and bisect if any exact arm differs. Keep staging opt-in, or park it, if reader wait ≈ copy time (no overlap) or repeated pairs show no wall gain. Reopen A only with admission in place.

## Evidence and decision

**Closed 2026-12-16 — accept (shipped in [[06-Releases#v20 — relion-opt-v20|v20]]).** The consolidated low-memory design (one-open TIFF session, cached metadata and defect mask, concurrent workers, cropped CC, exact extraction, scratch staging) ships in v20 as the base of [[POL-M11]]. The cluster run of the v20 candidate `9cbd788c` completed; the user reported a 40× fitting speed-up.

- **Commits** (all on `pol/neon-cpu-v20-preview`): `2d5c6491dda89ed5d7987ff5f2b59bf9db7eaf03` (A/B1 default off, version suffix `-relion-opt-v20-cpu-neon-preview`), `ec42a03906c7515a0f8cab5acb49c4e46125a143`, `04f797e4fd6da7a58c23af1f45bdb5edad3e2a39` (one-open TIFF session), `61e44474313a70218eb505a9e156b2639de37c38` (metadata/mask reuse), `7e70f54df79299a108fd3cd36d5823143cb5ad78` (worker abort fix), `a2b9eaf051b100e5355388872e20d3411680195e` (scratch staging), `c297883b69664f4abc0ad70571556f37f9fde9c5` (keep-as-space-allows retention, on-demand eviction, per-rank share, recombination phase report), `64f92fac81c3527c724904a53f1bef0b3767ba27` (exact extraction fast path).
- **Exactness, local** (two 8192²×40 LZW TIFF movies, 256³ proxy reference, `--sbs`):
  - Bitwise against references: 4- and 40-frame tracks and FCC against the v19 receipts for every arm; full L-BFGS repeats deterministic; B1 bitwise exact at `--j 8` and `--j 4`; A at `--j 8` (2×4) identical to the default at `--j 4`; `--combine_frames` outputs identical to the `4bdf6c09` control.
  - Scratch: outputs identical with and without staging, including no-keep, no-space fallback and 2 MPI ranks. Original-movie opens for fit + recombination fell from 32 to 2.
  - Tests: `tests/test_neon_cpu_policy.py`, and `tests/test_scratch_stager.py` (ThreadSanitizer stress test, 7 scenarios × 40 repeats).
- **Memory, local:**
  - `--sbs`: 15.99 → 4.11 GiB sampled RSS (v19 vs `8cc8e01`, one movie, 40 frames).
  - Full fit: default 4.26–4.30 GiB, A+B1 5.30–5.45 GiB, B1 alone 3.88 GiB.
  - Scratch staging adds no RSS: RssFile 0.497 GiB with and without it, after the page-cache-drop fix (0.50 → 1.32 GiB before the fix).
- **Speed, local screens only, single pairs:**
  - Reader session vs v19 reader: no measurable difference on local NVMe.
  - A+B1 full fit 22.8/23.7 s vs default 30.6/38.8 s.
  - Staging under a modelled 100 MB/s shared filesystem: the read was fully hidden (reader wait 0.00 s), saving 3.6–6.4 s per pair. At 250 MB/s the effect was within noise.
  - None of these is a cluster claim.
- **Receipts and scripts:** `MotionRefine-speedup/runs/neon-cpu-v20/` (`run_verify.py`, `run_fullfit*.py`, `run_recombine.py`, `run_scratch.py`, `run_scratch_model.py`, `run_rss_split.py`, `folio_probe.py`, `fullfit-summary.json`, `model{100,250}-summary.json`, `f40-rss-split.json`); v19/`--sbs` memory pair in `MotionRefine-speedup/runs/pol-m05-two-movie/`.
- **Scratch retention under limited space (`c297883b`).** `run_scratch.py` passes all arms again, plus room for one movie per rank (`--scratch_max_gb 0.35`): fit + recombination bitwise equal to the `4bdf6c09` control, 4 of 4 reads served from scratch (kept 2, evicted 2, deferred 2, peak 0.23 of 0.35 GiB). With 2 ranks the default per-rank cap halves (202.87 vs 405.76 GiB). `tests/test_scratch_stager.py` adds: under a 5.5-movie cap the copies needed first survive and the next pass re-stages exactly the evicted ones; tight space with two readers never stalls; the default cap is the per-rank share (ThreadSanitizer, 40 repeats, pass).

### Assessment: NEON frame recombination, CPU and GPU (2026-12-15)

**Question (user):** does it pay off to bring NEON's frame-recombination strategy, believed to use the GPU? **Answer:** NEON's default recombination is a **CPU** path; GPU (exact FP64 "pass 2") runs only with `--gpu`. The CPU strategy pays off. Most of its advantage over our code came from one inefficiency in our extraction, now fixed exactly (`64f92fac`). The GPU pass is not worth porting.

- **Method.** Donor `1b25dc42` built CPU-only locally (same `-march=x86-64-v3 -ffp-contract=off`). Random123 headers were replaced by a local Philox stand-in because the container has no network; only `RandomStream` uses them, not polishing. Recombination phase timers were added to the donor (`runs/recomb-assess/donor-neontiming.patch`) and to our build (` + POL-M10 recombination` line). Same fixture as all POL-M10 screens (2 × 8192² × 40-frame LZW TIFF, 94 particles, `--window 1600`), `--j 8`, `--max_iters 1`, `--combine_frames`, laptop host (Core Ultra 7 165H; other sessions share it, load ≈ 3–4). Harness `runs/recomb-assess/run_recomb_ab.py`; receipts `ab*.json`/`ab*.log` there.
- **Default output (256 px).** Recombination wall, ours `c297883b` vs NEON:
  - With `--sbs`: 78.1 and 58.5 s vs 26.7 and 28.3 s.
  - Without `--sbs`: 94.2 and 89.7 s vs 22.9 and 22.1 s.
  - Our split: extract/FFT 50.4–66.1 s, decode 7.6–26.0 s, shift/sum ≈ 0.5 s.
  - NEON stacks equal ours (one movie bitwise, the other max abs diff 7.1e-15).
- **Production geometry (`--window 1600 --scale 800`, `--sbs`).**

  | Build | Recombination | Decode | Extract/FFT (ours) or particle loop (NEON) | Shift/sum | Fitting |
  | --- | --- | --- | --- | --- | --- |
  | Ours `c297883b` (1 run) | 65.3 s | 7.2 s | 52.8 s | 3.5 s | 29.4 s |
  | Ours `64f92fac` (3 runs) | 48.0 / 52.7 / 43.1 s | 18.9 / 22.8 / 14.7 s | 22.9 / 23.1 / 23.0 s | 3.4–3.6 s | 25.6 / 25.8 / 23.5 s |
  | NEON CPU (3 runs) | 28.1 / 27.5 / 27.4 s | 8.1–8.5 s | 18.7–19.1 s | (in the loop) | 10.5–11.0 s |

  - `64f92fac` stacks are bitwise equal to `c297883b`. NEON's differ by relative RMS 8.5e-14 and 5.4e-12 (max abs 3e-8): its fused separable phase shift is not bitwise.
  - Peak RSS: ours 3.98–4.25 GiB, NEON 4.45 GiB with `--sbs`, 5.43 GiB without.
- **Cause found.** `SpaExtraction::extractMovieStackFS` allocated, zeroed and discarded a full window-sized complex image for every particle-frame. At 1600 px that is 41 MB, above glibc's mmap threshold, so every particle-frame paid an mmap, page faults, a memset and an munmap. It then normalised all 1600×801 coefficients and copied them before cropping. Fix `64f92fac` crops first and normalises only the kept coefficients with the same `/= size`. Bitwise identical; `run_verify.py` (4/40-frame fit) and `run_recombine.py` (vs `4bdf6c09`) pass. Extract/FFT 52.8 → 23 s. It also speeds `--sbs` fitting loads (29.4 → 23.5–25.8 s).
- **Remaining CPU gap to NEON** (production geometry, `--sbs`):
  - Decode: ours 14.7–22.8 s in the fix runs, 7.2 s in the baseline run, noisy on this host; NEON 8.1–8.5 s, stable. Hypothesis, not measured: `readDense` allocates a fresh 256 MB frame (8192² float) per frame load, and NEON reuses its batch buffers. Candidate exact slice: reuse the frame buffer.
  - Particle work: ours 23 s extract/FFT + 3.4 s shift/sum vs NEON's 18.8 s loop. The separable shift is not bitwise; keep it as an FSC-gated opt-in if ported.
  - Fitting: NEON 10.5–11.0 s vs ours 23.5–25.8 s. This is a separate gap, plausibly from NEON's `GpMotionFit` and `prepAlignment` changes (not measured); worth its own assessment.
- **GPU pass 2 (NEON `--gpu`, `frame_recombiner.cpp:800–948`, `cuda_motion_refine.cu:1891–2176`), source analysis, no GPU run.**
  - The CPU still decodes every frame and extracts every window as float into one pinned buffer: 1600² × 4 B = 10.24 MB per particle-frame, 38.5 GB for this 2-movie fixture.
  - The batch comes from a ≤ 1.5 GiB scratch budget at about 64 MB per particle, so 4 particles at window 1600 / output 800. Each batch ends in `cudaStreamSynchronize`, so CPU extraction, PCIe and GPU work do not overlap.
  - Only the particle loop moves (≈ 68% of NEON's CPU recombination here); decode (≈ 30%) stays on the CPU. PCIe 3 at ≈ 12 GB/s costs ≥ 3.2 s of uploads for this fixture, against an 18.8 s CPU loop on 8 laptop threads. A 20-core cluster node shortens the CPU loop proportionally.
  - Expected: well under 2× on recombination and far below the 2× whole-job GPU admission rule ([[POL-M09]] Designs §0). It would also need an FP64 GPU queue and a CUDA build on the cluster's old toolchain. **Decision: do not port GPU pass 2.**
- **Decision on recombination.** Keep the exact extraction fix (default, no switch needed; bitwise). Next exact slice: frame-buffer reuse in the decode. Port the fused separable shift only as an FSC-gated opt-in, if the ` + POL-M10 recombination` line shows shift/sum matters on production data. Package `relion-neon-cpu-v20-preview-64f92fac.tar.gz` (SHA-256 `e7d29f7c…4214`) carries both `c297883b` and `64f92fac`; its clean-archive haswell build was verified.
- **Decision: pending.** Implemented as a preview with local exactness established. No cluster memory, speed or FSC measurement yet. Not tagged or released.
