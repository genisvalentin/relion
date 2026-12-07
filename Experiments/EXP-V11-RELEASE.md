---
type: "experiment"
id: "EXP-V11-RELEASE"
title: "v11 source release and experimental Pascal FP32 GEMM"
issues: ["[[C1]]"]
kind: "comparison"
test_layer: "L3"
fixture_id: "FIX-BG-L3"
policy_id: "POL-GATES"
execution_state: "complete"
quality_verdict: "strict-pass"
performance_verdict: "no-repeatable-gain"
provenance: "measured"
paired_n: 3
wall_delta_pct: -0.15
source_shas: ["bca0d4902e7a69d68285e1650ff2ddab2f587e12", "5897ed9d0039444a38ad37890d32153539950e64", "3701edccc2592562e76692584e1d1fb82933dc52"]
harness_shas: []
artifact_paths: ["runs/Release11/build.sh", "runs/Release11/qualify.sh", "runs/Release11/score.sh", "runs/Release11/check-pascal-option.sh", "builds/V11-Ada/installed.sha256", "builds/V11-Pascal/installed.sha256", "builds/V11-Mixed/executables.sha256", "builds/V11-PascalFlag/executables.sha256", "runs/Release11/qualification/mixed-bb7-sass-retained.txt", "runs/Release11/qualification/comparison.md", "runs/Release11/qualification/fsc-gates.txt", "runs/Release11/pascal-option/g3-jit/run.log"]
---

# v11 source build and dispatch verification

- **Default candidate `5897ed9d`:** standard `Release` build from a Git-free export. Full build and install (including GUI) on CUDA 13.2 `89` and CUDA 12.9 `60`; both refinement targets in the CUDA 12.9 `60;89` build. Verified requested cubins in both refinement executables, no direct cuBLAS dependency in the default Pascal-only build, and `MATCH.ANY` only in the mixed binary's guarded `sm_89` backprojection variants. `75` and `native` configured, and CUDA 13.2 rejected `60` at configure time. CUDA 12.9 used the isolated glibc compatibility copy described in [[05-Test-Environment]]; no toolkit changes are included in the source archive.
- **Default runtime on Ada:** G3/L5 completed on native Ada, native Ada in the mixed build, and Pascal-only PTX JIT. G3 logged batched TF32 on the Ada profiles and no GEMM for the Pascal-default profile. In three alternating n3/j8 FIX-BG-L3 pairs with no `RELION_*` tuning flags, v10 ran in 66.2/66.4/66.6 s and the v11 default candidate in 66.1/66.0/66.5 s. Both finished all 21 expectations. The median wall delta was −0.15% (range −0.60 to −0.15%): no new speedup claimed. All three candidates passed strict FSC vs their paired v10 controls and the pinned reference. The v10 control is a Benchmarking build, so this is a deployment-path comparison, not an isolated code delta. The original wrapper exited without a score receipt; final maps and successful per-run exits were retained and independently re-scored without re-running refine. `gs` was absent, affecting the optional PDF only.
- **Tagged tree `3701edcc`:** final opt-in source was configured with `60` default, `60` opt-in, `60` opt-in plus `A2_BATCH=OFF`, and mixed `60;89` opt-in. Both opt-in `sm_60` executables built and passed checksums. The no-tuning-env G3 Ada PTX-JIT smoke exercised 250 FP32 GEMMs and 1,197 likelihood rescores with no TF32. Host dispatch tests check the Pascal scoring floor without lowering the TF32 or Volta-only floors. The final change leaves the default profile behavior unchanged; the full default and mixed installed-runtime receipts above are from `5897ed9d`, not a new timing claim for the tag. Native Pascal and Turing runtime and Pascal A/B speed remain unmeasured.

![[v11-default-fsc.svg]]
