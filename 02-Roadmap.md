# Roadmap

This page owns priority and rationale, not a duplicate status board. Work package ownership, state and prerequisites are in the issue files. The view below is driven by `milestone`; `parent` groups a problem, and only `blocked_by` orders work. A prerequisite is cleared by its specified evidence, not mere closure.

Apply [[POL-INTEGRATION]] in review: do not park a proven local speedup solely because end-to-end timing is flat.

## Now — sequence set by the user (2026-11-25)

1. [[I54]] host `-O3` for nvcc: **merged, −21.4% L3** ([[EXP-I54]]).
2. [[I55]] CPU tuning `x86-64-v3`: −1.8% L3 ([[EXP-I55]]); **default on**.
3. [[Q6]] re-evaluated: −2.8% on the `-O3` head; **default on** ([[EXP-Q6-O3]]).
4. [[Q5b]] **closed**; slice 2 default-on. Combined defaults −5.4% ([[EXP-DEF1]]); `opt/int3` @ `d90621db`.
5. [[I23]] **closed**: replay ported to the default head, edge-case envelope and A3 contract published ([[EXP-I23]]).
6. [[A3-SINGLE]] slice 1 merged (−0.6% L3, kernel −16.5%, [[EXP-A3-S1]]).
7. [[D2]] slice 3 merged default-on (`c3533cb3`), **failed ribosome transfer, default reverted to off** (`4e887dad`, [[EXP-D2-S3-RIB]]); slice 4 particle vote **parked** ([[EXP-D2-S4-SHADOW]]). [[D3]] closed ([[EXP-D3-PROBE]]). [[I56]] parked.
8. [[A3-SINGLE]] on [[FIX-RIB-30K]]: ribosome regimes and NCU ([[EXP-A3-RIB-REG]]); slice 2, the expanded form at 2 blocks/SM, is a **no-go** ([[EXP-A3-S2]]). The default kernel's inner loop is at its arithmetic floor, so single-particle tuning stops; cross-particle projection reuse ([[A2]]) is the remaining coarse-scoring lever.
   - [[D4]] supersedes [[D2]]/[[D3]] (user, 2026-11-25). Start with step 1 (particle traces) **offline** from the saved per-iteration STARs of the native BG/HA/RIB trajectories; implement the third-pass arm only after that.
9. (was) [[A3-SINGLE]] (fixture: beta-gal, else [[FIX-HA-50K]]). Base: `relion-opt-v4` (tree = `d90621db`); controls built with plain CMake defaults.

## Background — cut per-particle host CUDA call overhead ([[Q5b]])

[[EXP-P1]] shows the head is **host-bound** on [[FIX-BG-L3]]: the GPU is busy ~14% per follower, and the coarse scorer is only ~25% of kernel time. Faster kernels therefore move wall time little, while the per-particle CUDA call volume dominates. [[EXP-I53-BENCH]] sizes it: the tiny pageable copies cost ~9% of a pass and the allocator events ~3%; pinning is counterproductive. [[EXP-J8]]: more host threads don't help. [[Q5b]] (merged with I53) owns the work. **Slice 1 (fused significance finalisation) is merged: −3.34% on L3 vs v2** ([[EXP-Q5B-S1]]). Next: re-profile the merged head ([[EXP-Q5B-PROF]] method) and take the next costliest site: end-of-particle readbacks, dead transfers, the allocator.

[[Q6]] is resolved for now: [[I52]] is merged **opt-in** ([[EXP-I52]]); a default change is parked.

## Next — review measured wins and prove the single-particle scorer

[[I27]] (scoped default), [[I40]] and [[I52]] (opt-in cache) are merged on `opt/int3` @ `c1424c86`; I27+I40 qualified together in [[EXP-INT3]], I52 in [[EXP-I52]] (no release tag yet). Any release decision is a separate integrator step.

**Scoring critical path (demoted by [[EXP-P1]] for wall time on this fixture; keep for GPU-bound regimes):** [[I21]] → [[I23]] → [[A3-SINGLE]]. If beta-gal cannot show the [[A3-SINGLE]] gain, use [[FIX-HA-50K]] (user direction, 2026-11-25). Capture the real K1 production path, qualify the FP32 score and downstream decisions, then compare a one-particle/all-shifts scorer under the existing worker. Preserve the selector and fine consumer. Charge projection, packing, norm, remap and live bytes before claiming a win. This does not wait for [[A2]].

**Parallel evidence:** [[I07]] → [[I50]] gates lower-precision promotion, not FP32 work; [[I07]] also supports [[E0]]. Shape and reuse telemetry can start during capture, without a scheduler rewrite.

## Next research — fewer full map updates at matched quality

[[D0]] tracks the outcome: fewer outer map updates at matched final quality, not a target early FSC jump. [[D2]] and [[D3]] are closed. [[D4]] owns a matched two-pass/three-pass particle-history experiment on beta-gal, HA-50K and ribosome-30K, with native scheduling as control: test whether pass 1 suffices for reconstruction, whether reference quality and pass-2 evidence warrant a third pass, and whether its extra information improves the next map or the global/local decision enough to repay its cost.

On 10k–50k fixtures, count map updates, equivalent full-data particle passes, and time including probes/catch-up. Freeze rules before specimen transfer; compare both corrected masked FSC crossings and directional or weak regional density. Keep [[D1]] parked unless a 50k-scale global bottleneck justifies a coverage-controlled subset successor. Do not reopen rejected defaults or target a fixed iteration count.

## Later — branch only where there is evidence and a decision

Use the measured single-particle comparison and actual compatible reuse to decide [[A2]], then test [[A3]] forced shared-view global scoring. Only [[A2-HYBRID]] adds the two-queue selector, with host lookahead as a separate A/B. A correct but slower single-particle result may justify investigating reuse, never default enablement. Do not treat all [[Q5b]]/[[Q6]] work as prerequisites.

[[A4]] can try local single-particle tiles before shared scheduling; [[A5]] needs fine capture; [[I51]] supplies weighted-sum/BP evidence to [[A6]] and optional [[A6-BIN]]. [[A7]] can specialize any qualified scoring path with measured hot shapes, independently of [[I22]] graphs or JIT. Separate reduced precision, pruning, binning and fallback decisions. Keep [[T1]], [[T2]], [[B0]], [[E2]] and [[X1]] as scoped options, not scheduled promises. The recorded S1/S2 defaults remain rejected for promotion; only a materially distinct design with applicable evidence is a new issue. Accepted transfer fixtures do not imply engagement for every new shortcut.

## Scoring portfolio — decision sequence against K1–K3

1. **Measure like for like.** Use the scoring critical path above. Keep [[K1]] as integrated direct control and [[K2]] on for all coarse comparisons. Where projection reuse matters, include a matched FP32 [[K3]] panel/library control with build cost, reuse lifetime and peak bytes. [[EXP-V1-ISOLATED]], [[EXP-PARKED]] and [[EXP-A1]] are historical anchors, not timings of the proposed combination.
2. **Work in parallel, not in lockstep.** [[A3-SINGLE]] tests dense Cartesian work; [[E0]] screens sampled-pose rejection (M1 partial-shell bounds) and whole-region rejection (descendant mass before expansion) separately, without batching; [[B1]] through [[B4]] test distinct representations, one at a time. [[G0]] defines logical geometry versus tile capacity now; defer fusion and graph capture until a measured launch cost warrants them. A first CC pass is not a non-CC scoring fixture.
3. **Combine only qualified routes.** Try [[A2]]/[[A3]] where measured compatible reuse can pay. [[E1]] can first test shell tiles on one particle; expand to cross-particle tiles only with a qualified driver and scorer. Compare dense, compacted and direct tails against the better standalone route. Use [[A2-HYBRID]] for dispatch only if distinct routes win in identifiable regimes. Do not use polar or subspace scores as pruning certificates. [[E2]] remains a separate forward-model decision.
4. **Transfer and stop rules.** On the 10,000–50,000-particle fixtures, start with matched global and local checkpoints, then a full refinement and an independent specimen with different active extents, optics/defocus or posterior breadth. A nested subset tests count, not specimen transfer. Cover broad and concentrated posteriors, near ties, short assignments, workspace fallback and unchanged shape/new reference. Match halves, seed, flags, layout and postprocessing. Compare repeated interleaved controls; report omitted mass and parent recall, poses, pmax, weighted sums, sampling trajectory, peak bytes, scoped time and launcher wall. Use the existing matched corrected masked FSC gates at both crossings. If only global scoring improves, record exactly that; if reuse, pruning or graphs cost more than they save, retain direct dispatch. No GPU run or promotion is implied by this design.

![[Roadmap.base]]
