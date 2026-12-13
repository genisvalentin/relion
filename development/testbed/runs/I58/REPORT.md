# I58 — opt-in pinned staging of per-particle host<->device copies (RELION_PIN_STAGE=1)

Branch `wp/I58-pin-stage` (worktree `src/wt/I58`), base `opt/int3` @ 54e2dc7c.
Measured commit **13ca2f56d305a3fea1a82cda343ded43ad19d22d** (build `builds/I58`, relion_refine sha256 34fff9af…, relion_refine_mpi 5c3c40ac…).
First screen on 55a83bb2 (same design, h2d/d2h had external linkage) under `screen-55a83bb/`, `nsys-55a83bb/`.

## Call sites (RL5, head build A2k, LD_PRELOAD census `census-RL5/sites.tsv`, function-level; inlined AccPtr frames)
| kind | call site (AccPtr path) | calls/particle | bytes/particle | sizes |
|---|---|---|---|---|
| H2D | storeWeightedSums (wavg/BP inputs: Fimg/ctf/weights etc.) | 8 | 670,249 | 441792, 220896, small |
| H2D | AccUtilities::TranslateAndNormCorrect (`temp.cpToDevice()`, real-space image, utilities_impl.h:389) | 1 | 518,400 | 518400 (360² float) |
| H2D | getAllSquaredDifferencesFine (fine diff2 inputs) | 9 | 360,140 | 110448 ×3, small |
| H2D | getAllSquaredDifferencesCoarse | 3 | 237,852 | 158400, 79200, small |
| D2H | normalizeAndTransformImage (Fourier readback in getFourierTransformsAndCtfs) | 2 | 441,792 | 220896 ×2 |
| D2H | storeWeightedSums | 3 | 331,620 | 331352, small |
| D2H/H2D | convertAllSquaredDifferencesToWeights, AccProjectorPlan::setup, small readbacks | ~23 | ~3 KB | < 1 KB |
Totals: H2D 2.16 MB/particle, D2H 0.96 MB/particle (setup: projector 373 MB H2D, backprojector readbacks — one-off, excluded by the 16 MiB cap).

## Design
`src/acc/cuda/pin_stage.h`, hooked into the two CUDA copy funnels (`CudaShortcuts::cpyHostToDevice/cpyDeviceToHost(...,stream)`, `cudaCpyHostToDevice/cudaCpyDeviceToHost(...,stream)`) used by every AccPtr cpToDevice/cpToHost. Off (default) = one cached-bool test, then the original cudaMemcpyAsync.
- Per-(thread, device) arena, registered globally; slots `cudaHostAlloc(Portable)`, power-of-two growth, freed by `PinStage::releaseAll()` at the end of each expectation (after workers joined; serial + MPI follower).
- H2D: memcpy source→pinned slot, cudaMemcpyAsync slot→device on the caller's stream, cudaEventRecord; FIFO ring of ≤16 slots, slot reused only after its event completed (query, else sync). Source never referenced after return (same contract as pageable H2D).
- D2H: cudaMemcpyAsync device→pinned slot, cudaStreamSynchronize(stream), memcpy→destination before return. Pageable D2H already returns only after completion, so the destination is valid exactly when it was before; no call-site changes needed.
- Engages for 32 KiB ≤ bytes ≤ 16 MiB (`RELION_PIN_STAGE_MIN/MAX`); allocation failure → permanent pageable fallback. h2d/d2h have internal linkage so each TU keeps its `--default-stream per-thread` mode.
- Engagement (RL5, PIN_STAGE_STATS): 8 H2D + 3 D2H staged per particle, 0 fallbacks, 0 slot waits, ~11 MB pinned total.

## Gate (same binary 13ca2f56, `gate/`, 3 interleaved repeats, j4, sub1000)
| check | L5 | RL5 | G3 |
|---|---|---|---|
| data.star off-vs-on (non-noisy cols) | identical (36 pairs) | NrOfSignificantSamples ≤1 particle in 10/36 pairs; off-off 5/15, on-on 5/15 (same floor) | identical |
| map FSC off-vs-on (min over shells) | 0.999999999 (off-off same) | 0.999999991 (off-off same) | 0.999999994 (off-off same) |
| E-step median off → on | 0.962 → 0.934 s (−2.9%) | 1.670 → 1.660 s (−0.6%) | 2.535 → 2.581 s (+1.8%) |
| ranges off / on | 0.934–1.042 / 0.928–0.990 (overlap) | 1.657–1.677 / 1.648–1.666 (overlap) | 2.512–2.538 / 2.494–2.743 (overlap) |
| screen 55a83bb (same design) | −0.7% | +1.5% | +4.6% (overlap) |
| MPI n=3 G3 on (`mpi-G3-on`) | | | completes, EXIT 0, both followers staged |
Speed gate (≥5% faster with non-overlapping ranges on L5 and RL5): **FAIL**. Correctness gate: **PASS**.

## nsys (`nsys/summary.txt`, `nsys/per_particle_pageable.txt`; traced, single process)
| | RL5 off | RL5 on | L5 off | L5 on |
|---|---|---|---|---|
| pageable H2D bytes, per-particle path (<16 MiB) | 100% | 2.7% (calls 75.8%: small copies) | 100% | 4.2% |
| pageable D2H bytes, per-particle path | 100% | 0.3% | 100% | 7.1% |
| cudaMemcpyAsync API ms (share of CUDA API) | 1184 (63%) | 572 (34%) | 728 (57%) | 382 (32%) |
| cudaStreamSynchronize API ms | ~7 | 442 | ~7 | 272 |
| total CUDA API ms | 1875 | 1686 | 1281 | 1180 |
Why no gain: large pageable H2D already ran at host-memcpy speed (518400 B in 32 µs API ≈ 16 GB/s); staging moves that memcpy, it does not remove it. Large D2H API time is mostly waiting for upstream kernels; it moves into cudaStreamSynchronize (RL5: −428 ms D2H API, +435 ms sync). Upper bound for any transfer-path change on the large copies (RL5 off): large-H2D API 198.5 ms + large-D2H non-wait ≤ ~35 ms thread time ≈ 58 ms wall at j4 ≈ 3.5% of a 1.67 s E-step (traced, so inflated) — below the 5% gate even if eliminated entirely. Pinned-at-source AccPtr allocation would only remove the host memcpy part of that bound.

## Verdict: STOP (park). Correctness clean; no E-step gain beyond spread on L5/RL5; G3 not improved.
Risks if ever revived: pinned slots per thread grow to the largest staged copy (≤16 MiB cap); D2H adds an explicit stream sync per staged copy (same blocking as pageable); copies issued after the last releaseAll of a run leak to process exit.
