---
tags: [relion, finding]
code: F16
status: OPEN
wp: [Q6, H2]
---
# F16 — Cache of each particle's Fourier transform and CTF

## Summary
RELION recomputes every particle's forward FFT and CTF in every iteration, although both are iteration-invariant within a job (even with `--preread_images`). Q6 caches them in RAM. Measurement showed the particle-preparation stage was dominated not by FFT/CTF but by local-search prior selection, which H2 fixed (L5 E-step −27 %). The remaining preparation costs ≈1 ms of thread time per particle, so Q6's expected gain is now small; its main value is as the base of the GPU-resident cache in A2. This finding includes F02: the pass-1 rebuild of CTF and Minvsigma2 is not redundant within an iteration.

## Evidence
Code at afdd816:
- Forward FFT `transformer.FourierTransform(img(), Faux)` at `ml_optimiser.cpp:6399` inside `getFourierTransformsAndCtfs` (`5860`), called per particle per iteration at `4503`.
- `ExpParticle` caches only real-space pixels (`exp_model.h:92-121`, field `img` at `103`); the preread path still rebuilds a real-space image (`6169-6178`).
- No in-run CTF refinement exists in `ml_optimiser.cpp`; particle pixels are fixed for the job.
- F02: pass 0 works at `image_coarse_size`, pass 1 at `image_current_size` (`6822-6843`); pass 1 genuinely needs the fine-size CTF and Minvsigma2 (`6862-6900`, window at `6881`). Minvsigma2 depends on σ² re-estimated in every M-step, so only the FFT/CTF part is cacheable across iterations.
- On-disk alternative: MRC modes 3/4 are rejected by the reader (`rwMRC.h:209-212`); a mode-4 half transform ((N/2+1)×N complex, `fftw.h:83`) would be size-neutral vs mode-2 real stacks. MTZ is unsuitable (sparse reflection lists, no RELION support).

Measured:
- L3 stage timers before H2: `getFourierTransformsAndCtfs` = 55 % of particle-thread wall time (14.4 ms wall / 6.4 ms CPU per particle).
- Named-timer breakdown (L2 L5, j8, 1000 particles, thread-summed): stage total 6.29 s, of which `selectOrientationsWithNonZeroPriorProbability` 4.04 s (≈4 ms per particle). Remaining per particle: CTF 0.37 ms, translate + norm correction 0.36 ms, preread copy 0.33 ms (thread time).
- H2 (done): direction vectors and symmetry mates cached once per sampling, identical arithmetic, `RELION_H2_OFF=1` restores the old loop. L5 E-step 1.627 → 1.186 s (−27 %); late local L3 iterations 14 → 7 s; poses identical, Δpmax at the GPU-atomics noise level.

## Proposed change / implementation
Q6:
- Cache each particle's masked and unmasked FT (and CTF) in RAM after the first computation; re-window to the current sizes each iteration.
- Off by default behind a flag; memory cap with LRU fallback; invalidate if any path mutates the particle image.
- Memory (estimate): one complex half transform per image, ≈0.26 MB at box 256 in single precision, ×2 for masked + unmasked → ≈2.4 GB for 4501 particles.
- Not pursued: on-disk mode-4 stacks (only useful for datasets too large for RAM).
- Q6 is the first step of the GPU-resident whitened particle cache in A2 ([[F26-Particle-Compression]] C4, [[F24-TensorCore-GEMM-Batching]]).

## Expected impact
Model estimate: saves part of the ≈1 ms thread time per particle-iteration listed above, a few % of E-step time on this benchmark at most. Larger with slow storage or without `--preread_images`.

## Gate / tests
- L2 regimes on iteration 2 of a 2-iteration run (the cache needs a warm iteration): preparation timer and RAM used.
- Bitwise-equal FTs and outputs vs the uncached run (pure memoisation).

## Links
[[02-Roadmap]] · [[03-Results]] · [[F26-Particle-Compression]] · [[F24-TensorCore-GEMM-Batching]] · [[F08-Stream-Syncs]]
