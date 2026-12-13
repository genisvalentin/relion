---
type: "experiment"
id: "EXP-C1-FATBIN"
title: "CUDA 13.2 Turing/Ampere/Ada fatbinary and Ada non-regression"
issues: ["[[C1]]"]
kind: "parity"
test_layer: "L2"
fixture_id: "FIX-BG-L2"
policy_id: "POL-GATES"
execution_state: "complete"
quality_verdict: "pass-scoped-sm89"
performance_verdict: "not-scored"
provenance: "measured"
source_shas: ["3b93b77b6fbde30b6d4094e4713757ed7853a2e7", "e95d08385904a41b9e00f06a4a652f22334ab7fb"]
harness_shas: []
artifact_paths: ["builds/C1-turing-fatbin/source.sha", "builds/C1-turing-fatbin/executables.sha256", "builds/C1-turing-fatbin/relion_refine.cubins", "builds/C1-turing-fatbin/relion_refine_mpi.cubins", "runs/BacklogReview-20261206/build-c1.sh", "runs/BacklogReview-20261206/check-c1-ada.sh", "runs/BacklogReview-20261206/C1-Ada-L2/G3/poses.txt", "runs/BacklogReview-20261206/C1-Ada-L2/G3/compare.json", "runs/BacklogReview-20261206/C1-Ada-L2/L5/poses.txt", "runs/BacklogReview-20261206/C1-Ada-L2/L5/compare.json"]
---

# C1 native fatbinary and Ada non-regression

CUDA 13.2 built `refine` and `refine_mpi` at `e95d0838`. Both executable hashes verified; `cuobjdump --list-elf` listed native `sm_75`, `sm_86` and `sm_89` cubins in both. The host dispatch test passed all 11 cases, including selection of FP32 for Pascal likelihood and for the Turing CC override.

The installed GPU is sm_89. Compared `builds/H14c` (`opt/int12`) with `builds/C1-turing-fatbin` on the 1,000-particle G3 and L5 replays, four threads. G3 used 125 TF32 GEMMs in each arm; L5 forced the BB7 aggregation path with `RELION_BP8=0 RELION_BB7_BPAGG=1`. All four runs returned zero. Each regime had identical poses, shifts and significant counts. Small pmax/LL rounding differences were at the recorded L2 repeat floor, not bitwise equivalence.

| Regime | Max abs Δpmax | Max abs ΔLL | Minimum map FSC |
|---|---:|---:|---:|
| G3 | 0.000121 | 0.000486 | 0.999999993896 |
| L5 | 0.000244 | 0.1 | 0.999999999430 |

No Turing/Ampere launch, Pascal build, or old-GPU scientific qualification is implied by the cubin listing. CUDA 12.x is not installed and CUDA 13.2 cannot target Pascal; actual Pascal/Turing hardware remains necessary for runtime qualification. No performance claim or default promotion.
