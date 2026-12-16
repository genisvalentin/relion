---
type: "experiment"
id: "EXP-POL-M11-FIT"
title: "Fast deterministic polishing fit: exactness, determinism and throughput"
issues: ["[[POL-M11]]"]
kind: "comparison"
test_layer: "CPU stage"
fixture_id: "FIX-POL-M11-REAL4"
policy_id: null
execution_state: "complete"
quality_verdict: "Exact path bitwise = stock --j 1; fast path within stock's own thread-order spread; no final-map FSC test"
performance_verdict: "Positive locally: fit loop 59.70 (stock j1) / 27.69 (stock j14) -> 3.47 s/movie (j14), 2.73-2.84 s/movie with 4 workers; R430 node not measured"
provenance: "Isolated local campaign MotionRefine-speedup/m11; read-only user inputs; no cluster job touched"
artifact_paths: []
---

# EXP-POL-M11-FIT — fast polishing fit

## Plan

The one variable is the fitting-loop implementation on [[FIX-POL-M11-REAL4]] (fit + FCC, no recombination, `--pad 1`, production motion parameters). The control is stock `64f92fac` (+ timers only, `builds/t0`). The primary metric is the fit-loop wall per movie (` + M11 fit loop:`). Acceptance:
- exact path bitwise equal to stock `--j 1`;
- fast path within stock's own `--j 14` vs `--j 1` spread;
- fast path bitwise invariant to threads, workers, ranks and batch size.

## Run receipts

Campaign root `/workspace/projects/RELION-opt/MotionRefine-speedup/m11`. Each arm writes `runs/<arm>/{receipt.json,run.out,run.err}`, which record argv, env, wall, peak RSS and output SHA-256. `compare.py` gives the deviations. Source branch `pol/m11-throughput`:
- `5754748e` exact path, `5d8d14a8` fast path, `b2a7a323` shared gain and float-gain decode, `97f128d4` load-failure fallback;
- **`f16395c5`** frame-batch memory cap and version suffix. This commit is packaged.

Hardware: Core Ultra 7 165H container with 22 CPUs and 24 GiB, GCC 14.2, FFTW 3.3 (system). Builds: `builds/t1hsw` (`-march=haswell`) and a clean non-Git archive build (`package/`, `-DPOLISH_FFTW_THREADS=ON`).

| Arm | Config | Fit s/movie | Peak RSS | vs `ref-t0-j1` |
|---|---|---|---|---|
| `ref-t0-j1` | stock, j1 | 59.70 | — | reference |
| `ref-t0-j14` | stock, j14 | 27.69 | 15.3 GiB | Δtrack 1.94e-2 Å, ΔFCC 1.37e-3 |
| `t1g-exact-j14`, `pkg-exact-stockrng-j14` | exact + stock RNG, j14 | 10.06 | 16.3 GiB | **bitwise 16/16** |
| `t1g-fast-j14` | fast + stock RNG, j14 | 3.47 | 8.6 GiB | 3.8e-5 Å, 2.7e-7 |
| `pkg-j14` | fast default, j14 | 3.71 | 8.7 GiB | 2.26e-2 Å, 1.28e-3 (defect RNG) |
| `t1h-fast-j1-pin2` / `hsw-j1-ecore12` | fast, 1 P-core / 1 E-core | 14.50 / 28.77 | 7.9 GiB | bitwise = j14 |
| `thr-t1g/k{1,2,4}-j16` | 24-movie replica, workers 1/2/4 | 3.35 / 2.92 / 2.73 | 8.7 / 12.2 / 19.0 GiB | bitwise to each other (96/96) |
| `thr-hsw/k{1,2,4}-j22` | haswell build, workers 1/2/4 | 3.42 / 2.89 / 2.84 | 8.8 / 12.5 / 19.3 GiB | bitwise = `thr-t1g` |

**Single-thread phases** (P-core, s/movie at 33.25 particles/movie):

| decode | extract | cc | fcc | predict | optimize | setup |
|---|---|---|---|---|---|---|
| 3.60 | 7.94 | 0.84 | 1.22 | 0.41 | 0.20 | 0.21 |

E-core: decode 5.95, extract 17.08. The pruned float FFT runs at the FFTW_ESTIMATE bound: 1.21 ms per transform at 14 threads in `bench/prunebench`. FFTW_MEASURE would be about 20 % faster but makes plans, and therefore results, non-reproducible, so it was not adopted.

**Determinism and robustness checks.** All of the following are bitwise identical in the fast path:
- MPI 1 vs 2 ranks (`t1i-mpi2-j7`; `pkg-mpi2-k2-j10` with 2 workers per rank, 96/96);
- `--sbs` on/off (`t1i-nosbs-j14`);
- frame batch 1–4 (`hsw-fb8-j14`).

Other checks:
- **Missing movie:** filtered at read time, identical to stock.
- **Truncated TIFF:** the fast path falls back to the stock loader, which prints the stock warning and skips the movie (`t1i-trunc-j14` vs `t0-trunc-j14`). The other 16 files are unchanged.
- **Recombination:** after the shared-gain change, output is identical to the base on one movie (`recomb_check.py`, 4/4).
- **Reference-stage peak at `--pad 1`:** 6.51 GiB transient, 3.28 GiB resident (`refpeak.py`).

## Comparison and conclusion

Same fixture and hardware: the fit loop drops from 59.70 s/movie (stock `--j 1`) and 27.69 s/movie (stock `--j 14`) to **3.47 s/movie at `--j 14`**, and to **2.73–2.84 s/movie with 4 workers** on 22 CPUs. That is 8.0× versus stock at matched threads and 17–21× versus stock `--j 1`.

The exact path reproduces stock `--j 1` bit for bit, 2.75× faster than stock `--j 14`. With the stock RNG, the fast path's deviation is 500× smaller than stock's own thread-order spread. Under the default counter RNG, the defect-repair noise sets the deviation, which matches stock's `--j 14` spread.

The R430 projection (1300–2800 movies/h) is modelled from E-core timings with stated assumptions; it is **not measured**. No masked-FSC test was run, and recombination was not accelerated. Package and cluster instructions: `m11/package/CLUSTER-TEST.md`.
