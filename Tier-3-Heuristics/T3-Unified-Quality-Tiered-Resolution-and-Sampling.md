---
tags: [relion, cuda, optimization, tier-3, deprecated-merged]
status: merged
impact: n/a
risk: n/a
files: []
---
# [MERGED] T3 Unified Quality Tiered Resolution and Sampling

> [!warning] Revision round 6 (2026-11-21)
> **Archived redirect stub.** See [[04-Revision-Round-6]].


> **This note (finding #12) has been split across two notes.** Its sampling-width half (behavioral, per-iteration-state-driven) lives in [[T3-Per-Particle-Adaptive-Budget-and-Convergence]]. Its resolution/box-size half (static, CTF-metadata-driven) lives in [[T3-Per-Particle-CTF-Envelope-Fourier-Cutoff]]. A second, higher-rigor review (opus-5.5 deep-reasoning pass) found that this note's original joint `dispatch_tier = min(resolution_tier, confidence_tier)` mechanism was a real bug — it conflated two independent ceilings on different resources with opposite tier-number meanings, incorrectly demoting confident high-defocus particles to full-width search. The two axes are now independent, composed only where they act on the SAME resource (never via a shared tier index).
