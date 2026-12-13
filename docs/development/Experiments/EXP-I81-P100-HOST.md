---
type: "experiment"
id: "EXP-I81-P100-HOST"
title: "Haswell/P100 cluster observation and tagged-v11 host-path review"
issues: ["[[I81]]", "[[I82]]", "[[I83]]", "[[I84]]", "[[I85]]"]
kind: "diagnostic"
test_layer: null
fixture_id: null
policy_id: "POL-GATES"
source_shas: ["3701edccc2592562e76692584e1d1fb82933dc52"]
execution_state: "complete"
quality_verdict: "not tested; no paired scientific outputs supplied"
performance_verdict: "user-reported similar iteration time; no controlled performance claim"
provenance: "User-reported cluster observation; static source review of relion-opt-v11 at 3701edccc2592562e76692584e1d1fb82933dc52 and local Pascal CMake caches; no paired logs or native GPU traces available"
artifact_paths: []
---

# Haswell/P100 host-path audit

## Observation and limits

The user reported approximately **25% GPU utilization with GEMM**, **50% without**, and roughly equal iteration times on their cluster. The earlier node description is a 40-core Xeon Haswell node with four P100s. The exact source and binary identities, native dispatch, telemetry metric/sampling interval, iteration IDs/geometry, rank/core layout and per-phase wall times for this pair were not supplied. Do not assign the pair to an older log or assume the two arms started at the same checkpoint. Lower sampled activity with no wall-time change is consistent with a bottleneck outside coarse scoring; it does not identify a busy CPU loop, and may hide extra GEMM staging/rescore, launch/sync gaps, MPI/rank tails, I/O or a non-overlapped M-step. [[I81]] owns native attribution.

## Reviewed candidates (not measured here)

| Cut | Tagged-v11 evidence | What to test |
|---|---|---|
| CPU fine-job setup | `src/acc/acc_helper_functions_impl.h:28–101,268–294`, `src/acc/acc_ml_optimiser_impl.h:2071–2157` | Ordered sparse mask decoding first; scalar word scan vs AVX2 bitmap when the actual mask widths and densities justify it. [[I82]] |
| Coarse-to-fine handoff | `src/acc/acc_ml_optimiser_impl.h:2885–2910,3385–3416,3564–3613` | Mask is already built on GPU; do not port thresholding again. Test whether stable compaction removes a device/host/device handoff without moving it to collection. [[I83]] |
| CTF producer | `src/acc/acc_ml_optimiser_impl.h:1084–1144,1162–1176`, `src/ctf.cpp:394–443`, `src/ctf.h:184–233` | Screen resident CTF generation on material cache misses; do not add GPU work for CPU cache hits blindly. [[I84]] |
| Inverse-noise prep | `src/ml_optimiser.cpp:7050–7130`, `src/acc/acc_ml_optimiser_impl.h:44–68,1385,1828,3306–3313` | Exploit optics/grid/model invariance before SIMD; distinct DC policies and live noise epochs. [[I85]] |

## What is already done and what to defer

- `CMakeLists.txt:343–355` defaults to `-march=x86-64-v3 -ffp-contract=off` for C/C++ and nvcc host compilation; both local Pascal caches show `CUDA_ARCH=60` and those host settings. Check the actual deployed build before proposing a compiler-only win. `-march=haswell` is an optional comparison for a compatible pinned compiler, not a new optimization and not a reason to enable global fast-math or contraction. [[EXP-I55]] was an earlier, non-P100 comparison, not a cluster result.
- `src/acc/cuda/architecture_policy.h:18–37` and `src/acc/cuda/a2_batch_driver.cuh:883–891` separate Pascal FP32 opt-in, newer-generation paths and likelihood rescoring. Keep rescoring and match runtime path engagement. A profile from the local Ada host cannot resolve their P100 crossover ([[C1]]).
- Device masking/translation and FFT are already on ordinary CUDA paths; H7-S10 skips large host Fourier copies where eligible (`src/acc/acc_ml_optimiser_impl.h:33–41`, `src/acc/utilities_impl.h:374–444`). Odd Zernike/multiple MTF fall back; if optics-related prep dominates and those modes actually occur, revisit device phase/MTF with matching precision, using `src/jaz/single_particle/obs_model.cpp:528–566,598–622` as the oracle. Multiple optics groups alone do not establish engagement. Multi-body resident inputs and ordered subtraction are already owned by [[I68]] and [[I72]], not duplicated here.
- Use existing prior, allocator, and host-wait owners ([[H5]], [[H8]], [[H11]]) if native stacks point there. Waits caused by serialized ranks, slow reads or MPI/reconstruction tails cannot be fixed by a broad SIMD rewrite. Do not infer that backprojection is unimportant in a different regime or move more work to GPU without a measured margin in that phase.

## Verification scope

The audit inspected the clean v11 source, existing closed/parked notes and local Pascal CMake metadata. No RELION source or defaults changed; no native Haswell/P100 timing or science run was performed. The local runtime has Ada `sm_89`, so an Ada run would be diagnostic only and would not close [[I81]].
