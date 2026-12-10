---
type: experiment
id: EXP-POL-REFERENCE-FALLBACK
title: Verify cold reference dispatch in the final TIFF candidate
issues: ["[[POL-M04]]"]
kind: parity
test_layer: CPU stage
fixture_id: FIX-POL-CPU-922371
execution_state: complete
quality_verdict: Exact tracks and FCC with threaded build and serial fallback; FSC not tested
performance_verdict: Compatibility and combined-dispatch smoke, no timing verdict
provenance: Same pinned source built with and without FFTW companion
---

# EXP-POL-REFERENCE-FALLBACK — Final candidate dispatch

`dae44126c96794b4804e2042cd8ec57b132d836c` includes the reference and TIFF changes. The enabled build (`bin/tiff`) started from an empty output folder with `--only_do_unfinished`, retained real fitting and reported eight FFTW threads. Receipt: `runs/reference-final-cold/logs/B.json` under [[FIX-POL-CPU-922371]]. `check-serial-fftw.sh` rebuilt both targets with `-DPOLISH_FFTW_THREADS=OFF`; `ldd` found the serial library and no threaded companion. It requested eight threads, fell back to one, and completed actual cold fitting. Receipt: `runs/reference-fallback/logs/fallback.json`, `check.log`, and binary hashes in `bin/serial-fftw`.

Both builds produced exact motion-track STAR and FCC payloads against the one-thread control in [[EXP-POL-REFERENCE]]. The normal build still bypassed transforms on a fully fitted MPI resume ([[EXP-POL-TIFF]]); the empty resume is the negative control. This does not benchmark 1600³ or claim production map parity.
