---
tags: [relion, backlog]
---
# 04 — Backlog: issues, requested fixes, completed fixes

Codes: **I-nn** = issue. Status: OPEN · FIXED · MITIGATED · INFO.
Work packages (Q/K/H/T/A/…) are tracked in [[02-Roadmap]]; measured results are in [[03-Results]].

## Open
| code | issue | where | next step |
|---|---|---|---|
| I07 | M0 offline harness: per-particle posterior concentration does not rank-correlate with RELION (Spearman −0.05). The median pmax matches (0.35 vs 0.44) and poses match (98 % within one step). | `phaseM/h0` relative to testbed root (historical directory name; H0 harness; M-gate definitions: [[05-Test-Environment]]) | Check the final-iteration reference, norm/scale correction, translation oversampling, and priors centred on the previous pose. Required before per-particle M1/M2 claims. |
| I21 | General L1 replay does not yet cover fine diff2, weight conversion, or BP/wavg; current validated capture is coarse diff2 only | `testbed/l1bench/`, source branch `wp/L1-capture` | Add stage capture only for the next targeted kernel; retain per-call geometry and same-run golden output. Current G3/L5 slice passes at ≤1e-4 relative error. |
| I22 | F24/F25 specialization policy reviewed; production shape coverage, native target tuning and graph resource lifetime are unverified | [[F24-TensorCore-GEMM-Batching]] · [[F25-Specialization-Fusion-Graphs]] | Log actual per-stage shapes during A2; promote bounded native AOT at A7 only after L1/L2 gates and cold/warm L3 wall-time benefit. Keep generic fallback; require independent graph and optional JIT evidence. |
| I23 | A1 passed live K1 FP32 parity and G3/L5 L2; integrated offline replay and wider score-consumer coverage remain unverified | `wp/A1-fp32`, [[F24-TensorCore-GEMM-Batching]] | Keep opt-in; qualify integrated offline replay, near ties, zero oversampling and wider modes before promoting. Existing legacy L1 is not integrated replay. |
| I26 | Aggressive schedule variants can pass the 0.10 Å resolution gate while losing measurable mean FSC; transfer beyond beta-gal is unverified | S1/S2/D2, [[03-Results]] | Record both FSC crossings and the strict/relaxed verdict. First scoped post-CC cap L3 pair passes both gates. CUDA MPI continuation and explicit overrides verified (`b964494a`); CPU path not runtime-tested. Sweep complete: 0.5° passed both gates; 1.0° was faster and passed 0.10 Å but failed historical strict quality. Replication complete (`runs/S1S2-repeat.DlkHS6`): 0.5° median 181.0 s, 1.0° median 169.0 s. All meet 0.10 Å, but all 1.0° runs fail strict. Second dataset: TRPV5–CaM (EMPIAR-10256 / EMD-0607), C1. All 51 stacks and converted optics/halfsets verified. 50 Å start completed, but never sampled more finely than 1.875° and cannot discriminate the 0.5°/1.0° limits. TRPV5 is retired as the transfer fixture at user direction. The user accepted the 30k EMPIAR-10028 and 50k EMPIAR-10097 fixtures; both matched baselines are verified (I34). The combined ribosome screen failed FSC 0.5 (I35); isolated S2 also failed FSC 0.5 (I36). No general default qualified. |
| I27 | Rank-1 accuracy estimation overhead | T1 in [[02-Roadmap]], `runs/T1-accuracy-repeat/` | Three matched pairs completed on `9ac12356`; exact same-input probes and all paired/pinned FSC gates pass. Accuracy median 12.074 → 7.460 s; wall median 236.930 → 236.015 s with mixed paired deltas. Keep opt-in; no wall-speedup credit or default change. Wider-input coverage remains unverified. |
| I32 | EMPIAR-13510 transfer-fixture attempt | `testbed/runs/EMPIAR-13510/` | Aborted at user direction; no accepted baseline. |
| I38 | Reduce CUDA fine-scoring projection stalls | Packed-texture candidate screened at `7c036996`, [[03-Results]] | Bitwise same-input scores, fallback, CUDA memcheck and six L2 pairs pass. Wall deltas mixed in both G3/L5; no repeatable gain, no L3 or promotion. Keep the candidate opt-in; isolated kernel timing remains unmeasured. |

## Fixed / mitigated
| code | issue | resolution | verified by |
|---|---|---|---|
| I01 | Pre-existing `Refine3D_benchmark` command lacked `--ctf --sym D2 --norm --scale` and the sampling flags; it never converged | L3 fixture uses the job019 flags (`fixtures/L3.sh`) | baseline reproduces job019 quality (masked 3.03 Å) |
| I02 | Benchmarking build: `-DTIMING` not passed to nvcc, so `MlOptimiser` has a different layout in `.cu` and `.cpp` | `opt/base` 251a8fca (`cmake/BuildTypes.cmake`) | build + timer output |
| I03 | Benchmarking build fails: stale `#ifdef TIMING` code in `amyloid_finder.cpp:1094-1101` | `opt/base` 251a8fca | build |
| I04 | Profiling build fails at CMake generate with CUDA 13 (NVTX3 is header-only) | `opt/base` fa609278 | build |
| I05 | `-DCUDA_PROFILING` not passed to nvcc, so the NVTX stage ranges are missing | `opt/base` fa28d0b9 (an existing build dir needs `-DRELION_NVCC_FLAGS_PROFILING` explicitly because of the CMake cache) | nsys ranges |
| I06 | Container CPU quota of 1 CPU (`cpu.max 100000 100000`) caused inverse thread scaling and void multi-rank results | user raised the quota to 20 CPUs | thread sweep scales normally |
| I08 | Container memory limit of 5 GiB killed multi-rank runs (oom_kill) | user raised it to 24 GiB | L3 runs at n3 and n5 |
| I09 | Concurrent CPU jobs distort timings (up to 2×) | `gpu_lock.sh` logs load before each run; timed runs only at load < 6; ≥3 repeats | noise floor ≤1.5 % IQR |
| I10 | GPU performance counters not permitted (`ERR_NVGPUCTRPERM`) | user set `NVreg_RestrictProfilingToAdminUsers=0` | `ncu` works |
| I11 | nsys crashes (exit 139) when `/tmp` (512 MB tmpfs) is full | `TMPDIR=testbed/tmp` | per-rank nsys profiles |
| I12 | `gpu_lock.sh` refused to run while the MPS server was up | it ignores `nvidia-cuda-mps-server` | MPS runs |
| I15 | `powerClass` ignored its stream argument (RELION bug) | fixed in Q5 | Q5 checks |
| I24 | Per-particle coarse scratch allocation/event record in tested single-class CUDA path | `32ed43c2` on `wp/Q5b-coarse-workspace`: bounded opt-in reuse; not a blanket Q5b fix | 2 CUDA CTests, sanitizer stress, 6 G3/L5 L2 comparisons, lead L5 rerun, and L5 trace with 1,000 fewer event records. Single-GPU MPI L3 workspace-on also passed; multi-GPU and forced OOM not verified. |
| I25 | Transient tiled coarse-diff2 stride misaligned `float2` on odd translation counts | Fixed on `wp/I25-align` (`3db84637`, tests `99cab921`); combined in `wp/Q5-integration`, workspace-off/on L3 passed | Real concurrent two-class T=21, sanitizer RED 578 → zero across six fixed cases; 18/18 pad-1 comparisons passed. No speedup claimed. |
| I17 | Accelerated image constructor deep-copied particle arrays at three call sites | Fixed on `wp/I17-image-ref` (`db4c1775`); combined in `wp/Q5-integration`, workspace-off/on L3 passed | Independent RED/GREEN and native binary inspection confirm removal; six G3/L5 L2 pairs plus twelve controls pass. No measured L3 gain. |
| I28 | Initial Q5b integration run used a CPU-only build | Fresh CUDA configure with `/opt/cuda/current`; required native cubins before starting MPI | `runs/Q5-integration/native`: `sm_89` confirmed, native L3 exit 0, both FSC gates passed with workspace off. |
| I30 | Duplicate CUDA translation phase upload in fine scoring and weighted sums | `wp/Q5-translation-reuse` (`0116d71e`), opt-in for eligible particle/body only | G3/L5 bitwise phase parity, one fewer pooled device allocation and 1,008-byte H2D per particle, 34 pad-1 checks passed. No timing gain or MPI L3 qualification. |
| I29 | CUDA diff2 pass bound ran an extra pass for exact divisibility | Fixed for CUDA diff2 only on `wp/Q2-diff2-ceil` (`5bbf5c86`); soft-mask mapping unchanged | Native pass-count RED/GREEN, exact/tail/CC kernel tests and six pad-1 pairs pass. No MPI L3 or repeatable speedup claim. |
| I31 | Prepare fixed 10,000-particle baselines for EMPIAR-10028 and EMPIAR-10097 | Completed via selective HTTP ranges and native CUDA MPI | Final corrected masked FSC 0.143/0.5: 4.4694/7.1844 Å and 6.5413/8.2421 Å respectively. Neither reached the near-3 Å target. See [[03-Results]]. |
| I33 | Extend both prior datasets to 30,000 particles | Completed; original 10k plus 20k additional unique images per dataset | Both native CUDA MPI runs exited 0; FSC 0.143/0.5: EMPIAR-10028 3.7799/4.8118 Å; EMPIAR-10097 4.8040/7.0129 Å. No flag test qualified; see [[03-Results]]. |
| I34 | Freeze and validate 30k EMPIAR-10028 and 50k EMPIAR-10097 transfer fixtures | Complete; all 30k HA parent images plus 20k unique additions | HA native CUDA MPI exit 0, 17 iterations, 2422.217 s, verified maps and FSC 4.7588/6.2227 Å. The fixtures are accepted; schedule transfer has not been established. |
| I35 | Transfer combined S1/S2 to 30k EMPIAR-10028 | Completed screen; 0.5° + automatic angular scheduling + post-CC cap failed quality | Matched CUDA MPI run 2803.133 → 2487.088 s; Δ FSC 0.143 +0.02915 Å, FSC 0.5 +0.17492 Å. Both interventions engaged. Do not promote; isolate S2 on the unchanged schedule. |
| I36 | Isolate post-CC cap on EMPIAR-10028 30k | Completed; cap alone fails final-map quality | Matched command plus only `--post_cc_maxsig`; active only at iteration 2. Wall 2803.133 → 2722.370 s (−2.88%); Δ FSC 0.143 +0.02837 Å, FSC 0.5 +0.17627 Å. Both half-maps verified; no promotion or speedup credit. Raw: `runs/S2-ribosome-transfer/post-cc-maxsig-r1/`. |
| I37 | Measure live 2D CTF reuse and cost | Completed on `wp/Q6-live-ctf` (`10b1b43e`) | Native MPI smoke and beta-gal L3 pass; 94,521 records, zero drops, both FSC crossings pass. Exact keys suggest a bounded follower-local cache; first prove coefficient-byte parity and restrict eligibility to the measured ordinary 2D path. No cache or credited speedup. |
| I16 | Missing host-read completion wait in helical noise masking | Fixed on `wp/I16-helical-noise` (`224d5577`); not integrated | Native CUDA serial/MPI builds, pinned-copy RED/GREEN, and all three CUDA 2D branch smokes pass. Initial smoke verifier failed on scalar STAR label syntax; corrected and recovered existing run. No full helical-map FSC comparison or speedup claim. |
| I14 | Uninitialized accelerated significance cutoff | Fixed at `86dedc1c` on `wp/I14-significance`; not integrated | Production-path sentinel audit and native CUDA pad-1 G3/L5 plus CC/single controls passed. Combined Q5b integration and matched final-map FSC remain open; no speedup claim. |
| I39 | Validate exact CTF keys against actual coefficient bytes before caching | Completed diagnostics on `wp/Q6-ctf-parity` (`8736155e`) | 93,945 exact comparisons, 40,077 across both particle and iteration, no mismatches or drops; both beta-gal L3 FSC gates pass. Scope limited to ordinary CTF, excluding even aberration and magnification matrices. Production cache unimplemented. |

## Information (no action)
| code | note |
|---|---|
| I18 | Custom-allocator crash bug (upstream #1369) and its fix (#1375) both landed after 5.1.1. `opt/base` contains both. |
| I19 | In non-MKL builds all CPU FFTs are single-threaded: the FFTW threading hooks sit under `#ifdef MKLFFT`. Enabling `fftw3_threads` (H3) gave no gain. |
| I20 | `relion_postprocess` is not built in the testbed builds; `tools/postproc.sh` uses the separate install `/opt/relion-opt-tools/relion-fixed`. |
