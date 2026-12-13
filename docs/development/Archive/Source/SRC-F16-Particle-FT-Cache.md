---
tags: [relion, finding]
code: F16
status: OPEN
wp: [Q6, H2]
---
# F16 — Cache of each particle's Fourier transform and CTF

## Summary
RELION recomputes prepared particle FFTs and CTFs each iteration even with `--preread_images`. The raw image is generally fixed; **prepared masked/unmasked FFTs are not generally iteration-invariant**. Q6 must isolate and measure reuse of invariant inputs rather than cache the final arrays by particle ID. Measurement showed the particle-preparation stage was dominated not by FFT/CTF but by local-search prior selection, which H2 fixed (L5 E-step −27 %). The remaining preparation costs ≈1 ms of thread time per particle, so Q6's expected gain is now small; its main value is as the base of the GPU-resident cache in A2. This finding includes F02: the pass-1 rebuild of CTF and Minvsigma2 is not redundant within an iteration.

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
Q6, rechecked on `opt/int2` (`ac37b9d8`):
- The CUDA path reads updated offsets at `src/acc/acc_ml_optimiser_impl.h:52–67`, rounds them at `:220`, and applies translation and normalization at `:436–466`. The same path updates normalization metadata at `:3554–3558`. Noise masking also uses the model's `sigma2_noise` (`:363–399`). Neither output of the masked/unmasked FFT pipeline is safe to reuse solely from particle ID and image shape; a zero mask does not eliminate offset and normalization dependencies.
- First measure a narrow **2D non-tomography CTF** candidate. Audit the key at `:837–856`: particle/image identity, optics and calibration generation, full and requested grid, pixel size, exact effective CTF metadata, phase/peak/padding flags and premultiplication. Exact grid is the initial safe key; do not assume crop-from-full equivalence for padded CTF. Keep Minvsigma2, scale weighting and reference-derived data out of it. Use bounded job/follower-local storage and an uncached fallback; measure hit rate and bytes before committing to persistence.
- Keep any raw or partially prepared Fourier cache separate. Prove operation ordering and exact parity (including offsets, normalization and masking) before moving transforms across those operations; a changed arithmetic path needs numerical gates. Full-box caching costs must be measured with the native element type, both buffers, and MPI duplication included. Do not cache mutable state across half-sets.
- Q6 feeds A2 only when the chosen cache has a verified lifetime and reuse contract; no correctness or speedup claimed yet.

The C1 checkpoint screen ([[SRC-03-Results|03-Results]]) suggests substantial grid churn: one exact grid per particle gives 25% modeled reuse, all observed grids 45% at roughly 3.65 GiB of array payload across the two followers. The live L3 trace found only 288 distinct exact keys per follower, with substantial duplication within iterations (see [[SRC-03-Results|03-Results]]). Prioritize a bounded follower-local cache keyed by the effective inputs, not a per-particle all-grid cache. I39 verified coefficient-byte parity in the pinned full run with the diagnostic exact key, including resolved optics scalars. Any production cache must preserve the key and bound its owning job/follower lifetime; the measured eligibility excluded even aberrations and magnification matrices. Pilot on ordinary 2D CTF only; leave padded, premultiplied and tomographic paths uncached.

## Expected impact
Model estimate: saves part of the ≈1 ms thread time per particle-iteration listed above, a few % of E-step time on this benchmark at most. Larger with slow storage or without `--preread_images`.

## Gate / tests
- L2 regimes on iteration 2 of a 2-iteration run (the cache needs a warm iteration): preparation timer and RAM used.
- Compare CTF arrays exactly at the cache boundary with caching on/off; exercise changing grids, optics/metadata, fallback, bounded memory, continuation and premultiplication. Test FFT changes separately on updated offsets, normalization and noise-mask cases.

## Links
[[SRC-02-Roadmap|02-Roadmap]] · [[SRC-03-Results|03-Results]] · [[SRC-F26-Particle-Compression|F26-Particle-Compression]] · [[SRC-F24-TensorCore-GEMM-Batching|F24-TensorCore-GEMM-Batching]] · [[SRC-F08-Stream-Syncs|F08-Stream-Syncs]]
