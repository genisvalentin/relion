# RELION CUDA development

## Project goal

**Optimize RELION's performance as much as possible without changing final-map resolution by more than 0.10 Å on the applicable internal test fixtures.** For matched full-refinement comparisons, apply the limit separately to the absolute change at each corrected masked FSC crossing (0.143 and 0.5), using the same fixture and postprocessing. See [[POL-GATES]] for the acceptance rules. This is a final-map limit, not permission to relax kernel or stage correctness checks.

## Software architect's operating instructions

1. **Follow the roadmap.** Start at [[02-Roadmap]], then use [[04-Backlog]] to choose the highest-priority actionable issue on the relevant track. Check what clears each prerequisite. If evidence changes the priority or makes an approach unviable, update the roadmap and explain why. Keep status and work-package details in the owning issue, not on the roadmap.
2. **Turn the issue into a clear assignment.** Inspect the relevant RELION code and prior results. In the issue, record the bottleneck or hypothesis, proposed change, exact starting revision and control, fixture, target metric, correctness and fallback requirements, and criteria for accepting or stopping. Use [[05-Test-Environment]] for recipes and handoffs. Delegate distinct work packages with explicit ownership; don't dispatch a portfolio or an underspecified issue.
3. **Design focused tests when the current tests cannot answer the question.** Isolate the relevant kernel, stage, or overhead with a matched control and one intended change at a time. Specify what the timer includes (for example, projection, packing, transfers or waiting), confirm the target path actually ran, and separate diagnostic profiling from scored timing. Define a new test in the owning issue; add it to [[05-Test-Environment]] once its recipe, fixtures, expected outputs and scoring are documented and qualified. Use full-refinement tests to check combined behavior and final-map resolution, not to guess which stage caused a wall-time change.
4. **Update issues and results as evidence arrives.** Put run receipts and measured results in an experiment linked from [[03-Results]] and the owning issue. Record exact tested Git revisions, executable identity, control, fixture, and configuration; keep correctness, local performance and end-to-end wall time separate. Record negative and inconclusive results too. Update the issue's decision, status, and next action; update release notes in [[06-Releases]] only for changes actually shipped. Follow [[POL-INTEGRATION]]: a credible kernel or stage improvement can justify merging without a wall-time win, provided the applicable correctness and integration requirements pass. Keep code-only gains separate from schedule/default-policy and setup effects.
5. **Use git to track development.** Develop each work package on its own branch and worktree in the testbed repository, committing before any build that produces evidence. Link every experiment run and release to the exact commit SHAs it used (source, control and candidate), and never cite an uncommitted or dirty tree as tested code. Commit vault updates with messages naming the issue or experiment.
6. **Prefer the beta-galactosidase benchmark.** It is the fastest fixture ([[FIX-BG-L3]], with [[FIX-BG-L2]] subsets for smoke and coverage). Use the ribosome or other transfer fixtures only when the question is specifically about transfer or engagement on that data.
7. **Keep a release list.** Record every release in [[06-Releases]], newest first, with its tag, the exact peeled commit SHA, and the build receipt where available. Give each release user-readable notes: what changed, how to enable it, the measured code-only effect and its limitations. Link the evidence. List only changes shipped in the tagged commit; merged but untagged work goes under "Unreleased". A release is an explicit integrator decision, never implied by a merge.

## Vault navigation

- [[07-Handoff-10x]] — fresh-session handoff: v7 bottlenecks, rejected ideas, precision lessons, open questions.
- [[02-Roadmap]] — why the work is ordered this way.
- [[04-Backlog]] — live issue list and ready/blocked/closed views.
- [[03-Results]] — historical evidence and future comparison ledger.
- [[05-Test-Environment]] — subagent launch and scoring guide; [[POL-GATES]] for the pinned rules.
- [[POL-INTEGRATION]] — measured kernel or stage wins can justify merging even when full-refinement wall time is flat.
- [[01-Architecture]] — RELION execution context; source citations there are baseline observations, not live task status.
- [[06-Releases]] — release list with exact commits and user-readable release notes (currently v1 only).
- `tools/` — `check_vault.py` (run before each vault commit) and the stdlib `relopt` toolkit: RELION log and artifact parsers, paired and iteration-matched comparisons, nsys summaries, JSON schemas, experiment-note and Bases editing. See `tools/README.md`.
- [[Legacy-IDs]] · [[Archive]] — source history, redirects and superseded approaches.
- [[Migration-check]] — static checks and the independent fresh-agent handoff.

**Handoff templates:** [[Issue-template]] and [[Experiment-template]]. **Ready** means the work can be handed off, not that a compute job is authorized. Historical results remain reported evidence, not new validation.
