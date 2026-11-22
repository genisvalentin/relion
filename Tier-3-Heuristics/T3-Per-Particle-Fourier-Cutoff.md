---
tags: [relion, cuda, optimization, tier-3, deprecated-merged]
status: merged
impact: n/a
risk: n/a
files: []
---
# [MERGED] T3 Per Particle Fourier Cutoff

> [!warning] Revision round 6 (2026-11-21)
> **Archived redirect stub.** See [[04-Revision-Round-6]].


> **This note (finding #6) has been consolidated and corrected.** It was first folded into T3-Per-Particle-Adaptive-Budget-and-Convergence, then split back OUT of that note after a second, higher-rigor review (opus-5.5 deep-reasoning pass) found: (a) this axis (Fourier shells, static-metadata-driven) does not share the root gap (no inter-iteration state) that justified the original 4-way merge, (b) the merged note's `dispatch_tier = min(resolution_tier, confidence_tier)` was a real design bug that demoted confident high-defocus particles, and (c) the original CTF-first-zero physics model was wrong (CTF zeros do not bound information; Thon rings beyond them still carry signal), voiding the ~21% savings estimate.
>
> **See [[T3-Per-Particle-CTF-Envelope-Fourier-Cutoff]] for the current, corrected version of this proposal**, which uses a defocus-envelope/CTF-fit-resolution limit instead of a CTF-zero cutoff, and no longer shares a dispatch mechanism with the behavioral-tiering note.
