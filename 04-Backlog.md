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
| I14 | `my_significant_weight` read uninitialised in some paths (RELION bug) | `acc_ml_optimiser_impl.h` ≈1994 / 2540 | Fix in progress on `wp/I14-significance`: confirm threshold semantics for coarse, fine and CC; add production-path regression and native CUDA comparison. No speedup claim. |
| I16 | Unsynchronised host read in the helical + noise-mask path (Q5b); pageable buffers can mask the missing completion wait | `wp/I16-helical-noise`, `getFourierTransformsAndCtfs` | Implemented at `224d5577`: wait on the `RandomImage` stream before `getHost` only in the helical noise-mask branch. Native sm_89 build queued (`runs/I16-helical-noise/native-build.log`); pinned-copy regression, real branch coverage and FSC qualification remain open. No speedup claim. |
| I21 | General L1 replay does not yet cover fine diff2, weight conversion, or BP/wavg; current validated capture is coarse diff2 only | `testbed/l1bench/`, source branch `wp/L1-capture` | Add stage capture only for the next targeted kernel; retain per-call geometry and same-run golden output. Current G3/L5 slice passes at ≤1e-4 relative error. |
| I22 | F24/F25 specialization policy reviewed; production shape coverage, native target tuning and graph resource lifetime are unverified | [[F24-TensorCore-GEMM-Batching]] · [[F25-Specialization-Fusion-Graphs]] | Log actual per-stage shapes during A2; promote bounded native AOT at A7 only after L1/L2 gates and cold/warm L3 wall-time benefit. Keep generic fallback; require independent graph and optional JIT evidence. |
| I23 | A1 passed live K1 FP32 parity and G3/L5 L2; integrated offline replay and wider score-consumer coverage remain unverified | `wp/A1-fp32`, [[F24-TensorCore-GEMM-Batching]] | Keep opt-in; qualify integrated offline replay, near ties, zero oversampling and wider modes before promoting. Existing legacy L1 is not integrated replay. |
| I26 | Aggressive schedule variants can pass the 0.10 Å resolution gate while losing measurable mean FSC; transfer beyond beta-gal is unverified | S1/S2/D2, [[03-Results]] | Record both FSC crossings and the strict/relaxed verdict. First scoped post-CC cap L3 pair passes both gates. CUDA MPI continuation and explicit overrides verified (`b964494a`); CPU path not runtime-tested. Sweep complete: 0.5° passed both gates; 1.0° was faster and passed 0.10 Å but failed historical strict quality. Replication complete (`runs/S1S2-repeat.DlkHS6`): 0.5° median 181.0 s, 1.0° median 169.0 s. All meet 0.10 Å, but all 1.0° runs fail strict. Second dataset: TRPV5–CaM (EMPIAR-10256 / EMD-0607), C1. All 51 stacks and converted optics/halfsets verified. 50 Å start completed, but never sampled more finely than 1.875° and cannot discriminate the 0.5°/1.0° limits. TRPV5 is retired as the transfer fixture at user direction. Replacement candidate: EMPIAR-10028 / EMD-2660, published RELION consensus auto-refinement at 3.2 Å. The local 10,000-particle baseline reached 4.4694 Å despite sampling down to 0.234375°. Further flag validation is paused pending a dataset from the user. No TRPV5 transfer verdict. |
| I27 | Rank-1 accuracy estimation accounts for 12.20 s in the instrumented L3 | T1 in [[02-Roadmap]], `runs/T1-fixed-profile` | `wp/T1-accuracy-reuse` (`9ac12356`) passed same-input fingerprints and both L3 FSC gates; stage time fell 39.8% in one pair. The second timed pair confirms a 35.9% stage reduction, but wall time rose 4.158 s; the two completed timed pairs disagree on wall direction. Finish matched FSC scoring and the third pair (`runs/T1-accuracy-repeat/`) before reassessing. Qualify wider inputs before promotion; no default change. |
| I32 | EMPIAR-13510 transfer-fixture attempt | `testbed/runs/EMPIAR-13510/` | Aborted at user direction; no accepted baseline. |
| I36 | Isolate the post-CC cap on EMPIAR-10028 30k | `testbed/runs/S2-ribosome-transfer/` | Full matched baseline command plus only `--post_cc_maxsig`; no angular flags. Verify activation, final half-maps and both masked FSC crossings ≤0.10 Å from the 30k baseline. Separate heuristic timing from code-only gains. |
| I37 | Measure live 2D CTF work and viable cache reuse before implementing Q6 | `wp/Q6-live-ctf`, [[F16-Particle-FT-Cache]] | Instrument exact per-particle keys, elapsed/CPU cost and follower-local storage demand. Compare to checkpoint-model predictions and verify unchanged refinement under the 0.10 Å L3 gate. No cache or speedup claim yet. |
| I38 | Identify what limits CUDA fine diff2 in local search | `src/acc/cuda/cuda_kernels/diff2.cuh`, [[03-Results]] | G3/L5 trace triage complete; fine diff2 was 18.45% of L5 summed kernel time, mostly 8-block launches. Measure Nsight Compute on verified L5 launch geometries before changing code; require L2 parity and matched L3 before crediting any gain. |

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

## Information (no action)
| code | note |
|---|---|
| I18 | Custom-allocator crash bug (upstream #1369) and its fix (#1375) both landed after 5.1.1. `opt/base` contains both. |
| I19 | In non-MKL builds all CPU FFTs are single-threaded: the FFTW threading hooks sit under `#ifdef MKLFFT`. Enabling `fftw3_threads` (H3) gave no gain. |
| I20 | `relion_postprocess` is not built in the testbed builds; `tools/postproc.sh` uses the separate install `/opt/relion-opt-tools/relion-fixed`. |
