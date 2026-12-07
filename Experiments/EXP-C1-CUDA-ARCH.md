---
type: "experiment"
id: "EXP-C1-CUDA-ARCH"
title: "CUDA_ARCH build matrix and per-image BB7 dispatch"
issues: ["[[C1]]"]
kind: "parity"
test_layer: "L2"
fixture_id: "FIX-BG-L2"
policy_id: "POL-GATES"
execution_state: "complete"
quality_verdict: "pass-scoped-sm89"
performance_verdict: "not-scored"
provenance: "measured"
source_shas: ["b779f5978ae3b56de4e4c58f8e43870c0913c66f", "1bd14961adbfaf16e753a5fa76cb8593ec4be9eb"]
harness_shas: []
artifact_paths: ["runs/C1/stage-cuda-12.py", "runs/C1/prepare-glibc241.py", "runs/C1/build-matrix-entry.sh", "runs/C1/check-bb7-codegen.py", "runs/C1/check-matrix-ada.sh", "builds/C1Arch-CUDA12/cmake.log", "builds/C1Arch-CUDA12-native/source.sha", "builds/C1Arch-CUDA12-native/executables.sha256", "builds/C1Arch-CUDA13/source.sha", "builds/C1Arch-CUDA13/executables.sha256", "runs/C1/ada-matrix/bb7-cuda12.txt", "runs/C1/ada-matrix/bb7-cuda13.txt", "runs/C1/ada-matrix/summary.txt", "runs/C1/ada-matrix/G3/legacy/ldd.txt"]
---

# `CUDA_ARCH` build matrix and per-image BB7 dispatch

`wp/C1-cuda-arch` (`1bd14961`) built `relion_refine` and `relion_refine_mpi` with native cubins for **sm_60/61/75** (CUDA 12.9.1) and **sm_75/86/89** (CUDA 13.2), from `CUDA_ARCH` alone. CUDA 13.2 rejects `60`, `61-real` and `60-virtual` during configuration; the supported `75-real;89-virtual` request generated only the intended SASS and PTX flags respectively. Before the CMake change, `60` configured successfully on CUDA 13.2 and would only fail at build time. The CUDA 12.9.1 compile used the isolated testbed glibc 2.41 header-compatibility copy described in [[05-Test-Environment#CUDA architecture build matrix|Test Environment]]; no stock headers or CUDA library binaries were changed.

`cuobjdump` disassembly covers four BB7 entry points (two variants × scalar/aggregate) per target in **both** executables. Both sm_60 and sm_61 emit scalar atomics without `MATCH.ANY`, even for the aggregation template; sm_75/86/89 retain `MATCH.ANY` only in the aggregation template. The 11 host dispatch tests passed with both sets of toolkit headers, covering FP32 fallback below Ampere and preservation of the independent likelihood rescoring policy.

Ada G3/L5 passed against the H15 base, on the CUDA 13.2 build with PTX JIT disabled and on the CUDA 12.9.1 build via PTX JIT. All four comparisons matched poses and significant-sample counts for 1,000 particles each. Minimum map FSC across the four comparisons was 0.999999993825. G3 logged 125 TF32 GEMMs in all three arms, including the legacy-target build running on an actual Ada card: host dispatch follows the device, not the build target. L5 explicitly forced BB7 with `RELION_BP8=0 RELION_BB7_BPAGG=1`. No Pascal/Turing hardware runs, no legacy-GPU FSC or timing claims, and no release tag change.
