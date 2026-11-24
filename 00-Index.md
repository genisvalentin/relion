# RELION CUDA development

**Goal:** optimize internal RELION CUDA refinement without exceeding the agreed scientific-quality limits on the fixtures we use. Keep code-only, schedule/default policy, and setup timing separate.

**Start here:** [[02-Roadmap]] → [[04-Backlog]] → a ready issue → [[05-Test-Environment]]. The issue contains the rationale, designs, work package, and decision. Do not dispatch a portfolio or backlog item as though it were a ready task.

- [[02-Roadmap]] — why the work is ordered this way.
- [[04-Backlog]] — live issue list and ready/blocked/closed views.
- [[03-Results]] — historical evidence and future comparison ledger.
- [[05-Test-Environment]] — subagent launch and scoring guide; [[POL-GATES]] for the pinned rules.
- [[POL-INTEGRATION]] — measured kernel or stage wins can justify merging even when full-refinement wall time is flat.
- [[01-Architecture]] — RELION execution context; source citations there are baseline observations, not live task status.
- [[REL-v1]] — historical release scope and metrics; no new release created by migration.
- [[Legacy-IDs]] · [[Archive]] — source history, redirects and superseded approaches.
- [[Migration-check]] — static checks and the independent fresh-agent handoff.

**Agent handoff:** use the work package and its prerequisites; do not infer eligibility from a branch/ticket status. Record actual source, executable, control and fixture identity in the evidence. Do not copy findings, run receipts or status to the roadmap. See [[Issue-template]] and [[Experiment-template]].

**Migration scope:** existing results are imported as reported, not rerun. A Ready label is a documentation/handoff state, not authorization to start a compute job.
