---
type: experiment
id: EXP-POL-REFERENCE
title: Bypass unused projectors on resume and time fresh reference FFTs
issues: ["[[POL-M04]]"]
kind: comparison
test_layer: CPU stage
fixture_id: FIX-POL-CPU-922371
execution_state: complete
quality_verdict: Exact executed tracks and FCC on the cold proxy; no final-map FSC test
performance_verdict: Full skip on recombination-only resume; positive 256 cubed cold reference phase
provenance: Isolated local half-map control and real movie trajectory fixture
---

# EXP-POL-REFERENCE — Reference startup

## Plan

For completed fitting, assert no reference voxel read/transform and compare resulting particles and B factors to stock. For fresh fitting, hold rank layout, precision, half-maps/mask and `--j 8` fixed; change only FFTW plan threads. Time transform marker to reference completion; compare complete tracks and each FCC numeric payload.

## Run receipts

Paths relative to [[FIX-POL-CPU-922371]] campaign. RED stock `runs/stock-resume`, GREEN `runs/abbaba` and `runs/mpi-resume`, interpreted with [[EXP-POL-RECOMBINE]]. Cold trace `runs/cold-red/perf-summary.txt` identified `Projector::computeFourierTransformMap`; no scored timing from perf. Cold `cold-abba.log`, `runs/cold-abba/logs/{warm,A1,B1,B2,A2,A3,B3}.json`: same binary from `79f902a4b5f042f136962b7c68221c7da2c4cb04`, 256³ references, pad 2, 1 rank/j8, A `--reference_threads 1`, B `--reference_threads 8`. `runs/mpi-cold/logs/B.json` tests two-rank cold parity. Binary identity from `bin/threads/{source.sha,executables.sha256}`. No input change between timing arms; four particles/four frames fitted in each fresh control.

## Comparison and conclusion

Stock rebuilt the projectors during a no-fit resume; patched binary skips them, including MPI, and preserves output. Cold pairs after warm-up: 6.145→3.134 s median (**1.96×**). Track STAR and all FCC payloads exact across the cold thread controls and the MPI cold check. This measures the reference phase at 256³, not ingest, whole polishing or the reported 1600 px job. Transfer decision needs actual dimensions, pad, precision, rank layout and RAM. Both optimizations are code changes; no change to padding/precision or FSC acceptance.
