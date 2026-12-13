---
tags: [relion, finding]
---
# Closed findings

Findings with no note of their own. Codes are kept so references stay unambiguous.

| code | finding | final verdict |
|---|---|---|
| F02 | Two-pass "redundant" CTF/Minvsigma2 recompute | Merged into [[SRC-F16-Particle-FT-Cache|F16-Particle-FT-Cache]]: pass 1 needs fine-size arrays; the real waste is the cross-iteration FFT/CTF. |
| F04 | Certified partial-shell pruning (single checkpoint, zero fill) | Merged into [[SRC-F20-Branch-and-Bound|F20-Branch-and-Bound]]: the zero-fill bound is nearly vacuous; exact selection moved to the fused epilogue of [[SRC-F25-Specialization-Fusion-Graphs|F25-Specialization-Fusion-Graphs]]. |
| F07 | diff2 coarse kernel memory layout (bank conflicts, block reduce) | Superseded by K1 (register-tiled coarse kernel). Only the `ceilfracf` off-by-one fix remains, as WP Q2. |
| F09 | AoS metadata PCIe scatter in the fine pass | Superseded by batching ([[SRC-F24-TensorCore-GEMM-Batching|F24-TensorCore-GEMM-Batching]]); <1–2 % of E-step; the unused `rot_id` transfer is a free clean-up. |
| F10 | Mixed-precision feasibility | Superseded by [[SRC-F24-TensorCore-GEMM-Batching|F24-TensorCore-GEMM-Batching]]; fast-math remainder moved to [[SRC-F25-Specialization-Fusion-Graphs|F25-Specialization-Fusion-Graphs]] (Q1); storage precision to [[SRC-F26-Particle-Compression|F26-Particle-Compression]] C4. |
| F12 | Unified quality-tiered resolution and sampling | Split: resolution half → [[SRC-F06-CTF-Envelope-Cutoff|F06-CTF-Envelope-Cutoff]], sampling half → [[SRC-F11-Adaptive-Budget-Certified-Reuse|F11-Adaptive-Budget-Certified-Reuse]]. |
| F14 | Cohort-normalised composite quality score | Merged into [[SRC-F11-Adaptive-Budget-Certified-Reuse|F11-Adaptive-Budget-Certified-Reuse]] as R0 (dropped unless R1 is built). |
| F15 | Multi-resolution particle stacks | Dropped; subsumed by the quantised particle cache ([[SRC-F26-Particle-Compression|F26-Particle-Compression]] C4). |
| F17 | Quality-aware convergence and late-iteration shrinkage | Merged into [[SRC-F11-Adaptive-Budget-Certified-Reuse|F11-Adaptive-Budget-Certified-Reuse]] (R1/R2). |
| F18 | Direction-dependent sampling and box size | Merged into [[SRC-F20-Branch-and-Bound|F20-Branch-and-Bound]]: a per-direction shell cutoff breaks the likelihood; `pdf_direction` only enters the bound through `pdf_orientation`. |
| F19 | Freezing / giving up on particles | Archived: no mechanism of its own; under an unchanged model "giving up" is just R1/F20 failing to certify. In-run quarantine (behaviour-dependent M-step weights) is not allowed. |
| F21 | Contribution-weighted convergence | Merged into [[SRC-F05-Schedule-and-Convergence|F05-Schedule-and-Convergence]] (WP D2). |
| F22 | Defocus-cohort seeding and prior | Archived. Part A (seed ordering) merged into [[SRC-F20-Branch-and-Bound|F20-Branch-and-Bound]]; part B dropped (model change, and `pdf_class` is not an E-step factor); part C rejected (no useful cross-particle deterministic bound). |
| F23 | Per-particle HEALPix order | Archived: a metadata angular ceiling and a declared angular-trust parameter are rejected; the gradient-certified stop fails because the trilinear projector is only C⁰. |
