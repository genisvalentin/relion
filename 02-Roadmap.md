# Roadmap

This page owns priority and rationale, not a duplicate status board. Work package ownership, state and prerequisites are in the issue files. The view below is driven by `milestone`; `parent` groups a problem, and only `blocked_by` orders work. A prerequisite is cleared by its specified evidence, not mere closure.

Apply [[POL-INTEGRATION]] in review: do not park a proven local speedup solely because end-to-end timing is flat.

## Now — decide whether bounded CTF reuse transfers usefully

[[Q6]]: keep the replicated beta-gal opt-in result distinct from the neutral single ribosome pair. [[I47]] tests the specific live key-cap diagnosis at unchanged caps. Stop on missing engagement or quality failure; no credit for a diagnostic or the mere presence of a cache. This is the next documented handoff, not a queued GPU job.

## Next — review measured wins and prove the single-particle scorer

Review [[I27]] and [[I40]] for scoped integration under [[POL-INTEGRATION]]. Keep their recorded wall/transfer verdicts unchanged; these are merge reviews, not release claims.

**Scoring critical path:** [[I21]] → [[I23]] → [[A3-SINGLE]]. Capture the real K1 production path, qualify the FP32 score and downstream decisions, then compare a one-particle/all-shifts scorer under the existing worker. Preserve the selector and fine consumer. Charge projection, packing, norm, remap and live bytes before claiming a win. This does not wait for [[A2]].

**Parallel evidence:** [[I07]] → [[I50]] gates lower-precision promotion, not FP32 work; [[I07]] also supports [[E0]]. Shape and reuse telemetry can start during capture, without a scheduler rewrite.

## Later — branch only where there is evidence and a decision

Use the measured single-particle comparison and actual compatible reuse to decide [[A2]], then test [[A3]] forced shared-view global scoring. Only [[A2-HYBRID]] adds the two-queue selector, with host lookahead as a separate A/B. A correct but slower single-particle result may justify investigating reuse, never default enablement. Do not treat all [[Q5b]]/[[Q6]] work as prerequisites.

[[A4]] can try local single-particle tiles before shared scheduling; [[A5]] needs fine capture; [[I51]] supplies weighted-sum/BP evidence to [[A6]] and optional [[A6-BIN]]. [[A7]] can specialize any qualified scoring path with measured hot shapes, independently of [[I22]] graphs or JIT. Separate reduced precision, pruning, binning and fallback decisions. Keep [[T1]], [[T2]], [[B0]], [[E2]], [[X1]] and [[D2]] as scoped options, not scheduled promises. The recorded S1/S2 defaults remain rejected for promotion; only a materially distinct design with applicable evidence is a new issue. Accepted transfer fixtures do not imply engagement for every new shortcut.

![[Roadmap.base]]
