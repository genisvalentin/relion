---
tags: [relion, index]
---
# RELION GPU optimisation — index

**Goal:** speed up RELION 5 GPU single-particle refinement through code changes, with the final resolution matching baseline RELION.

## Current status
| | value |
|---|---|
| Best code-only result (L3, baseline layout and flags) | **2.57×** (601 s → 234 s), resolution identical |
| With proposed default flags S1 + S2 (pending justification) | 3.35× (180 s) |
| Integration branch | `opt/int2` (tag `relion-opt-v1`) in `/opt/relion-opt-tools/testbed/src/relion` |
| Merged work packages | Q0, Q5, H1, H2, K1, K2 |
| Next | S1/S2 justification · profile the per-iteration overhead → T1 · Q5b · A1 FP32 coarse tracer verified, opt-in; Q5b/Q6 prerequisites before A2 |

## Notes
| note | content |
|---|---|
| [[01-Architecture]] | call graph, threads/streams/allocator, measured hot spots, file inventory |
| [[02-Roadmap]] | code scheme, ground rules, status board of all work packages, next steps |
| [[03-Results]] | measured results: headline, per-WP, flags, rejected items |
| [[04-Backlog]] | issues (I-nn): open, fixed, information |
| [[05-Test-Environment]] | testbed as built: hardware, builds, fixtures, tools, acceptance rules, protocol |
| `Findings/` | audit findings F01–F29, final verdicts only |

## Findings
| code   | finding                                            | status                                                                                               | work package       |
| ------ | -------------------------------------------------- | ---------------------------------------------------------------------------------------------------- | ------------------ |
| F01    | [[F01-BP-Wavg-Atomics]]                            | DONE (by K2)                                                                                         | K2                 |
| F03    | [[F03-MPI-Combine]]                                | OPEN, low value on one node                                                                          | T2                 |
| F05    | [[F05-Schedule-and-Convergence]] (includes F21)    | GATED (flag part proposed as S1)                                                                     | S1, D2 / M7        |
| F06    | [[F06-CTF-Envelope-Cutoff]]                        | GATED                                                                                                | E2 / M8            |
| F08    | [[F08-Stream-Syncs]]                               | PARTLY DONE                                                                                          | Q0, Q5, Q5b        |
| F11    | [[F11-Adaptive-Budget-Certified-Reuse]]            | PARKED                                                                                               | M6                 |
| F13    | [[F13-VDAM-Ideas]]                                 | OPEN (spike)                                                                                         | X1, T3             |
| F16    | [[F16-Particle-FT-Cache]] (includes F02)           | OPEN (prep hot spot fixed by H2)                                                                     | Q6                 |
| F20    | [[F20-Branch-and-Bound]] (includes F04/F18, F22-A) | GATED                                                                                                | E0, E1 / M1        |
| F24    | [[F24-TensorCore-GEMM-Batching]]                   | OPEN (A1 coarse FP32 verified as opt-in reference)                                                                            | A1–A7 / M2         |
| F25    | [[F25-Specialization-Fusion-Graphs]]               | OPEN (native AOT first; JIT/graphs gated)                                                                                                 | Q1, A7             |
| F26    | [[F26-Particle-Compression]]                       | GATED                                                                                                | B1–B3, Q6 / M3, M4 |
| F27    | [[F27-GPU-M-Step]]                                 | OPEN (next)                                                                                          | T1                 |
| F28    | [[F28-Subset-Warm-Start]]                          | PARKED (measured)                                                                                    | D1                 |
| F29    | [[F29-Orientation-Binned-Backprojection]]          | GATED                                                                                                | A6 / M5            |
| others | [[_Closed-Findings]]                               | F02, F04, F07, F09, F10, F12, F14, F15, F17, F18, F19, F21, F22, F23: merged, superseded or archived | —                  |

## Measurement and test layers
The measurement experiment gates M0–M8 and L0–L3 test layers are defined in [[05-Test-Environment]]. The H0 NumPy harness lives at `phaseM/h0` relative to the testbed root; “Phase-M” is a historical work-area label, not a current roadmap phase.
