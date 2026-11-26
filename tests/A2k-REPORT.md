# A2k — A2 slice 2a: compact K of the batched global coarse SGEMM

Branch `wp/A2-kcompact` (worktree `src/wt/A2k`), from `opt/int3` @ e2b4d58b.
- Code commit **7787d5a7** (`src/acc/cuda/a2_batch.cuh`, `src/acc/cuda/a2_batch_driver.cuh`). Later commits touch `tests/` only (harness; `git diff 7787d5a7 HEAD -- src` is empty).
- Build `builds/A2k`: Benchmarking, CUDA 13.2, sm_89, nvcc host `-O3`. `source.sha` = 7787d5a7. relion_refine `1463fc81…`, relion_refine_mpi `2e3679ed…` (`executables.sha256`).
- Control `builds/A2c` (5bd91a15, tree-identical to e2b4d58b).
- Harness: `tests/a2k_validate.sh <phase>` (uses `tests/a2_runs.sh`). Also `tests/a2k_dumpcmp.py`, `tests/a2k_nsys_sum.sh`, and `tests/a2_score.py` (new `A2_REP_REF/CAND` rep selection).
- Setup: L2 sub1000, j4, laptop RTX 2000 Ada. All runs under the build/bench lock plus gpu_lock.

## Kept-column definition (structural)

`project3D_bf_deferred` returns exactly (+0, +0) unless `r2 = (int) fl(|M(x,y,0)|² pad²) ≤ maxR2_padded`.
- Here M uses the Euler columns a = (e0,e3,e6) and b = (e1,e4,e7).
- Exactly, |M v|² ≥ λmin·|v|². λmin is the smallest eigenvalue of the 2×2 Gram matrix [a·a, a·b; a·b, b·b] over the whole orientation set. It is computed once per matrix build on the device in double (`euler_gram_kernel`, rounded down), together with F = max(|a|²+|b|²).
- **Pixel p (x = p % imgX, y = p / imgX, minus imgY above maxR) is dropped iff `pad²(x²+y²)(λmin − 1e-4·F) ≥ maxR2_padded + 1`.** Its computed r2 then exceeds maxR2_padded for every orientation. The 1e-4·F margin covers the FP32 rounding of the coordinate chain (~10u·F) about 800-fold.
- For rotations (λmin = 1, F = 2), the kept set is the half-disc x²+y² ≤ maxR² plus, at pad 1, the ring x²+y² = maxR²+1. The int truncation of r2 lets some orientations through on that ring (7 pixels at G3, 3 at RG3).
- The rule needs no map content. Anisotropic magnification (λmin < 1) automatically keeps more pixels.
- The cause of the B3 finding: the rectangular P = imgX·imgY layout has corners beyond maxR (about 1 − π/4 of the table). The odd count (2893 = 2·1447 − 1) comes from the DC pixel's imaginary part, which is 0 for this map. That zero depends on map content, so it is not dropped.

**Cache key:** `ProjKey` now also holds `maxR2_padded` and the bits of `padding_factor`, next to O/P/imgX/imgY/maxR and the Euler content hash. Together these are every input of the kept set. `RELION_A2_KCOMPACT` is a process constant.

**Measured with `RELION_A2_KCHECK=1`** (runs/A2k/kcheck). This mode projects all P pixels for all orientations at each build:

| regime | O | P (imgX×imgY, maxR) | kept pixels | Pk (GEMM cols, ×4 pad) | nonzero pixels (all O) | nonzero real dims | dropped but nonzero | kept but all-zero |
|---|---|---|---|---|---|---|---|---|
| G3 | 36864 | 1860 (31×60, 30) | 1447 | 1448 | 1447 | 2893 / 3720 | **0** | 0 |
| RG3 | 36864 | 1300 (26×50, 25) | 1008 | 1008 | 1008 | 2015 / 2600 | **0** | 0 |
| G2 | 4608 | 480 (16×30, 15) | 372 | 372 | 372 | 743 / 960 | **0** | 0 |
| G3 STAR K=3 (3 matrices) | 36864 | 1860 | 1447 each | 1448 | 1447 each | 2893 each | **0** | 0 |

The structural set equals the observed nonzero set exactly, and reproduces the B3 counts 2893 and 2015. L4/L5 are local searches and do not reach the batched path.

## Code changes (7787d5a7)

- `build_proj_kernel` builds Proj/Q `[O][Pk]` over the kept columns through `idx[Pk]`. Padding columns (idx −1, up to a multiple of 4) hold +0.
- `build_rhs_kernel` gathers the RHS (`f·img_t`) and W (`f²`) columns in the same order, with ld = 2Pk.
- X SGEMM runs with K = 2Pk, R SGEMM with K = Pk. Both stay FP32 with CUBLAS_COMPUTE_32F and no TF32.
- **I is unchanged.** `image_norm_kernel` still sums |img_t|² over all P.
- **Rescoring is unchanged.** `rescore_kernel` still runs over all P pixels in the original order. For each pixel it reads `proj[kmap[p]]`, or +0 for a dropped pixel, which is the exact value the projection returns there. Rescored entries are therefore bitwise identical to slice 1.
- **Error bound is unchanged.** It is still evaluated with the full P, which is conservative because γₙ grows with n and the dropped terms are exact zeros.
- **Matrix memory shrinks with Pk/P.** G3: 822.8 MB → 640.6 MB (−22.1%). RG3: 445.9 MB at Pk = 1008, versus O·P·12 ≈ 575 MB before (derived from the slice-1 layout). The cache entry also holds idx[Pk] and kmap[P].
- Switches:
  - `RELION_A2_KCOMPACT=0` restores the identity layout (Pk = P).
  - `RELION_A2_KCHECK=1` is a diagnostic. If it ever finds a dropped nonzero, it disables compaction for that matrix.
  - `RELION_A2_DUMP_DIR` / `RELION_A2_DUMP_MAX` dump batched diff2 slices.
  - `A2_STATS` gains `kcompact{on, P_total, Pk_total, kcheck_builds, dropped_nonzero}`.

## (a) Parity, default B=8: A2k vs A2c (runs/A2k/parity, 2 reps per arm; `parity/parity.txt`, `parity/colcmp.txt`)

| regime | ang p95/max (°) | shift max | abs Δpmax max | abs ΔLL max | nr-sig ratio | map FSC min | verdict | floor A2c r1 vs r2: Δpmax / ΔLL |
|---|---|---|---|---|---|---|---|---|
| G3 | 0 / 0 | 0 | 9.0e-05 | 2.44e-04 | 1/1 | 1.0000000 | PASS | 1.21e-04 / 4.83e-04 |
| G2 | 0 / 0 | 0 | 3.6e-05 | 1.2e-04 | 1/1 | 1.0000000 | PASS | 4.2e-05 / 6.4e-05 |
| RG3 (G3 thresholds) | 0 / 0 | 0 | 1.65e-04 | 9.77e-04 | 1/1 | 1.0000000 | PASS | 1.22e-04 / 9.77e-04 |
| L4 | 0 / 0 | 0 | 1.22e-04 | 9.77e-04 | 1/1 | 1.0000000 | PASS | 1.56e-04 / 9.76e-04 |
| L5 | 0 / 0 | 0 | 3.70e-04 | 0.1 | 1/1 | 1.0000000 | PASS | 2.44e-04 / 0.1 |

A2k r1 vs r2 is at the same floor (G3 1.21e-4, RG3 1.64e-4, L5 4.51e-4).

Column compare: only NormCorrection, LogLikeli and MaxValueProb differ, with counts equal to A2c-vs-A2c. Examples:
- G3: A2c vs A2k 3 / 300 / 274; A2c vs A2c 3 / 303 / 276.
- RG3: 7 / 235 / 207; floor 9 / 241 / 208.

All pose, shift, class and nr-sig columns are byte-identical.

**Direct diff2 comparison** (runs/A2k/dump, `dumpcmp_{G3,RG3}.json`). Same binary, `RELION_A2_KCOMPACT=0` (slice-1 layout, Pk = P) vs default. The reference arm is `RELION_A2_RESCORE_WINDOW=1e30` (every entry rescored, i.e. exact direct form). 160 (particle, class) slices of O·T = 774,144 entries each:

| regime | entries bitwise equal | max abs Δ (k0 vs k1) | max rel Δ | max abs Δ within 30 of min | argmin same | entries within 30 of min: set same | top-100 / top-1000 same | max abs error vs direct form, k0 / k1 (all; within window) |
|---|---|---|---|---|---|---|---|---|
| G3 | 84.0% | 7.3e-4 | 3.5e-7 (≈6u) | 2.4e-4 | 160/160 | 160/160 | 160/160 | 1.59e-3 / 1.59e-3; 9.8e-4 / 9.8e-4 |
| RG3 | 91.9% | 3.7e-4 | 3.6e-7 | 2.4e-4 | 160/160 | 160/160 | 160/160 | 1.34e-3 / 1.34e-3; 7.3e-4 / 7.3e-4 |

- Compaction changes values only at FP32 summation-order level: k0 vs k1 differ by less than either differs from the exact score.
- The argmin and the near-minimum sets are identical, and both argmins equal the direct-form argmin in 160 of 160 slices.
- The k0 arm (A2k binary) is equivalent to A2c by construction: same matrices, same GEMM shapes. It was not byte-compared against the A2c binary. The end-to-end A2c-vs-A2k parity above is the cross-binary check.

## (b) A2b phases, A2c vs A2k (A2_STATS: `stats_tables.md`, scores: `other_scores.txt`)

| phase | A2k counters | parity vs A2c |
|---|---|---|
| STAR K=2 (`classes/refK2`) | 1000/1000 batched, 2000 GEMM class slices, 1000 multiclass, 2 matrices | PASS (6.1e-5, 4.88e-4). 1 particle NrOfSignificantSamples (ratio 1.2); the same near-tie class (identical maps) was seen in A2b |
| STAR K=3 (`classes/refK3`) | 1000 batched, 3000 GEMM slices, 3 matrices | PASS (2.2e-5, 4.88e-4) |
| MPI n3 j1 sub997 (tail 7) | 997 batched, exit 0 | PASS |
| MPI n3 j1 sub999 (tail 9) | 998 batched + 1 singleton, exit 0 | PASS |
| MPI n3 j4 sub967 (tail 7) | 966 + 1 singleton, exit 0 | PASS |
| mem: MPI n3 `--free_gpu_memory 1900`, default keep-free | A2c: 0 batched (thread workspace refused). A2k: 0 batched (640.6 MB matrix refused with 1 GB keep-free in a 1.2 GB allocator, then workspace) | PASS / PASS |
| mem: same, `KEEP_FREE_MB=16` | A2c: 961 batched, **140 admission splits**, 39 v3; free after build 205 MB. A2k: **1000 batched, 0 splits**; free after build 331 MB | PASS / PASS |

All runs exit 0.

## (c) Timing (runs/A2k/timing; 3 interleaved reps, order reversed per rep; loadavg 1.8–2.1)

| regime | arm | E-step s, median (min–max) | WALL s, median (min–max) | ΔE | ΔWALL | SM clock |
|---|---|---|---|---|---|---|
| G3 | A2c | 3.013 (2.910–3.020) | 6.113 (6.010–6.152) | — | — | 2160 MHz |
| G3 | A2k | 2.577 (2.533–2.730) | 5.713 (5.649–5.834) | **−14.5%** | **−6.5%** | 2160 MHz |
| RG3 | A2c | 2.800 (2.630–2.816) | 9.218 (9.190–9.281) | — | — | 1455 MHz (power cap, 0x24, all arms) |
| RG3 | A2k | 2.519 (2.296–2.620) | 9.047 (8.833–9.058) | **−10.0%** | **−1.9%** | 1455 MHz |

The ranges do not overlap in either regime. On RG3 the E-step ranges miss each other by only 0.01 s, so that gap is narrow.

**nsys kernel time** (runs/A2k/nsys, one traced run per arm, `nsys/summary.md`):

| regime | build | SGEMM total (250 calls) | X SGEMM `ampere_sgemm_64x64_tn` avg/call | proj build | rescore total |
|---|---|---|---|---|---|
| G3 | A2c | 1534.4 ms | 10.58 ms | 4.32 ms | 53.3 ms |
| G3 | A2k | 1157.8 ms (−24.5%) | 7.87 ms (−25.6%) | 3.57 ms | 69.5 ms |
| RG3 | A2c | 1030.7 ms | 7.04 ms | 2.97 ms | 43.2 ms |
| RG3 | A2k | 739.4 ms (−28.3%) | 5.09 ms (−27.7%) | 2.13 ms | 46.6 ms |

- The SGEMM cut is slightly larger than the K ratio (0.778 / 0.775).
- Rescoring is about 1000 tiny launches. It went up 16 ms on G3 (+3 ms RG3), probably from the dependent kmap→proj load. This is single-run evidence, not tuned, and is small next to the 377 ms SGEMM saving.

## Risks / limits

- The structural bound assumes the textured `project3D_bf_deferred` path. Compaction is compiled out under `PROJECTOR_NO_TEXTURES`. A future change to the projection radius test must update `keptPixels()`. `RELION_A2_KCHECK=1` detects a violation and falls back per matrix.
- Anisotropic magnification (λmin < 1) and pad ≠ 1 are covered by the rule but were not exercised. All fixtures run pad 1 with no mag.
- Only L2 single-iteration timing. No full L3/RIB run was made with A2k. The wall gain should scale with the global-coarse share, as for slice 1.
- Rescoring remains bitwise identical to slice 1 by design. The 1-entry-per-member rescore launches got slightly slower; see the nsys row.
- Under memory pressure the smaller matrix fits more often (mem phase). With the default 1 GB keep-free on the 1.2 GB follower allocator, both builds still fall back.
