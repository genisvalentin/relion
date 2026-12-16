---
type: "experiment"
id: "EXP-POL-M11-PLACEMENT"
title: "POL-M11 re-review fixes and socket-level worker placement"
issues: ["[[POL-M11]]"]
kind: "comparison"
test_layer: "CPU stage"
fixture_id: "FIX-POL-M11-REAL4"
policy_id: null
execution_state: "complete"
quality_verdict: "Fixes bitwise-neutral on standard inputs; zero-power particle now excluded (finite FCC); exact-path segfault fixed; no FSC test"
performance_verdict: "Per-core binding slower locally (-6% homogeneous single socket, -18 to -32% hybrid): not default. Socket binding (default on 2-socket nodes) not measurable locally"
provenance: "Isolated local campaign MotionRefine-speedup/m11; re-review deleg_0bd70608 of b63699b6"
artifact_paths: []
---

# EXP-POL-M11-PLACEMENT — re-review fixes and worker placement

## Plan

Fix the four defects left open by the re-review of `b63699b6`. Implement its first-ranked opportunity, NUMA placement of the concurrent movie workers.

Acceptance:
- (a) standard arms bitwise unchanged;
- (b) the zero-power and forced-retry edge cases behave as designed;
- (c) placement never changes results and is default only where it is not measured to be slower.

Result: commit **`9cbd788c`** on `pol/m11-throughput`, packaged as `m11/package/relion-pol-m11-9cbd788c.tar.gz` with `polish_fit_r430.sbatch`.

## Run receipts

Campaign root `/workspace/projects/RELION-opt/MotionRefine-speedup/m11`. Logs `runs/verify_t3.log`, `verify_t4.log`, `verify_t5.log`; package checks use `verify_final.sh` with `TAG=pkg3`. The clean non-Git `-march=haswell` archive build passes the planner unit test `tests/m11_affinity_test.cpp`: 9/9 on synthetic sysfs trees, including the R430 2×10×2 layout.

| Gate | Arms | Result |
|---|---|---|
| Standard fast / exact + stock RNG | `t5-*`, `pkg3-fast-j14`, `pkg3-exact-j14` | bitwise 16/16 (exact = stock `--j 1`) |
| 4 workers / MPI 2×2 (24-movie replica) | `pkg3-thr-k4-j22`, `pkg3-mpi2-k2-j10` | bitwise 96/96; 2.91 s/movie |
| Forced full-CC retry | `t3-r2-k2-j14` (`--cc_crop_radius 2`, 2 workers) vs `t3-r0-k2-j14` (full) | 4 retries; bitwise 16/16 |
| Zero-power particle at (-2000,-2000) plus a micrograph containing only it | `t3-zeropow-j14` | excluded; no NaN; other particles move ≤ 0.0044 Å (aligned comparison); the all-invalid micrograph keeps its initial tracks with zero FCC |
| Same, stock | `t0-zeropow-j14`, `t3-zeropow-stock-j14` | finite tracks, **all-NaN FCC_cc/w0** for both micrographs |
| Same, exact path | `t3-zeropow-exact-j14` (before) / `t4-zeropow-exact-j14` (after the GpMotionFit guard) | before: **segfault** (ASan: `Interpolation::cubicXY` called from `GpMotionFit::f` with NaN positions); after: completes, NaN FCC as in stock |
| Placement, hybrid laptop, `auto` | `t4-thr-auto` | none ("heterogeneous cores"); bitwise |
| Per-core binding, hybrid laptop, K=4 J=22 | `t3-thr-{auto,off}-{1,2}` (pre-policy build) | 3.85 / 3.43 vs 2.91 / 2.94 s/movie (slower) |
| Per-core binding, 6 homogeneous P-cores (`taskset -c 0-11`), K=2 J=12 | `t4-p6-{force,off}-{1,2}` | 3.75 / 3.75 vs 3.54 / 3.52 s/movie (−6 %); bitwise 96/96 |
| Batch script end-to-end | `runs/sbatch-test` (SUBSET=3, WORKERS=2, `--pad 1`) | subset, markers, throughput line, memory log and `RELION_JOB_EXIT_SUCCESS` all produced |

## Comparison and conclusion

The four defects are fixed without changing standard outputs.

Two outcomes go beyond the review:
- The fast path now handles zero-power particles cleanly. Stock silently writes NaN FCC maps there, which would then poison B-factor estimation.
- The exact path no longer segfaults on non-finite optimizer parameters.

**Placement:** static per-core partitioning measured slower on one socket, because it removes the sharing of idle cores between workers. The default is therefore **socket granularity**, and only on homogeneous multi-socket nodes: the workers of a socket share all of its CPUs, and worker-private memory is first-touched on that NUMA node. On single-socket or hybrid nodes nothing is bound.

The socket mode's benefit on the R430 is **not measured**. `polish_fit_r430.sbatch` runs the A/B (`BIND=off`). Cluster runtime, the GCC 7.4 build and masked FSC remain open.
