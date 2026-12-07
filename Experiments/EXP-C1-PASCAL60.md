---
type: "experiment"
id: "EXP-C1-PASCAL60"
title: "CUDA 12 native sm_60 build and Pascal-only dispatch"
issues: ["[[C1]]"]
kind: "parity"
test_layer: "L2"
fixture_id: "FIX-BG-L2"
policy_id: "POL-GATES"
execution_state: "complete"
quality_verdict: "pass-ada-dispatch-smoke"
performance_verdict: "not-scored"
provenance: "measured"
source_shas: ["5c97e59f0d10f55a23c823b238a11bd821b03470"]
harness_shas: []
artifact_paths: ["runs/C1/build-compat-entry.sh", "runs/C1/check-pascal-compat-ada.sh", "runs/C1/trace-pascal-backproject.sh", "builds/C1-Pascal60/source.tree", "builds/C1-Pascal60/executables.sha256", "builds/C1-Mixed60-89/source.tree", "builds/C1-Mixed60-89/executables.sha256", "runs/C1/pascal-compat-ada/pascal-sass.txt", "runs/C1/pascal-compat-ada/mixed-sass.txt", "runs/C1/pascal-compat-ada/summary.txt", "runs/C1/pascal-backproject-ada-trace/backproject-kernels.txt"]
---

# CUDA 12.9.1 native sm_60 build

Both `relion_refine` and `relion_refine_mpi` were built on Git tree `f795d1578edeb7839c375722c0514df873d731eb` from `CUDA_ARCH=60` (`builds/C1-Pascal60`) and `CUDA_ARCH=60;89` (`builds/C1-Mixed60-89`), using the isolated CUDA 12.9.1 toolkit copy in [[05-Test-Environment#CUDA architecture build matrix]]. Both host dispatch test variants and executable hash checks passed in each build. Both Pascal-only executables contain only `sm_60` native cubins and link ordinary cuBLAS GEMM without direct `cublasLt*` imports. BB7 disassembly confirms scalar atomics and zero `MATCH.ANY` on `sm_60`, independently of the build-wide policy. The mixed image still emits `MATCH.ANY` in its `sm_89` aggregation variants.

The source inventory found no other instruction requiring hardware newer than `sm_60` in the inspected accelerator call sites. BB7 warp matching and TF32 are hardware restrictions; leaving A7 tuning and BP8 off is a conservative compatibility policy, not a claim that CUDA 12 cuBLASLt or the BP8 ISA cannot run on Pascal. The I49 warp barrier is in a converged full-warp loop, and the double atomic helper already has its own `__CUDA_ARCH__` guard.

On **Ada**, the Pascal-only binary ran via PTX JIT. Enabling all guarded features explicitly did not trigger TF32 or A7 tuning. G3 kept A2 active (250 FP32 GEMMs and 1,197 likelihood rescores in either arm). G3 and L5 matched all 1,000 poses and significant-sample counts; minimum map FSCs were 0.999999993877 and 0.999999999451. A separate L5 CUDA trace with both backprojection optimisations requested counted 1,000 scalar tiled launches and zero BP8 or aggregation-variant launches. The mixed build ran its native `sm_89` image (PTX JIT disabled) and still issued 125 TF32 GEMMs in G3.

Offline package: `/workspace/projects/c1-offline/C1-Pascal60-f795d157.tar.gz` (SHA-256 `550808f3aaae3e859b5c7f5f9f286fa300c0fd36db0fc9669d75c8dc6db77c44`). The archive includes both `sm_60` executables, their checksums, the exact source tree, and stock CUDA 12 rebuild instructions. The embedded binaries and archive manifest verified. No native Pascal result, legacy-GPU performance claim, or release change.
