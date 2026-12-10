# Roadmap

## Goal: 10× faster refinement

Bring end-to-end wall time on [[FIX-BG-L3]] (beta-galactosidase) from the pinned **601.0 s baseline to 60.1 s or less**. Keep the same fixture and postprocessing. Neither corrected masked FSC crossing (0.143 or 0.5) may be more than 0.10 Å coarser than the reference, and stage-level correctness gates still apply ([[POL-GATES]]).

**Current position: 9.36×, with 4.1 s left to cut.** [[06-Releases#v10 — relion-opt-v10|v10]] (`opt/int13`, `3b5f1654`) ran twice at 64.2 s with `--j 8`; both runs passed strict FSC against the pinned baseline. The fine-scoring change is wall-neutral against its same-session control ([[EXP-H7-FINE-DEFAULT]]).

Count gains from code changes. Higher `--j` counts where the code unlocked it; other flag changes count only if justified and adopted as defaults. MPS, a different rank layout, or more hardware do not count.

## Now — identify where the remaining wall time goes

[[H7|Particle-pipeline work]] and [[I49|M-step work]] are closed for the changes that landed. Re-measure the wall-time budget on the qualified head before choosing the next change. Start with actual GPU work in the particle loop and compare it with the remaining serial work. Earlier wait-shifting and launch-only changes did not improve the local loop; host-buffer retention did not yield a repeatable gain.

## Next — close the remaining gap

Prioritize changes that remove a measured cost. Integrate with stage-level checks, then verify 60.1 s or less at matched final-map quality in full, paired refinements. Apply [[POL-INTEGRATION]]; only measured end-to-end gains count toward 10×.

## Later — verify transfer and release

v10 passed strict final-map transfer on [[EXP-H7-INT13-TRPV5|TRPV5-50K]] and [[EXP-H7-INT13-RIB|RIB-30K]]. Repeat the relevant transfer checks when the 10× candidate is settled. The speed target is for beta-gal; report transfer separately. Tag the next release only after qualification and an explicit release decision ([[06-Releases]]).

## Multi-body ribosome refinement

Freeze a split-half ribosome fixture with real body overlap, then measure the v11 critical path. Qualify shared scoring kernels in parallel once the fixture exists; use the census to decide between ordered CUDA subtraction, exact reuse, and setup/transfer reductions. Preserve per-body masked FSC and the existing body-update order. Track this separately from the beta-gal 10× goal; see [[04-Backlog#Multi-body ribosome refinement]]. **Status (2026-12-10):** `opt/int20` runs L3-MBRIB v3 in 763.8 s against 1,715.2 s for native (2.25×), passing every per-body gate ([[EXP-INT20-MB]]). Every multi-body issue that can be decided locally is closed. The remaining items need the user's P100 cluster or a scientific decision ([[04-Backlog#Multi-body ribosome refinement]]).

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
