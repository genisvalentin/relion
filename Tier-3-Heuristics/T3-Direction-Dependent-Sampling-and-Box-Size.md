---
tags: [relion, cuda, optimization, tier-3, deprecated-merged]
status: merged
impact: n/a
risk: n/a
files: []
---
# [MERGED/REVISED] T3 Direction Dependent Sampling and Box Size

> [!warning] Revision round 6 (2026-11-21)
> **Archived redirect stub.** See [[04-Revision-Round-6]].


> **This note (finding #18) was revised and merged after the same EM/MAP-framework audit.** Its per-direction hard shell cutoff was found to invalidate the framework at a deeper level than its already-flagged preferred-orientation risk: it made diff2 compare different hidden values of the *same particle* under different pixel sets within one posterior — not just an empirical bias risk, but a violation of the requirement that every hidden value be scored under the same likelihood. The audit found this could deterministically collapse posteriors onto sparse directions, with the `pdf_direction` accumulation turning that into an uncontrolled feedback loop on the model's fixed point.
>
> **See [[T3-Certified-Partial-Shell-Bound-Pruning]] for the corrected replacement** (the "Extension" section), which folds `pdf_direction` into the same certified-mass-bound pruning mechanism used for class-level pruning, rather than a standalone per-direction cutoff — recovering the batching intent without the framework violation.
