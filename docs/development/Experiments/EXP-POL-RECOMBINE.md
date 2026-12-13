---
type: experiment
id: EXP-POL-RECOMBINE
title: Exact streamed-frame extraction and resume speed
issues: ["[[POL-M01]]", "[[POL-M04]]"]
kind: comparison
test_layer: CPU stage
fixture_id: FIX-POL-CPU-922371
execution_state: complete
quality_verdict: Exact particle stack geometry and pixels, normalized STARs and B factors; no final-map FSC test
performance_verdict: Positive on cropped fixture; smaller gain on original TIFF before decoder work
provenance: Isolated local campaign, read-only original inputs and untouched cluster job
---

# EXP-POL-RECOMBINE — Worker census and matched resume

## Plan

Time unprofiled frame-stage wall between `Combining frames for micrographs ...` and `Combining all EPS and STAR files ...`, and report end-to-end resume wall separately. Match `--j`, rank count, the stack geometry, tracks and FCC and dose weights. Census the real FFT workers to distinguish dispatch from CPU sampling.

## Run receipts

Paths relative to [[FIX-POL-CPU-922371]] campaign root. RED/GREEN `extraction_test.cpp` on production helper; `runs/abbaba/logs/{A1,B1,B2,A2,A3,B3}.json` has exact argv, outputs, timing markers and ranks, 1 rank/j8, 600 px output, cropped input. A `afdd81670886e26362bd9d6d006f3e06ab481765`, B `6197e8ff96478f5553db70d77e8eb10ac6de01d4`. `runs/mpi-resume/logs/B.json` is a two-rank/j4 parity repeat, not a scaling test. `runs/integrated` is the combined `62a3f77c2e00a931c73854b2519dfd856268c1cc` check. `runs/tiff-parity` uses stock vs combined candidate on original 8192² TIFF, 300 px output, 1 rank/j8, sequence A1/B1/B2/A2; exact parity within that geometry, not a comparison between cropped and raw outputs.

## Comparison and conclusion

One-frame case executed forward FFTs on 1→4 workers; 4-frame control stayed at 4. Fourier contents/residual shifts matched exactly. Three-pair median: 20.65→12.80 s frame stage (**1.61×**); 27.04→12.92 s full resume (**2.09×**), also including the unused reference transform removal. Output stack pixel payload, numeric geometry, both STARs and frame B factors exact; MPI and integrated controls matched. Raw 8192² TIFF before parallel decoding: two-pair median 22.85→20.67 s frame stage (**1.11×**); full resume 28.99→20.72 s. Retain the extraction change; native TIFF decoding warrants a separate one-variable screen. No production 40-core or map-quality claim.
