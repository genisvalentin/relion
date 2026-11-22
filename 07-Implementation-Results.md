# 07 — Implementation results (phase "max speed, resolution must match")

**Result: 601 s → 137 s = 4.39× end-to-end** on the beta-galactosidase auto-refine benchmark (4501 particles, box 256, D2, job019 flags with `--pad 1`, RTX 2000 Ada Laptop 8 GB, 20 CPUs). The final resolution matches the baseline.

- Code: local git tag `relion-opt-v1` (branch `opt/int2`) in `/opt/relion-opt-tools/testbed/src/relion`; build `testbed/builds/INT2-bench`.
- Recipe: `testbed/run_fast_refine.sh`.
- Full ledger: [[_results/BACKLOG]].

## Acceptance rule
Postprocess with the job020 mask. A run "matches" if:
- masked FSC 0.143 is within 0.02 Å of the baseline;
- masked FSC 0.5 is within 0.02 Å of the baseline;
- mean corrected FSC over shells 60–120 is within 0.005.

Two baseline runs differed by 0.4 % in wall time and 3e-5 in mean FSC.

| | wall s | masked 0.143 | masked 0.5 | mean FSC |
|---|---|---|---|---|
| baseline (2 runs) | 601.2 / 603.4 | 3.0087 / 3.0103 | 3.4951 / 3.4938 | 0.49726 / 0.49723 |
| **relion-opt-v1 (2 runs)** | **137.0 / 137.1** | 3.0184 / 3.0186 | 3.4875 / 3.4865 | 0.50055 / 0.50074 |

## Cumulative contributions (measured on L3, one change at a time)
| step | wall s | cumulative speedup | type |
|---|---|---|---|
| baseline | 601 | 1.00× | — |
| schedule flags `--maximum_angular_sampling 0.5 --auto_resol_angles` | 376 | 1.60× | flag shortcut |
| Q0 CUDA event pool + j8 | 357 | 1.68× | code |
| CUDA MPS daemon (followers' kernels overlap) | 266 | 2.26× | ops |
| 4 followers per GPU (n5 j4) | 200 | 3.01× | ops |
| Q5 sync removal + H1 parallel accuracy estimate + K2 BP/wavg kernels + `--maxsig 100` | 181* | 3.31× | code + flag |
| K1 coarse diff2 kernel | 167 | 3.60× | code |
| H2 fast local-search prior selection | **137** | **4.39×** | code |

\*measured under load; not re-timed separately.

Particle-loop (E-step) time over the whole run: 504 s → 99.8 s (5.05×).

## Code work packages (all bitwise- or noise-floor-equivalent, each with an env switch back to the original)
| WP | what | measured gain | check |
|---|---|---|---|
| Q0 | per-device pool of recycled `cudaEventDisableTiming` events for allocator deferred frees | L5 E-step j8 −13 % | identical |
| Q5 | −46 syncs per particle: same-stream syncs removed, cross-stream event fork/join, reduction scalars kept on the device, dead D2H copy removed | L4 −5 %, L5 −1.3 % | identical poses |
| H1 | OpenMP `calculateExpectedAngularErrors` with a thread-private glibc `random_r` replica | small | deterministic |
| K2 | pixel-tiled `backproject3D` and `wavg` (the old kernels ran 8–48 blocks on 24 SMs) | kernels 13–44×; L5 E −14 % | FSC 0.9999999993 |
| K1 | register-tiled coarse diff2 (precomputed translated images, 48-orientation blocks, pipelined float2 texture) | kernel G3 1.6×, L5 8.9×; G3 E −33 % | max rel diff2 1e-6 |
| H2 | `selectOrientationsWithNonZeroPriorProbability`: cached direction and symmetry-mate vectors, no per-direction allocations | L5 E −27 %; late local L3 iterations 14 → 7 s | identical |

## Tried and rejected / parked (measured)
- `--maximum_angular_sampling 1.0`: 1.75–2.09×, but FSC 0.5 is 0.04 Å worse. **Fail.**
- `--auto_ignore_angles`: local refinement converges prematurely. **Fail.**
- D1 subset warm-start: three variants.
  - Without a full-data catch-up pass, quality is lost: masked resolution down to 3.17 Å.
  - With the catch-up, it passes but is slower on 4501 particles.
  - Expected to pay only at ≥50k particles. **Parked.**
- `--auto_local_healpix_order 3`: 126 s (4.76×), within the rule but mean FSC −0.006 vs v1. **"Aggressive" profile only.**
- F1 multithreaded FFTW: no gain; the per-iteration overhead is not FFT-bound.
- K1b projection library: G3 kernel FP32 1.13×, no end-to-end gain. FP16 flips 1 of 1000 particles. **Parked** for global-heavy jobs.
- 7 ranks instead of 5: same wall time (GPU saturated).

## Where the remaining 137 s goes
- startup 6 s;
- particle loops 78 s (two order-3 global iterations ≈26 s; local iterations ≈7 s each);
- **fixed per-iteration overhead ≈38 s** (setup 7, accuracy 8.5, M-step 12, I/O + MPI 4.5, plus barriers);
- final Nyquist iteration 14 s.

The fixed overhead does not scale with particle count. On production datasets (10⁵ particles) the particle loop dominates, so the end-to-end gain should approach the measured 5× particle-loop speedup plus the schedule gain (1.6× fewer or cheaper iterations) — **an estimate, not measured.**

## What it would take to go further (next work packages, in order of expected value)
1. **Per-iteration fixed overhead (≈28 %):**
   - GPU M-step (T1: cuFFT reconstruct, volume resident on the GPU);
   - overlap the reference FT and projector upload with the previous M-step;
   - accuracy estimation on the GPU or only every second iteration.
2. **Batched multi-particle E-step + tensor-core GEMM (cluster A):** needed once the per-particle kernels are at their floor. K1 G3 is at the FMA/shared-memory floor (~2.7 ms).
3. **Remaining Q5 items:** pinned buffers, persistent workspace.
4. **Q6:** cache of the particle FT/CTF.
5. **Validation on a larger dataset (L3b)** and on a datacenter GPU; ncu counters needed (`NVreg_RestrictProfilingToAdminUsers=0`).
