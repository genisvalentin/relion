---
type: "experiment"
id: "EXP-L1-LEGACY"
title: "Legacy real-input coarse replay"
issues: ["[[I21]]", "[[I23]]"]
kind: "parity"
test_layer: "L1"
fixture_id: "FIX-BG-L2"
quality_verdict: "reported-pass"
performance_verdict: "not-scored"
provenance: "reported"
source_shas: ["1cff3ffb8a6575b7673c95a07afec63d14ad8f33"]
artifact_paths: ["l1bench/README.md"]
aliases: ["L1"]
---

# Legacy real-input coarse replay

Evidence imported from [[SRC-03-Results]]; numbers/verdicts are historical, not rerun. 

**Issues:** [[I21]] · [[I23]]

The source branch `wp/L1-capture` (`1cff3ffb`) adds environment-gated capture at `runDiff2KernelCoarse`. With `RELION_L1_CAPTURE_DIR` unset, a follow-up L5 L2 run exited 0 and wrote no capture; captured L5 run also exited 0 (6.028 s vs 6.081 s uncaptured; single runs, not a timing claim).

The first working L1 slice captures only the first non-CC CUDA coarse-diff2 invocation (2D particle data, 3D projector): translation phase arrays, `corr_img`, particle Fourier input, Euler matrices, real/imag projector CUDA arrays, manifest, and golden diff2 output. The standalone harness invokes the same templated kernel and handles orientation tails. This is not yet general all-stage replay.

| capture | outputs replayed | max absolute error | max relative error | values > 1e-4 | result |
|---|---:|---:|---:|---:|---|
| G3 global | 774,144 | 0.05762 | 4.14e-5 | 0 | PASS |
| G3 automated-script smoke | 774,144 | 0.05811 | 3.90e-5 | 0 | PASS |
| L5 local/orientation-tail | 756 | 0.03516 | 3.25e-6 | 0 | PASS |

The 1e-4 threshold accommodates observed FP32 atomic accumulation differences. Capture recipe and limits: `/opt/relion-opt-tools/testbed/l1bench/README.md`. This is correctness replay, not a performance claim. Fine diff2, weight conversion, BP/wavg remain uncovered (I21 in [[04-Backlog|04-Backlog]]). This fixture comes from `opt/base`; it does not exercise the integrated K1 path used by A1.
