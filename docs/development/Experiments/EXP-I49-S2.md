---
type: "experiment"
id: "EXP-I49-S2"
title: "I49 S2/S3: lean device reference build, device symmetrisation (bitwise), asynchronous per-iteration map writer (opt/int6)"
issues: ["[[I49]]"]
kind: "comparison"
test_layer: "L3"
fixture_id: "FIX-BG-L3"
policy_id: "POL-GATES"
execution_state: "complete"
quality_verdict: "pass"
performance_verdict: "gain"
provenance: "measured"
source_shas: ["1ef32cd1ae9667d1f7f31dc758a5f895b91e78c2"]
harness_shas: []
artifact_paths: ["runs/I49/s2", "runs/I49/s2.sh", "runs/I49/s2.out"]
---

# I49 S2/S3 — reference build, symmetrisation and writes off the serial path

**Issue:** [[I49]]. Base `opt/int6` @ `0e678133` (v9 + I49 S0/S1, [[EXP-I49-S1]]). Branch `wp/I49-s2` (`src/wt/I49b`) @ `1ef32cd1`, build `builds/I49b`. Script `runs/I49/s2.sh`; output `runs/I49/s2.out`. All arms use the same binary; the base arm sets `RELION_I49_REFBUILD=0 RELION_I49_SYMM=0 RELION_I49_ASYNCWRITE=0`, which is the `opt/int6` @ `0e678133` behaviour.

## What was built

- **Lean device reference build** (`Projector::computeFourierTransformMap`, `MlModel::setFourierTransformMaps`; off with `RELION_I49_REFBUILD=0`). The upstream device path (`do_gpu`, used by followers) is kept, minus three kinds of host work it did not need. (1) The 256³ host pad buffer `Mpad` is no longer zeroed when the device pads. It is zeroed on demand if the memory check drops the device path. (2) The output array is allocated without zeroing, because the device result overwrites every element. (3) The cuFFT plan is cached per (dims, type) per process; each call still provides the work area from its allocator. In addition, single-body models pass `Iref` directly instead of a 134 MB copy. `computeFourierTransformMap(..., keep_input)` copies only when it takes the host gridding path, which modifies its input. The results equal the old device path.
- **Device point-group symmetrisation** (`i49::symmetriseGpu` in `src/acc/cuda/i49_recon.cu`, called from `BackProjector::applyPointGroupSymmetry`; off with `RELION_I49_SYMM=0`; `=2` runs both paths and prints `I49_SYMM_CHECK`). It reproduces the host loop bitwise: same order of operations, `__dmul_rn`/`__dadd_rn` so that nothing contracts to FMA (the host build uses `-ffp-contract=off`), and the same floor and conjugation rules. It falls back to the host loop on any out-of-box sample, single precision, no device on the rank, or too little free memory.
- **Asynchronous writer for per-iteration half maps** (`src/i49_writer.h`; off with `RELION_I49_ASYNCWRITE=0`). The main thread still copies the map, then queues it for one background thread. `MlOptimiser::write` flushes the queue on entry and `iterate()` flushes it on exit. Final and joined maps are written synchronously. The same `Image::write` call produces the files; they match a synchronous write except for the MRC label, which stores the write time (header bytes 224–1023). The byte check followed in [[EXP-I49-S4]].
- Write-stage timers (`W:` scopes) on the `RELION_MSTEP_TIMERS` registry.

## Results

**Exactness.** Symmetrisation check run (BG L3, D2, 21 calls per follower): `data_mismatch=0`, `weight_mismatch=0` on both followers (bitwise). All 42 per-iteration half maps were present in every arm, each 67,109,888 bytes. L2, same binary, base vs candidate:

| regime | poses / offsets | ΔLL max | written map max rel diff (bit-identical voxels) |
|---|---|---|---|
| G3 | identical (shift diff 0) | 4.9e-4 | 2.3e-6 (84.6%) |
| RE2 | identical | 4.5e-5 | 5.2e-7 (77.1%) |

These are the float floor of the atomic back-projection; S1's on/off pairs gave the same figures.

**FIX-BG-L3, same binary, one session, AC (ABBA):**

| arm | wall s | gate vs base-1 (Δ0.143 / Δ0.5 Å) |
|---|---|---|
| base-1 | 110.9 | — |
| cand-1 | 105.1 | +0.003 / +0.000, pass, strict pass |
| cand-2 | 104.7 | +0.002 / +0.001, pass, strict pass |
| base-2 | 110.9 | +0.001 / −0.000 (repeat spread) |

**−6.0 s (−5.4%)**, with a spread of 0.4 s. Against the pinned v1 baseline the candidate arms give −0.0004 / −0.0008 Å and −0.0010 / −0.0001 Å (pass, strict).

**Serial-phase timers (candidate, rank 1, per run; S1 figures in brackets):** `setFourierTransformMaps` 2.24 s [4.8]; `applyPointGroupSymmetry` 1.51 s [2.5], i.e. 72 ms per call, dominated by H2D/D2H of the BP arrays; writes 1.66 s [4.2], of which 1.38 s is the map copy that remains on the critical path; `expectationSetup` 2.67 s; maximization 3.77 s (chain 2.65 s); `compareTwoHalves` 1.38 s; solvent flattening 0.62 s; particle loop (`expectationSomeParticles`) 80.2 s.

**Still in the reference build (2.24 s):** `INIT1` 1.48 s. This covers the SysV semaphore that serialises the two followers' builds on one device, the ~600 MB per-call allocator, and the 134 MB pageable H2D of the map. Also `FAUX` 0.43 s and `INIT2` 0.26 s. The S2 bar from the issue (≤ 0.05 s per iteration, no `getMdlData`/texture re-upload) is **not met**, because the volumes still cross the host. That needs the device-resident chain (BP accumulator → symmetrise → reconstruct → reference build), deferred to a later slice.

## Decision

Accept. `opt/int6` fast-forwarded to `1ef32cd1`; `builds/I49b` is tree-identical. Transfer runs (TRPV5, RIB) at the next release.
