---
type: "experiment"
id: "EXP-POL-M11-REVIEW"
title: "POL-M11 code-review fixes: defect reproductions and regression gates"
issues: ["[[POL-M11]]"]
kind: "comparison"
test_layer: "CPU stage"
fixture_id: "FIX-POL-M11-REAL4"
policy_id: null
execution_state: "complete"
quality_verdict: "Fixes bitwise-neutral on standard inputs; staging and bad-gain defects reproduced on f16395c5 and fixed in b63699b6; no FSC test"
performance_verdict: "No measured change: 2.93 vs 2.84 s/movie (4 workers, 22 CPUs), within laptop run-to-run spread"
provenance: "Isolated local campaign MotionRefine-speedup/m11; deep-route review deleg_6ae77aef of 64f92fac..f16395c5"
artifact_paths: []
---

# EXP-POL-M11-REVIEW — review fixes

## Plan

An independent deep-route review of `64f92fac..f16395c5` reported eight high, three medium and one low finding, plus two architectural notes. All were fixed in **`b63699b6`** on `pol/m11-throughput`.

Acceptance:
- (a) every standard-input arm is bitwise unchanged against its pre-fix receipt;
- (b) defects that can be triggered with the fixture are reproduced on `f16395c5` and absent on `b63699b6`;
- (c) the exact path stays bitwise equal to stock `--j 1`.

The other findings are guards on paths that the fixture cannot reach (packed TIFF, upsampling, mixed optics-group boxes, `wh > sh_ref`, OOM inside OpenMP). They are verified by code inspection only.

## Run receipts

Campaign root `/workspace/projects/RELION-opt/MotionRefine-speedup/m11`. Driver: `verify_t2.sh`, log `runs/verify_t2.log`. Builds `builds/t2` (`-march=haswell`) and the clean non-Git archive `package/relion-pol-m11-b63699b6.tar.gz`, whose SHA-256 is in the adjacent `.sha256`.

| Gate | Arms | Result |
|---|---|---|
| Exact + stock RNG, `--j 14` | `t2-exact-j14`, `pkg2-exact-j14` vs `ref-t0-j1` | bitwise 16/16 |
| Stock RNG with `--mg_workers 4` | `t2-exact-k4-j14` | forced to 1 worker (marker printed); bitwise 16/16 vs stock `--j 1` |
| Fast, stock / default RNG | `t2-fast-stockrng-j14` vs `t1g-fast-j14`; `t2-fast-j14`, `pkg2-j14` vs `pkg-j14` | bitwise 16/16 |
| MPI 2 ranks × 2 workers | `t2-mpi2-k2-j10` vs `thr-hsw/k1-j22` | bitwise 96/96 |
| Throughput, 4 workers / 22 CPUs | `t2-thr-k4-j22` vs `thr-hsw/k4-j22` | 2.93 vs 2.84 s/movie; bitwise 96/96; 0 full-CC retries |
| **Staging seed (H6)** | `t1hsw-staged-j14` (old) / `t2-staged-j14` (new) vs unstaged | old: 4/16 identical, Δtrack 1.0e-2 Å; **new: bitwise 16/16** (4 scratch hits) |
| **Bad gain first (H2/H7)** | `t1hsw-badgain-j14` (old) / `t2-badgain-j14` (new), missing gain on the first movie | old: **fitted the movie anyway** (stock skips it); new: stock warning, skipped, other 16 files bitwise |
| Truncated TIFF (H7) | `t2-trunc-j14` | stock reader warning ("insufficient number of frames"), skipped; other 16 bitwise |
| Recombination | `recomb-pkg2` | 4/4 identical to base |

## Comparison and conclusion

The fixes are bitwise-neutral wherever inputs are standard. Two real defects in the earlier package were reproduced with the fixture and are now fixed:
- staging-dependent results;
- a movie with an unreadable gain being fitted instead of skipped.

Other changes:
- Stock `FscHelper` and `ObservationModel` cache accessors also changed. Both are no-ops except where the old code had undefined behaviour.
- `ogmg` now comes from the micrograph's first particle in all fit paths. This is identical whenever all optics groups share box and pixel size, which is the case for this fixture's groups.

`f16395c5` is superseded; the package moved to `package/superseded/`. The cluster run, the GCC 7.4 build and masked FSC are still open.
