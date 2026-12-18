# Issues, ownership and Git workflow

## One live source of truth

GitHub issue numbers identify new work. Imported names such as I95, H7 and POL-M04 remain aliases; consult the [migration crosswalk](../github-migration.json) before creating a duplicate. Search open **and closed** issues and read comments/decisions. A parked or rejected decision is not reopened by a stale archived checklist.

GitHub owns live assignments/status/decisions; Git owns code, fixture contracts, protocol versions and immutable evidence summaries. An Obsidian note may link these records, but is not a second independent assignment queue. Link evidence in the owning issue and update it in the same work cycle. Historical vault ownership/status is not inherited automatically.

## Issue intake and readiness

Use a template for a bug, work package or fixture/test proposal. Include:

- Observation/hypothesis with code/log citations; user impact and limits of current evidence.
- One concrete deliverable and explicit non-goals; owned paths/interfaces and shared-file risks.
- Proposed design, alternatives, invariants, unsupported-mode fallback and likely regressions/resource costs.
- Full base, candidate and control identities when known; fixture/version, test IDs, primary metric, acceptance/stop/reopen criteria and compute budget.
- Prerequisites with the **acceptance condition** that clears each edge; parent/consumer links do not imply a dependency.
- Accountable owner/agent only after a claim is granted; evidence location and next action.

An umbrella/portfolio is `state:tracking`, not a dispatchable implementation. Split disjoint work into child issues. One work package has exactly one owning issue; other issues link to that owner as consumers. Reject duplicate ownership and dependency cycles before marking work ready. New bugs found during a task get their own issue, linked by `discovered-in`; do not silently expand scope.

## State and decision

Exactly one `state:*` label: `backlog` → `ready` → `active` → `review` → `closed`. `tracking` denotes a non-dispatchable portfolio. Use `blocked` in addition to the current state when prerequisites/resources/access are missing; state and blockers are separate. Exactly one `decision:*`: `pending`, `accept`, `reject`, `park`, or `supersede`.

- `ready`: a clear handoff and prerequisites accepted, **not** a compute reservation.
- `review`: the claim owner still owns follow-up; it is not vacant.
- `closed + accept`: the scoped decision is accepted; link its merged commit/PR if implemented. Accepted research may be closed without shipping code: say so.
- `closed + park/reject/supersede`: record why, measured ceiling if relevant, successor and precise reopen condition. Do not describe it as delivered.
- GitHub's closed reason is `completed` for accepted scoped work, `not_planned` for rejected/parked/superseded work. For a partially delivered issue, split the remainder before closing.

Only a maintainer/coordinator grants readiness/ownership or closes a work decision; the owner proposes the transition with evidence. Remove obsolete state/decision labels when changing them. GitHub's open/closed state, local decision, code integration and release inclusion are not synonyms.

## Ownership is not a comment race

1. Request a claim in a comment. Name your GitHub login and a unique human/agent/session ID, proposed package/paths, base SHA, branch, resource needs, lease duration and next update time.
2. A maintainer or delegated coordinator **serializes acceptance**, checks assignees/other claims/dependencies, assigns one accountable GitHub login, sets `state:active`, and posts an **Accepted claim** record. Until that confirmation exists, do not implement or launch compute. Two requests arriving together are not two grants; earliest comment/label updates are not atomic locks.
3. The accepted record is authoritative for agent identity when multiple agents share a GitHub account. A helper does not become co-owner by commenting. Long-lived collaborations may use separate accounts with least privilege; do not invent assignable bot identities.
4. Agree a lease in that record; recommended starting point is 24 hours with a progress update at least daily while active. Long cluster jobs may have an explicit longer lease. Updates name branch/SHA, evidence, jobs, blockers and next ETA; avoid empty heartbeat spam. Maintainers can extend the lease.
5. On expiry/unresponsiveness, the coordinator asks for status, checks visible branches/jobs with the resource owner, and posts an explicit release/reassignment after the stated grace period (default 24 hours). **Expiry alone never permits deleting work, stealing files or killing another user's job.** The new owner acknowledges the handoff before starting.

Suggested accepted-claim record:

```text
Accepted claim: issue #<number>, package <one deliverable>
Accountable login / agent-session: <login> / <unique-id>
Branch / full base SHA / owned paths: <values>
Dependencies cleared / evidence: <links + acceptance conditions>
Resource coordinator / reservation: <name or no shared compute>
Claim expires / next progress update (UTC): <explicit timestamps>
Helpers + disjoint scopes: <list or none>
```

Assignees route accountability; paths and claim records route actual work. If shared-file changes collide, pause and ask the coordinator to serialize them or define a common interface change under one owner. Never resolve a collision with a blind force-push.

## Branches and worktrees

Clone/fork `tobiassonlab/relion`; base new work on `relion-glasgow`. Keep `master` for genuine upstream history. `opt/*`, old `wp/*`, release and `development-history/*` branches are archival, not automatic new bases. An issue may explicitly pin an older base for a replay; state why.

```sh
git clone https://github.com/tobiassonlab/relion.git
cd relion
git fetch origin
# Replace the example number/slug after the accepted claim.
git worktree add ../relion-wp -b wp/123-short-slug origin/relion-opt
```

Outside contributors push to their own fork and open a PR against `tobiassonlab:relion-glasgow`; trusted collaborators may push their assigned branch directly. A worktree/build/output directory has one writer. Stage explicit paths; never stash/reset another agent's changes. Small commits explain the invariant and issue, e.g. `perf(#123): reuse exact ...`.

**Preserve evidence identities:** commit before benchmarking; record full SHA and clean tracked tree. Merge updated base into an evidence-bearing branch rather than rebasing it. Do not amend/force-push tested commits, rewrite release tags, or squash away benchmarked SHAs. A changed merged tree needs the appropriate integration check. Untested early drafts may be rebased only with the owner's coordination and before evidence is attached.

## Pull requests and handoffs

Open a draft PR early with the PR template, base/head SHA, owning issue, scope, validation plan and missing coverage. Use `Refs #N` while work is partial; use `Closes #N` only for the final agreed deliverable. Declare whether the proposed change is exact, precision-changing, schedule-changing, diagnostics or documentation.

Request an independent review; respond to findings with code/evidence, not merely a green checkbox. The integrator decides acceptance/merge/default scope and updates the issue. See [review and release rules](REVIEW-AND-RELEASE.md).

Before stopping/reassignment, post a handoff: branch/head/base; dirty paths and their owner; build/executable identities; finished/queued/running jobs and who may manage them; exact evidence and unresolved gates; retained fixture/checkpoints; deleted artifacts; next safe action. Do not close an issue merely because an agent's session ended.
