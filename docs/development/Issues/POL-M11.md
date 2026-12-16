---
type: issue
id: POL-M11
title: 1000 movies per hour in polishing motion fitting on one R430 node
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
fixture_id: FIX-POL-M11-REAL4
base_sha: 64f92fac81c3527c724904a53f1bef0b3767ba27
---

# POL-M11 — 1000 movies/hour motion fitting on one node

## Rationale

**Request (user, 2026-12-16):** optimise Bayesian polishing for maximum performance on the cluster; goal **1000 movies per hour in the motion-fitting step on one compute node**; all tests local. Node: Dell PowerEdge R430, 2× Xeon E5-2660 v3 (2×10 cores, 40 threads, AVX2, no AVX-512), 62 GB RAM, local HDD, network storage 1.1 GB/s read. Data: 8192²×40 LZW TIFF (230 MB), box 1600 movie px → 600 px at 1.065 Å/px.

Target = **3.6 s per movie of node throughput** (≈72 core-s per movie on 20 cores). I/O is not the limit: 1000 × 230 MB/h = 64 MB/s.

**Baseline (`64f92fac` = v20 preview, `--sbs`, `--j 16`, laptop container, [[FIX-POL-M11-REAL4]]):** 28.1 s/movie in the fit loop (4 movies, 133 particles). Phases (s/movie): load 22.9 (TIFF decode + gain/defects 8.6, window extraction + FFT 13.2), CC 2.6, FCC 0.9, whitening 0.8, L-BFGS 0.4 (≈840 evaluations/movie), predictions 0.1. With `--mg_workers 4 --cc_crop_radius 64`: 17.0 s/movie, still load-bound. Stock `--j 1`: 59.7 s/movie.

Causes found in code: per-frame 256 MB float frame and double gain/defect passes, per-frame re-planning and re-allocation of 1600² FFT buffers, particle-only parallelism per frame (33 particles on 16 threads), serial `powerSpectrum`, CC parallel over 40 frames per particle with a 2.9 MB copy per map, FCC parallel over particles with one `sincos` per pixel, a process-wide `omp critical` around every L-BFGS run, and double-precision 1600² 2D FFTs whose 40 MB working set thrashes the caches (12 threads reach only 4.2× of one).

## Designs

Two paths on branch `pol/m11-throughput` (worktree `m11/src`), selected per movie; everything else unchanged.

1. **Exact path** (`RELION_M11_EXACT=1`): fused frame-batched loader (strip-parallel decode + gain + defects into reused frame buffers, all particle×frame extractions in one dynamic loop with persistent per-thread FFTW plans) and thread-count-invariant kernels (`powerSpectrum` per radial bin, CC and whitening over all particle×frame pairs, FCC per frame, `GpMotionFit` sums in single-thread order). **Bitwise identical to stock `--j 1`** at any `--j` (16/16 track/FCC files) when the stock `rand()` sequence is used (`RELION_M11_STOCK_RNG=1`).
2. **Fast path** (default for 8-bit LZW TIFF, standard fit): single-precision output-pruned extraction FFT (rows r2c, keep 301 columns, 301 column FFTs), observations kept un-normalised in float with normalisation and whitening folded into per-(particle, radius) factors from partial sums taken during extraction, single-precision CC transforming only the rows of a 129² window around each initial track (stock full-map retry on boundary hit), separable FCC phase factors. Fixed-order sums: results independent of `--j` and worker layout.

Defect repair: by default a per-movie counter-based generator replaces the unordered `rand()` calls (deterministic; stock is not at `--j` > 1).

Opt-outs: `RELION_M11_LOADER=0` (stock loader and kernels), `RELION_M11_EXACT=1` (exact path).

## Work package

Owner: architect. Branch `pol/m11-throughput` from `64f92fac`; builds `m11/builds/<name>` (`build.sh`), receipts `m11/runs/`. Steps: (1) exact restructure + bitwise gate — done; (2) fast numerics + deviation gate vs stock's own thread-order spread — done; (3) per-movie overheads (shared gain, float-gain decode, setup), frame-batch memory cap, load-failure fallback — done; (4) replicated-movie throughput + determinism matrix + node projection — done locally ([[EXP-POL-M11-FIT]]); (5) package + cluster instructions — done (`m11/package/`); (6) cluster throughput test on the R430 + masked-FSC gate — **open (user)**.

Acceptance: tracks/FCC exact (exact path) or within 1e-3 of stock's own `--j` spread (fast path); peak memory with the shared projectors below the 60000 MiB step cap; projected node throughput ≥ 1000 movies/h at the dataset's 22.9 particles/movie.

## Evidence and decision

**Closed 2026-12-16 — accept (shipped in [[06-Releases#v20 — relion-opt-v20|v20]]).** The user ran the cluster-test candidate `9cbd788c`, which is code-identical to the v20 tag, on the R430 nodes and reported a **40× speed-up of the motion-fitting step**. The baseline arm, logs and throughput lines were not supplied, so the 40× is recorded as user-reported. The 1000 movies/h target is therefore met by the user's report. Local evidence: [[EXP-POL-M11-FIT]], [[EXP-POL-M11-REVIEW]], [[EXP-POL-M11-PLACEMENT]]. No masked-FSC result was supplied; it stays listed as a v20 limit.

- Exact path (`5754748e`, `--j 14`): bitwise = stock `--j 1`; 10.4 s/movie.
- Fast path (`5d8d14a8`, `--j 14`, stock RNG): **4.33 s/movie** (6.5× vs baseline), peak RSS 8.4 vs 15.4 GiB. Phases: decode 0.98, extraction 1.80, CC 0.18, FCC 0.24, L-BFGS 0.28, predictions 0.09, whitening 0.03, other load ≈0.7. Max |Δtrack| vs stock `--j 1` **3.8e-5 Å**, ΔFCC 2.7e-7 relative — 500× below stock's own `--j 14` vs `--j 1` spread (1.9e-2 Å).
- **Final candidate `f16395c5`** ([[EXP-POL-M11-FIT]]): fit loop 3.47 s/movie at `--j 14` (stock 27.69 at j14, 59.70 at j1); 2.73–2.84 s/movie with `--mg_workers 4` on 22 CPUs. Bitwise invariant across `--j` 1–22, workers 1–4, MPI 1–2 ranks, `--sbs`, frame batch, `-march=haswell` and the clean non-Git archive build. The exact path is still bitwise = stock `--j 1`. Recombination is unchanged; a missing or truncated movie is skipped exactly as in stock.
- **Node projection (not measured):** E-core ≈22 core-s/movie at the dataset's 22.9 particles; E5-2660 v3 assumed 1.0–1.5× slower; 20 cores at 60–85 % efficiency → **1300–2800 movies/h** (target 1000). Memory at production `--pad 2`: projectors 25.96 GiB + ≈2.5 GiB + ≤4 GiB/worker (max 50 particles/movie) → recommended `--j 40 --mg_workers 4` ≲ 45 GiB, below the 58.59 GiB cap.
- **Cluster-test package (not a release):** `MotionRefine-speedup/m11/package/relion-pol-m11-f16395c5.tar.gz` + `.sha256`, patch vs `64f92fac`, `CLUSTER-TEST.md` (haswell build, run recipe, markers, throughput test). Not built with GCC 7.4; not run on R430.
- **Code review + fixes (2026-12-16):** a deep-route review of `64f92fac..f16395c5` found 8 high, 3 medium and 1 low defects: upsampling over-read, gain-retry poisoning, packed 4-bit TIFF, optics group 0, FCC destination bound, staging-dependent defect seed, fallback not reaching the stock reader, stock RNG with workers, mask cache key, retry memory, OpenMP exceptions, heap timers. Also a race in the obs-model cache.
  - All fixed in **`b63699b6`** ([[EXP-POL-M11-REVIEW]]): bitwise-neutral on all standard arms.
  - Two defects reproduced on the old build and fixed: staged vs unstaged results differed by 1.0e-2 Å, and a movie with a missing gain was fitted instead of skipped.
  - The package was reissued as `relion-pol-m11-b63699b6`; `f16395c5` is superseded.
- **Re-review of `b63699b6` (deep route, read-only):** the earlier fixes hold.
  - **Open defects:** (1) the zero-power guard is incomplete: invalid particles still enter CC/FCC arithmetic (a NaN observation × 0 is still NaN) and add prediction power to `weight1`; (2) the full-CC retry lock is released before the full maps are freed; (3) prediction OpenMP loops (`reference_map.cpp`) and `CCPlans::ensure` are not exception- or transaction-safe; (4) docs must separate the stock-equivalence contract (exact + stock RNG, one process) from the layout-invariance contract.
  - **Ranked opportunities:** NUMA placement (2 workers per socket, bound OpenMP teams); a tiled crop/transpose in extraction and CC (est. 5–10 % of extraction); fusing gain conversion into the row-FFT input on defect-free movies (removes 10 GiB/movie of float frame writes); FCC tabulation (`invDiv/cP`, `weight1` once per particle); prequalified FFTW wisdom (≤ 1.3 s/movie single-thread, changes fast-path bits); strip culling (small for dispersed particles). A custom two-axis pruned FFT is deferred (high risk). Memory must be budgeted by each worker's high-water mark (2.69 GiB at 50 particles), not by the mean.
- **Re-review defects fixed + placement (`9cbd788c`, [[EXP-POL-M11-PLACEMENT]]):**
  - **Fixes:** complete zero-power exclusion; full CC maps freed under the retry lock; prediction-loop exceptions captured; CC plans created both-or-neither; non-finite guard in `GpMotionFit`, which fixes an exact-path segfault reproduced with ASan; the two contracts (stock equivalence vs layout invariance) documented separately.
  - **Placement:** `--mg_bind auto` binds each movie worker to one socket on homogeneous multi-socket nodes only. Per-core binding measured −6 % on one homogeneous socket and −18 to −32 % on a hybrid CPU, so it is opt-in (`cores`).
  - **Verification:** all standard arms bitwise unchanged.
  - **Package:** reissued as `relion-pol-m11-9cbd788c` with `polish_fit_r430.sbatch`.
- Decision pending: the cluster throughput test (including the `BIND=off` A/B) and masked-FSC gate. Recombination is outside the fit target and is not accelerated (≈42 s/movie per thread).
