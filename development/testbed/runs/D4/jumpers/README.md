# D4 jumpers — per-update pose-jump / pose-noise tables and plots

Offline analysis of the saved per-iteration `run_itNNN_data.star` of every D4 strategy run
on BG, HA and RIB. No refinement, no GPU, nothing written outside this directory.

Driver: `jumpers.py` (Python 3 + NumPy, vectorised). Tool dependency: the read-only
`tools/starfile_np.py` (STAR reader) and `tools/euler_sym.py` (symmetry-aware angular
distance), both used unmodified.

```
jumpers.py --sp bg|ha|rib|all [--check-svg]
```

## What is measured

Per run, per update `k >= 2` whose `run_itNNN_data.star` exists (reference `k-1`), particles
matched by `rlnImageName`:

| field | meaning |
|---|---|
| `d_median`, `d_p75` | median / p75 symmetry-aware angular distance between the pose at k-1 and at k (geodesic angle of `E1^T (L E2 R)`, min over the point-group operators) |
| `J30`, `J10` | fraction of particles with `d > 30°` / `> 10°` |
| `W30`, `W10` | fraction of particles `> 30°` / `> 10°` from the same particle's pose in the native reference **final** iteration |
| `pmax_median`, `nsig_median` | median `rlnMaxValueProbDistribution`, median `rlnNrOfSignificantSamples` |
| `order`, `local`, `res_A` | HEALPix order, global/local phase, `rlnCurrentResolution` from the `refine_report.py table` JSON of the same run |
| `stage` | ladder stage of that update (same table JSON; blank for the it001/it002 prefix updates) |

Symmetry per specimen: BG `D2`, HA `C3`, RIB `C1` — taken from the `--sym` of the run's own
command line (the forks' symlinked prefix iterations carry the origin's command line).

Native reference used for `W`: BG `native-cnf1` (`pass3b/bg2/cnf-1`, it020 — the `compare.md`
reference; BG has no `native-cont` label), HA and RIB `native-cont`
(`pass3c/{ha,rib}/cont`, it016 / it028).

`g` = last global update: last iteration with `local = no` before local search starts; runs
that never go local use their final iteration.

Run set: every label of `reports/<sp>/compare.json` that `reports/_make_compare.sh` maps to a
path, i.e. the compare.md rows plus the global-only arms `GO`, `GOF` and (HA, RIB)
`native-trunk3`. `GO`/`GOF` never enter local search, so for them `g` is the last update and
`W30_g` is the final W30; their per-update `W30`, `J30`, `pmax`, `nsig` (and the first update
of each stage) are listed in an extra block of each `summary.md`.

## Files

```
<specimen>/
  <label>.csv      one row per update (label = the compare.md label)
  summary.md       per-run summary table, W30-set split at g, native floor, Spearman correlations,
                   and for GO/GOF the per-update W30/J30/pmax/nsig table with the first update of each stage
  j30_vs_update.svg
  j30_vs_resolution.svg   global updates only, better resolution to the right
  w30_vs_update.svg
  pmax_vs_resolution.svg  all updates
```

## Caveats

- Prefix iterations of a `--continue` fork are symlinks to the origin run, so their `d_k`
  values are shared with that origin (and with every other fork of it); the early points of
  every curve coincide and overdraw in the plots.
- `run_it000_data.star` is the input STAR: RIB's has no `rlnMaxValueProbDistribution` /
  `rlnNrOfSignificantSamples`. It is only used as the `k-1` reference for `k = 1`, which is
  not reported.
- `W` is a pose comparison against one native realisation. The native repeats
  (`native-trunk`, `native-cnf2`/`N2`, `native-trunk2`) give the floor of that metric, not
  zero — see the "Native floor" block of each `summary.md`.
