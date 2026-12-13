---
type: experiment
id: EXP-POL-TIFF
title: Matched original TIFF recombination with bounded strip workers
issues: ["[[POL-M03]]"]
kind: comparison
test_layer: CPU stage
fixture_id: FIX-POL-CPU-922371
execution_state: complete
quality_verdict: Exact decoded float frames, stack pixels and geometry, both STARs and frame B factors; FSC not tested
performance_verdict: Positive, 1.31x frame stage, two alternating pairs
paired_n: 2
wall_delta_pct: -23.43
provenance: Unprofiled local native 8192 TIFF; no new dependency or change to job layout
---

# EXP-POL-TIFF — Bounded strip workers

## Plan

One difference from the prior candidate: decode compatible 8-bit LZW TIFF strips on separate handles, writing reversed-row float output directly. Match input movie, particles, saved tracks and FCCs, 1 rank/j8, 600 px extraction window, 300 px output, report disabled. Stage time is `Combining frames for micrographs ...` through the start of final merging. Exclude build, setup of the fixture and instrumentation from timing. Require exact parity of decoded frames, polished outputs and explicit opt-out/fallback.

## Run receipts

[[FIX-POL-CPU-922371]] campaign root. A `62a3f77c2e00a931c73854b2519dfd856268c1cc` (`bin/candidate`); B `dae44126c96794b4804e2042cd8ec57b132d836c` (`bin/tiff`). Actual argv, source, stage marks, time and checksums: `runs/tiff-strips-abba/logs/{A1,B1,B2,A2}.json`. Both skip unused references. `runs/tiff-mpi/logs/B.json` is the final native TIFF `n2/j8` smoke. `build-tiff-screen.sh` and `runs/tiff-screen/{red,green,opt-out,fallback}.log` record actual strip calls and exact decoded float parity. `build-red.log` preserves the compile failure from an unbraced multi-statement error macro; braced in `dae44126` and both production targets rebuilt. `bin/{candidate,tiff}/executables.sha256` pins the tested binaries.

## Comparison and conclusion

- Real frame pages 1, 18, 40: 2731 strip calls each, 1→4 workers in RED/GREEN, float frames exact including the partial strip. `RELION_POLISH_SERIAL_TIFF=1` (same original TIFF) and uncompressed TIFF (synthetic fallback control) both returned identical float frames via one decoder.
- A frame stage 20.300/20.484 s; B 15.631/15.573 s. Median 20.39→15.60 s (**1.31×**, −23.49%). Both pairs improved (1.30×, 1.32×). End-to-end resume median 20.45→15.66 s (−23.43%). Do not multiply with [[EXP-POL-RECOMBINE]] across different runs or input geometries.
- All four arms plus the two-rank smoke produced identical MRC pixel/geometry digests, both STARs and B factors, at matching `--j`. This is one real movie and a proxy 300 px output, not a 40-CPU throughput result. Acceptance scope is the guarded native TIFF path only. Further parallelism across movies depends on memory, file system and rank placement.
