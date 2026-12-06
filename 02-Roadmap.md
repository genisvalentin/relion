# Roadmap

## Goal: 10× faster refinement

Bring end-to-end wall time on [[FIX-BG-L3]] (beta-galactosidase) from the pinned **601.0 s baseline to 60.1 s or less**. Keep the same fixture and postprocessing. Neither corrected masked FSC crossing (0.143 or 0.5) may be more than 0.10 Å coarser than the reference, and stage-level correctness gates still apply ([[POL-GATES]]).

**Current position: ~9.07×, with 6.0–6.3 s left to cut.** The unreleased `opt/int11` candidate (`442e4d98`) is backed by two runs of the timed build (`84125f47`) at `--j 8`: 66.1–66.4 s. Both passed the FSC gates against the session control and the pinned baseline. See [[EXP-H13]] and [[EXP-H14]] for the evidence.

Count gains from code changes. Higher `--j` counts where the code unlocked it; other flag changes count only if justified and adopted as defaults. MPS, a different rank layout, or more hardware do not count.

## Now — reduce the cost of the particle loop

[[H7|Particle-pipeline work]] is already in progress with another agent. Keep the focus on reducing GPU work and transfers that actually cost wall time, rather than shifting waits between stages. The recent gains came from doing less work and moving fewer bytes ([[EXP-H13]], [[EXP-H14]]). On the current candidate, `--j 8` is still fastest: higher thread counts slow the global phase and leave the local phase essentially flat. Use that split to decide where the next change can pay off.

## Next — close the remaining gap

Re-measure the wall-time budget as the particle pipeline changes. On the current candidate, about 16 s lie outside the reported E-step timings; that is a budget, not a savings estimate. The reconstruction-to-reference handoff ([[I49]]) is an independent avenue if the updated profile shows it is still worth pursuing. Integrate changes with their applicable correctness checks, then use matched full-refinement runs to verify that their combined wall time reaches 60.1 s without a quality regression beyond the gate. Apply [[POL-INTEGRATION]] when deciding whether to keep a local improvement; only measured end-to-end gains count toward 10×.

## Later — verify transfer and release

Check the combined candidate on an independent workload that exercises the changed paths, such as the broad posteriors in [[FIX-TRPV5-50K]] or the larger box in [[FIX-RIB-30K]]. The 10× target is for beta-gal; report the transfer result separately. Tag a release only after qualification and an explicit release decision ([[06-Releases]]). Revisit [[I22|CUDA graphs]] only if the particle pipeline provides a stable batch topology and profiling still shows meaningful submission overhead.

## Tracking and review

Use [[04-Backlog]] and the owning issue notes for priorities within a theme, assignments, prerequisites and work packages. Use [[03-Results]] for evidence and [[07-Handoff-10x]] for session context. Review this roadmap at integration or release milestones, or when new evidence changes the order of the initiatives.

## Earlier plans

The former roadmap, including the round-by-round decisions and cost models, is preserved in Git: `git show cfac863:02-Roadmap.md`.

### Path to 10× — X10 audit (2026-12-04)

[[EXP-X10-PROFILE]] explains why particle-loop overhead and serial volume work became the original focus. [[EXP-X10-WP1]] records the first tests that changed that ranking. Their estimates predate the current candidate.

### Scoring portfolio — decision sequence against K1–K3

The earlier scoring plan is historical. See [[A2]] for the batched global path, [[A3-SINGLE]] for the standalone scorer decisions, and [[04-Backlog]] for issue status.

### Next research — fewer full map updates at matched quality

Schedule changes remain parked by user decision ([[D0]]). The tested global-phase shortcuts missed the 0.5 FSC gate on transfer ([[D4]]); the retained-fraction experiment remains opt-in and unmerged ([[D5]]). None is on the path to 10×.
