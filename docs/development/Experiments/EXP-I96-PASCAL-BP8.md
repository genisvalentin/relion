---
type: "experiment"
id: "EXP-I96-PASCAL-BP8"
title: "Pascal BP8 device code and local-search evidence screen"
issues: ["[[I96]]", "[[I97]]"]
kind: "diagnostic"
test_layer: null
fixture_id: null
policy_id: "POL-GATES"
execution_state: "complete"
quality_verdict: "compile/disassembly and archived evidence only; no new runtime numerical gate"
performance_verdict: "native sm_60 cubins verified; no sm_60 timings; Ada shape split is re-aggregation of existing data"
provenance: "standalone v16 CUDA replay compilation and re-aggregation of saved I86/INT20 logs"
source_shas: ["8f018c20d92e7fe0c6af5e0f30de6bcd22a021cc", "51eaff78b66e61eb691db5d9e5a2af9867900c6d"]
artifact_paths: ["runs/I64/bp8_dacc.cu", "runs/I86/s6/bp8_time6.cu", "runs/I86/s6-r1/bp8_time6.tsv", "runs/INT20/timers-r1/U7-N20T/run.log", "runs/INT20/timers-r1/J12-N20T/run.log"]
---

# Local searches: Pascal build proof and Ada regime split

## Unmodified v16 device code on sm_60

Built two **standalone replay executables**, not `relion_refine_mpi`, in temporary directories outside the testbed. Includes came from the clean v16 checkout `8f018c20d92e7fe0c6af5e0f30de6bcd22a021cc`; no code or testbed files changed. Local CUDA 12.9 V12.9.86 (`toolchains/cuda-12.9.1-glibc241`), `nvcc -O3 --default-stream per-thread -arch=sm_60 -D_CUDA_ENABLED -Xcompiler=-fopenmp -I <v16-tree>`. Built `runs/I86/s6/bp8_time6.cu` with `-lineinfo`, and `runs/I64/bp8_dacc.cu` with `--fmad=false`.

- `cuobjdump -lelf/-res-usage`: native `sm_60` images containing BP8 table and column variants with/without packed entries, and (in the second executable) BP8 inline phase, stock scalar tiled and the double accumulation control. No `MATCH` opcode in the second executable's `sm_60` disassembly; the BB7 template instantiated there compiles its scalar fallback on this target, not warp matching.
- Packed column: **128 registers/thread, 7,712 static shared bytes/block**. With the stock 128-thread tile, dynamic bytes are `T × 128 × 8`. Combined requirement **44,576 B** at T=36 and **60,960 B** at T=52; T=52 does not fit a 48 KiB per-block limit. T=40 fits the byte budget on this build, T=41 does not. Actual launch/occupancy limits still need querying on hardware; a broad/local dispatch must not turn the column limit into a loss of the table/inline fallback.
- Both builds exited 0. Warnings: toolchain's deprecation notice for pre-sm75 offline builds, and a pre-existing unused harness variable in the double-accumulation build. No P100 present here. Did not execute either GPU binary; verified cubins then removed both temporary directories. Cluster CUDA 11.1.105 is not this toolchain: recompile with the actual cluster stack and verify the native image, rather than assuming the newer toolkit artifact will load.
- v16 host dispatch couples BP8 eligibility to the Volta-class BB7 predicate (`src/acc/acc_helper_functions_impl.h:1094–1111`); the scalar scatter inside BP8 uses ordinary CUDA atomics (`src/acc/cuda/cuda_kernels/BP.cuh:1089–1135`) and its significant-pair compaction uses converged ballot/barrier (`:1236–1285`). This distinguishes a conservative **dispatch policy** from a hardware instruction restriction, as anticipated in [[EXP-C1-PASCAL60]]. `RELION_BP8=1` cannot enable BP8 on the shipped Pascal build; enabling BP8 does not require enabling BB7.

## Re-aggregation of existing Ada runs, not fresh wall measurements

The 500 successful J12 isolated BP8 calls in `runs/I86/s6-r1/bp8_time6.tsv` all had 36 shifts; grouped by submitted orientation count `O`, not assumed body identity. Summed existing per-call medians (`tab` vs `colp`, the packed shift column), not wall time:

| Submitted O | Calls | `tab` time share | `tab` ms | `colp` ms | Change |
|---|---:|---:|---:|---:|---:|
| ≤128 | 198 | 2.28% | 143.946 | 151.525 | +5.27% |
| 129–511 | 50 | 4.61% | 291.038 | 283.150 | −2.71% |
| ≥512 | 252 | 93.10% | 5,873.415 | 5,285.577 | −10.01% |

The two endpoints are **BP8 variants on Ada**, not scalar vs BP8 and not proposed Pascal dispatch cutovers. They motivate stratifying any native comparison by orientation/shift shape. Earlier I86 work already ruled out host significant-orientation compaction for the broad head (97.4% retained in v2); do not equate sparse pair lists with few active orientations.

On the later INT20 qualification, J12 used **425 of 763.8 s** (55.6% launch wall) on Ada and was device-bound ([[EXP-INT20-MB]]). This revision is part of v16 ancestry. Re-parsing its historical timed U7 and J12 replays, summing the two followers' `STAGE` elapsed columns and dividing by `accDoExpectationOneParticle(total)` from the same logs (not a wall attribution or additive kernel breakdown):

| Replay | Denominator: summed worker s | Image/CTF prep | Coarse diff² | Fine diff² | Fine weights | wavg + BP + sync |
|---|---:|---:|---:|---:|---:|---:|
| U7 | 56.456 | 50.6% | 3.8% | 2.8% | 13.0% | 6.8% |
| J12 | 1,547.372 | 15.6% | 1.0% | 3.7% | 24.3% | 37.4% |

The fine-weight timer includes copying, stream waits and device selection; neither these numbers nor old J14 traces isolate cost inside the current v16 CUDA path. Host Euler + dense-map scope on J12 is only 0.3% of summed worker time; moving that loop alone is not a high-payoff claim. Separate elapsed API waits, live bytes and GPU kernel busy time before funding a larger shared pipeline change. Native P100 for the current single-body workload remains [[EXP-I81-V16-P100]].
