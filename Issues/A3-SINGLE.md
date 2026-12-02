---
type: "issue"
id: "A3-SINGLE"
title: "Evaluate one-particle all-shifts coarse scoring"
aliases: []
area: "kernels"
state: "closed"
decision: "accept"
milestone: "now"
priority: 2
owner: "unassigned"
parent: "[[A0]]"
discovered_in: null
blocked_by: []
work_packages: ["A3-SINGLE"]
test_environment: "[[05-Test-Environment]]"
test_ids: ["L2-G3", "L2-L5"]
fixture_id: "FIX-BG-L2"
base_sha: "ac37b9d83430d4f4ade8265adea1c06aa3f90c16"
---

# A3-SINGLE — Evaluate one-particle all-shifts coarse scoring

## Rationale

A single particle still exposes a matrix of shifts against views. Test that narrow scoring change in the existing per-particle CUDA path before building [[A2]]. [[K1]] already tiles views and shifts and pipelines texture fetches; a matrix multiply must beat that implementation after preparation and score handling, not an untiled baseline. [[A1]] is a historically slower FP32 numerical reference, not a tensor-core performance result.

## Designs

Keep the current worker, coarse score mapping and weight/fine consumers. Compare the real contraction `Yr·Pr + Yi·Pi` as two real products or one real product packed along the reduction dimension; do not compute the unused imaginary result. Preserve the production CTF cutoff/scale rules, per-shift image norm, weighted reference norm, high-frequency score seed, absolute minimum and texture coordinate semantics. Retain full-FP32 operands in the parity control (TF32 is not that control). Compare bounded materialized view panels with streamed projection where practical; treat a qualified [[K3]] library arm as a separate reuse control, not as a prerequisite or precision fallback. Do not write a whole output plane for each streamed pixel panel just to make the GEMM fit.

### Cross-series implementation contract

Expose logical view/shift IDs and pixel extent independently of tile capacity. Start with complete non-CC Cartesian scores. A future [[E1]] shell tile must be able to return partial contributions without treating them as completed scores; do not build checkpoint machinery into this first comparison.

## Work package

- **Test environment:** [[05-Test-Environment]] · [[FIX-BG-L2]] · [[05-Test-Environment#Available tests]]. `L2-G3` is the initial global target and `L2-L5` is a local/fallback control. Use the integrated replay published by [[I21]] and accepted by [[I23]]; the legacy replay is not a substitute.
- **Fixture adequacy (user direction, 2026-11-25):** beta-gal stays the first choice. Before starting, check that it can show this slice: [[EXP-P1]] found the beta-gal L3 head host-bound (GPU busy ~14% per follower, coarse scorer ~25% of kernel time), so a scorer gain may not move L3 wall time there. If beta-gal is not adequate (too small a coarse-scoring share, or the target regime is not engaged), use [[FIX-HA-50K]] (HA trimer, 50k particles), measuring its coarse-scoring share first. Follow that fixture's own rules: fresh matched control from the saved command, its own pinned postprocessing, no beta-gal postprocessing.
- **Historical control anchor:** `ac37b9d83430d4f4ade8265adea1c06aa3f90c16`; pin the actual integrated capture/control and exact candidate when dispatching. Initial scope: CUDA non-CC coarse, ordinary 2D image / 3D reference, one image, one body, one active class. Keep the existing CUDA path for unsupported shapes, CC and resource-limit failure. Qualify [[I25]] or use a sound non-tiled control before widening to risky odd-stride multiclass cases.
- **Sequence:** [[K1]] direct → [[A1]] expanded → packed-real FP32 (same inputs and existing consumers). Verify full absolute scores and score offsets, significant identities, minima, fine counts and likelihood. Exercise signed CTF cutoff/scale edges, near ties, zero oversampling, view/pixel tails and one-shift fallback, plus real translation-tile boundaries where relevant. Keep capture and timing modes separate. A tensor-core arm with FP16/TF32 operands is separately gated by [[I50]] before promotion.
- **Decision:** compare repeated scoped scoring time including projection, packing, norm, reductions, remap, output traffic and peak live bytes. Stop if the packed scorer fails parity, or if preparation consumes the observed kernel gain. Record the result either way. A qualified scoped win can justify guarded integration under [[POL-INTEGRATION]]; use [[FIX-BG-L3]] and [[POL-GATES]] before enabling a combined/default path. A valid negative performance comparison may inform [[A2]], but does not authorize use of a scorer that failed correctness.

## Evidence and decision

### Ribosome work and slice 2 (2026-11-25)

- **Ribosome regimes ([[EXP-A3-RIB-REG]]):** RG3 is coarse-bound (77% of GPU time), and global search is 64% of ribosome wall. The default v3 kernel is issue-bound, and tile re-tuning does not help.
- **Slice 2 ([[EXP-A3-S2]]), no-go:** the expanded form stays slower than the direct form even at 2 blocks/SM (2.81 vs 2.38 ms).
  - The direct kernel's inner block is already at its arithmetic floor (85% FP32). What remains is per-projection overhead, amortised over only 21 translations, so single-particle headroom is ≲5–8% of the kernel.
  - **Pitfall:** an explicit `__launch_bounds__(NT, 1)` turned the direct kernel into a 94-register, 1-block/SM kernel (+29%).
- **Decision:** stop single-particle kernel tuning here. Further coarse-scoring gains need cross-particle reuse of projections ([[A2]]).

### Next fixture (user direction, 2026-11-25)

After the D series ([[D2]], [[D3]]), continue A3 work on the ribosome ([[FIX-RIB-30K]]). Its larger box raises the coarse scorer's share of the work; on beta-gal L3 the scorer is mostly off the critical path ([[EXP-A3-S1]]: kernel −16.5%, wall −0.6%).

### K1 bottleneck and design pivot (2026-11-25)

**Nsight Compute on the replayed G3 call** (`runs/A3/ncu-k1-g3`, default head):
- `diff2_coarse_v3_kernel` takes 4.37 ms. SM throughput 59%, L1/TEX 45%, DRAM ≈0%, occupancy 50% (78 registers, 2 blocks/SM).
- FMA pipe 38%, LSU 44%. The dominant stall is long scoreboard.
- **Reformulating as a GEMM would cut the wrong cost.** K1's own expanded form (`RELION_D2C_IMPL=2`, the old [[A1]]) does half the FMAs, but on the head it is slower: 5.03 vs 4.15 ms per G3 call (`runs/A3/ktime-G3-impl{1,2}`). The kernel is latency-bound, not arithmetic-bound.

**SASS hotspots:**
- Three `FMUL`s take ~31% of stall samples while executing 0.5% of instructions. Each is `imag = sgn * v.y`, issued directly behind its `TEX`.
- The v3 kernel was designed to issue the next super-chunk's texture fetches before the FMA loop. But `project3D_bf` consumed each fetch result (Hermitian sign) inside `fetch()`, so every warp waited out the texture latency up front: **the software pipelining was defeated.**
- `I2F.S16` (packed int16 pixel coordinates) added ~10%.

**Slice 1** (`wp/A3-pxyf` @ `dcc310db`; branch base `wp/I23-coverage`):
- `fetch()` keeps the raw texture value and the sign in registers (`project3D_bf_deferred`); `store()` applies the sign after the FMA loop.
- The pixel-coordinate table is now float2, placed after `img_t` so it is aligned for any P. That removes the unpack and `I2F`.
- Same arithmetic in the same order, so the output is **bitwise identical**. Replay against head goldens is bitwise on G3/G2 and within the split-K bound on L4/L5.
- **G3 kernel 4.37 → 3.65 ms (−16.5%)**, FMA pipe 38 → 47%, 80 registers (still 2 blocks/SM).
- The float2 table alone gave −1%; the deferred sign gave the rest.

**Slice 1 qualified and merged** ([[EXP-A3-S1]]): contract pass, 40/40 head-golden replays (G3/G2 bitwise), L2 exact parity; L3 **−0.60% median** (3 pairs, 5/5 negative). Default-on, `opt/int3` @ `dc9ebbe6`. The end-to-end payoff is capped by GPU sharing between followers; larger coarse-kernel gains matter most on GPU-bound workloads.

### Fixture adequacy check (2026-11-25): beta-gal is adequate

Measured on the current default head `d90621db` (`builds/DEF1`, after the [[I54]] host `-O3` fix removed ~25% of host time). Artifacts: `runs/A3/adequacy-G3`, `runs/A3/adequacy-L5` (serial L2 regimes under nsys, diagnostic only).

- **L2-G3 (global, the target):** GPU busy **73.6%** of the kernel span; `diff2_coarse_v3_kernel` is **88.8%** of kernel time (3.77 of 4.24 s, 1000 calls).
- **L2-L5 (local control):** GPU busy 16.8%; the coarse scorer is 14.9% of kernel time (`diff2_fine` is 23.1%). Host-bound, as expected.
- **L3 share:** in a [[FIX-BG-L3]] default-path run (`runs/DEF1/l3-qualify-1/pair1-def1`), iterations 1–10 run at HEALPix order 2–3 (global; locals start at order 4) and take ≈63 of 128 s of E-step time (≈38% of 166.7 s wall).
- **Estimate:** the coarse scorer is about a quarter of L3 wall time. A scorer twice as fast would be worth roughly 10% of wall time, so a gain should show up on L3. **No need for [[FIX-HA-50K]] for this slice.**

The old [[EXP-P1]] figures (GPU ~14% busy, coarse ~25% of kernels) were measured on the `-O0` host build and are superseded for this decision.

**Unblocked (2026-11-25):** [[I23]] closed and published the acceptance contract (see I23 Outcome); capture/replay is ported to the default head on `wp/I23-coverage`.


Pending. [[EXP-A1]] and [[EXP-L1-LEGACY]] document what is known and are not acceptance evidence for this issue. The audit did not establish a speedup; new evidence must establish whether the slice pays.

<!-- relopt:begin evidence-links -->
Evidence: [[EXP-A3-S1]] · [[EXP-A3-S2]]
<!-- relopt:end evidence-links -->

**Closed 2026-12-02.** Slice 1 accepted and default-on (`opt/int3` @ `dc9ebbe6`, [[EXP-A3-S1]]); slice 2 rejected ([[EXP-A3-S2]]); the default kernel is at its arithmetic floor ([[EXP-A3-RIB-REG]]). Coarse-scoring work continues as cross-particle reuse in [[A2]].
