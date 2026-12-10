---
type: "experiment"
id: "EXP-I95-PROBE"
title: "CPU probes of 3D classification without alignment on FIX-RIB-CLS; I93-S1 FFTW cleanup crash and its fix (opt/int24)"
issues: ["[[I95]]", "[[I93]]"]
kind: "diagnostic"
test_layer: "L3"
fixture_id: "FIX-RIB-MB6K"
policy_id: "POL-INTEGRATION"
execution_state: "complete"
quality_verdict: "S1 fix: overlapped initial low-pass bitwise identical (CPU 95.6 M voxels, BG 16.8 M voxels); iteration-0 model STARs identical serial vs overlap; BG L3 strict FSC PASS vs pinned and same-session native"
performance_verdict: "classification probe: native 24-26 s/iteration, opt/int24 CPU 18-19 s/iteration, of which projector set-up 6.9 s, particle loop 3.0 s, M-step 7.2 s; opt/int24 BG L3 58.5 s with the S1 check mode on (no speed claim)"
provenance: "measured"
source_shas: ["80eba3245c9080066f8c47a33490470d3edbbe7a", "9aa02d00b8fd965dd08b71bf8d40ba91f1e9f789"]
artifact_paths: ["fixtures/RIBCLS.sh", "runs/I95/p2.sh", "runs/I95/p2.out", "runs/I95/p2/NAT.log", "runs/I95/p2/F.log", "runs/I95/p2/FC.log", "runs/I95/p2/F0.log", "runs/I95/build-I93i.out", "runs/I93/q14.sh", "runs/I93/q14.out"]
---

# CPU classification probes and the I93-S1 crash

## FIX-RIB-CLS

`fixtures/RIBCLS.sh` defines the fixture:
- **Inputs:** [[FIX-RIB-MB6K]] v3 particles (`runs/I62/fixture-288-r2/particles.star`: 6,000 images at 288 px and 1.675 Å/px, with consensus poses, offsets and CTF), `reference.mrc`, and the user's LSU body mask `mask_lsu.mrc` as `--solvent_mask`. `inputs.sha256` verified.
- **Arguments:** `--skip_align --K 4 --tau2_fudge 4 --iter 25 --ini_high 20 --pad 2 --ctf --zero_mask --flatten_solvent --particle_diameter 360 --sym C1 --norm --scale --random_seed 9500 --pool 30 --dont_combine_weights_via_disc`, n3/j8.
- **No GPU:** RELION prints "WARNING: you cannot use accelerators (like the GPU) when skipping alignments" and runs on the CPU (`src/ml_optimiser.cpp:2093–2101`).

## The I93-S1 crash

The first probe on `opt/int23` (`builds/I93g`) died in under 7 s with exit 139. Rank 1 segfaulted in `fftw_destroy_plan`, called from `FourierTransformer::setReal` ← `initialLowPassFilterReferences` ← `initialiseReferences` on I93-S1's overlap thread (frames resolved with `addr2line`).

**Cause.** The noise estimation running at the same time ends with `FourierTransformer::cleanup()` (`ml_optimiser.cpp:3170`, and I59's parallel version at `:3295`). That calls the planner-wide `fftw_cleanup()`, which per FFTW's documentation makes every existing plan undefined, including the other thread's. Plan creation and destruction are serialised by `#pragma omp critical(FourierTransformer_fftw_plan)`, but `fftw_cleanup()` is not, and serialising it would still leave the other thread's plans invalid.
- The CPU path hit it every time.
- GPU runs reach the same code. The race never fired in about 100 runs, but it was latent there too.
- No release is affected: S1 first entered `opt/int22`.

**Fix** (`80eba324` on `wp/I93`; `opt/int24`, build `builds/I93i`):
- `relionFftwCleanupHold()` / `relionFftwCleanupRelease()` in `src/fftw.cpp`. While a hold is active, `FourierTransformer::cleanup()` only clears its own object and defers `fftw_cleanup()`. Releasing the last hold runs the deferred cleanup, inside the planner's critical section.
- I93-S1 takes the hold around its overlap.
- This is memory housekeeping only.

**Checks** (`runs/I95/p2`, 2 iterations each):

| arm | setting | exit | wall (s) |
|---|---|---|---:|
| F | overlap (default) | 0 | 44.1 |
| FC | `RELION_I93_INITOVL=2`, overlap plus bitwise check | 0 | 46.7 |
| F0 | serial | 0 | — |

- **FC check:** the overlapped low-pass matched the serial one in all 95,551,488 voxels.
- **Iteration-0 model STARs:** F0, F and FC are identical except for the file paths.
- **Later iterations:** the CPU path is not run-to-run deterministic with threads (weighted sums accumulate in thread order). At iteration 2, the two identical overlap runs F and FC already differ in 440 of 5,694 model values (largest relative difference 0.11), and serial vs overlap in 467. Same magnitude, so the order of execution adds nothing.

**Beta-gal qualification** (`runs/I93/q14`, one L3 run as the budget allows, `RELION_I93_INITOVL=2`):
- 58.5 s, exit 0; low-pass bitwise check passed (16,777,216 voxels).
- Masked 0.143 / 0.5 crossings 3.0064 / 3.4944 Å.
- Strict PASS against the pinned baseline (Δ −0.002 / −0.001 Å) and against the same-session native NAT.1 (Δ +0.006 / −0.007 Å).
- The check mode re-runs the low-pass serially, so this wall carries no speed claim.
- **Result:** `opt/int24` = `opt/int23` + this fix replaces `opt/int23` as the candidate.

## Classification phase split

**Per iteration** (2-iteration probes; per-iteration values from optimiser-STAR mtimes):

| build | it1 (s) | it2 (s) |
|---|---:|---:|
| native master (`builds/NAT-master`) | 24 | 26 |
| `opt/int24` on the CPU | 18 | 19 |

The `opt/int24` gain comes from earlier host-side changes on the CPU path.

**`opt/int24` timers** (F arm, per iteration, follower ranks):

| phase | s | note |
|---|---:|---|
| `setFourierTransformMaps` | 6.9 | four classes, projector build on the padded grid |
| `expectationSomeParticles` | 3.0 | 6,000 particles on 2 followers × 8 threads |
| `maximization()` | 7.2 | four class reconstructions at `--pad 2` |
| model write | 0.5 | |
| `solventFlatten` | 0.26 | |
| `combineAllWeightedSums` | 0.25 | |

- The leader spends 7.0 s per iteration in "barrier after set-up", waiting for the followers' projector build.
- **Reading:** on this 6k fixture, volume work is about 75% of the iteration and does not depend on the particle count. The particle loop scales with it: about 8 ms of thread time per particle at K = 4.
- **Plan:** [[I95]] Phase 1 targets the volume work with existing GPU code; Phase 2 targets the particle loop.
