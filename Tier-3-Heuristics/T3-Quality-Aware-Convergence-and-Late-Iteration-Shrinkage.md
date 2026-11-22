---
tags: [relion, cuda, optimization, tier-3, deprecated-merged]
status: merged
impact: n/a
risk: n/a
files: []
---
# [MERGED] T3 Quality Aware Convergence and Late Iteration Shrinkage

> [!warning] Revision round 6 (2026-11-21)
> **Archived redirect stub.** See [[04-Revision-Round-6]].


> **This note (finding #17) has been consolidated.** On review ("ask the deep reasoning model to review all Tier 3 proposals and combine them if they have the same underlying problem to solve"), this finding was merged with four others into one coherent design, since all five shared a single root gap (no per-particle convergence state between iterations), one state struct, and one dispatch framework.
>
> **See [[T3-Per-Particle-Adaptive-Budget-and-Convergence]] for the current, consolidated version of this proposal.** All code citations from this note are preserved there. This stub is kept only so existing wikilinks/references to this filename continue to resolve.
