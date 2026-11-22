---
tags: [relion, cuda, optimization, tier-3, deprecated-merged]
status: merged
impact: n/a
risk: n/a
files: []
---
# [MERGED/REVISED] T3 Dynamic Probability Pruning

> [!warning] Revision round 6 (2026-11-21)
> **Archived redirect stub.** See [[04-Revision-Round-6]].


> **This note (finding #4) was revised and merged after an EM/MAP-framework audit (opus-5.5 deep-reasoning pass, explicitly asked to validate whether Tier-3 proposals invalidate RELION's Bayesian maximum-likelihood framework).** The audit found Strategy A's "upper bound" was not actually a valid bound on posterior mass (wrong scale, used the global rather than per-class minimum, bounded one sample instead of a class sum, omitted the orientation/offset priors) — an uncontrolled, self-reinforcing bias on class occupancy, not a safe approximation. Strategy B (exact partial-sort selection) was confirmed sound and is kept.
>
> **See [[T3-Certified-Partial-Shell-Bound-Pruning]] for the corrected replacement**, which uses a mathematically rigorous lower bound (non-negativity of per-pixel squared-difference terms) to prune samples with a *provable* bound on discarded probability mass — the same guarantee shape as RELION's own existing `adaptive_fraction` mechanism.
