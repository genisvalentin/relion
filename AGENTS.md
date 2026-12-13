# Agent operating contract

Applies to all humans' automation and coding agents in this repository. Read [CONTRIBUTING.md](CONTRIBUTING.md), then the owning GitHub issue and its comments, before acting. Agent-specific rules do not replace project policy or a human maintainer's authority.

## Before implementation

- Inspect the actual code and prior evidence. Confirm the issue's objective, sole owning work package, accepted claim, exact base/control SHA, paths, dependencies, fixture/test IDs, gates and stop conditions.
- A claim request, `ready` label, local task list or portfolio does not authorize work or expensive compute. A maintainer/coordinator grants the issue claim; the resource owner separately grants shared compute.
- Use a unique `wp/<issue>-<slug>` branch (or `docs/<issue>-<slug>`) and private worktree/build/output directories. Never share a writable branch or index with another agent.
- If a prerequisite, fixture input, coverage path or policy is ambiguous, record the blocker. Do not invent hashes, baselines, credentials, results or acceptance criteria.

## During work

- The accepted issue claim names the accountable GitHub login, agent/session ID, paths/package, branch, base, lease/heartbeat and next action. Only the coordinator can reassign it. A shared login is not a unique agent identity.
- Delegate only disjoint, explicitly bounded subpackages. The issue owner remains accountable; helpers do not implicitly claim overlapping issues or shared files. Unrelated worktrees and dirty files belong to their owner.
- Never run untrusted repository commands with credentials or shared production data exposed. Never put secrets, raw experimental data, personal messages or confidential traces into Git/issues. See [SECURITY.md](SECURITY.md).
- Commit before an evidence-producing build. Record actual source/executable/fixture/scorer identities. Keep failed runs and exclusions in the evidence ledger. No source edit after the build can be called the tested revision.
- Choose your own execution environment. Do not copy the old workstation paths/quotas/locks blindly. Coordinate shared resources; do not overlap scored timings with other users' builds or runs.
- Keep scientific correctness, kernel/stage speed, full-runtime speed, integration acceptance and release inclusion separate. Do not count MPS/more hardware/rank-layout changes as code speedups. Declare changed thread settings separately.
- Validate the real modified path and fallback; CPU tests cannot prove CUDA correctness and an Ada run cannot prove P100 runtime. Never call skipped/blocked coverage passed.
- Check disk headroom before runs. After scoring, preserve receipts and explicitly designated reusable inputs/checkpoints; remove owned intermediates, traces, superseded builds/worktrees. Never sweep shared inputs or another owner's artifacts.

## Review, handoff, completion

- Ask an independent reviewer to examine invariants, races/lifetimes, scientific claims, portability and evidence. If accounts are shared, disclose agent identities; that is not an independent GitHub approval.
- Publish a handoff before stopping: SHAs, branch, exact dirty-file ownership, evidence links, jobs/resource leases, blockers, next action and retained/deleted artifacts. A timeout does not grant another agent permission to kill jobs or overwrite files.
- Do not merge your own implementation or mint releases unless acting as the explicitly authorized integrator. Preserve benchmarked commits (merge, do not squash/rebase away their identities).
- Read back GitHub writes and final refs before reporting success. A plan, stub, queued job, successful shell wrapper or unverified helper report is not completion.

**Offline basic check:** `python3 development/collaboration/check.py` and `python3 -m unittest discover -s development/collaboration/tests -v`. These check collaboration metadata/docs only, not RELION scientific results.
