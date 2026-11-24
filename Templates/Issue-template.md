---
type: "issue"
id: ""
title: ""
area: ""
state: "backlog"
decision: "pending"
priority: 3
milestone: "later"
owner: "unassigned"
parent: null
discovered_in: null
blocked_by: []
work_packages: []
test_environment: "[[05-Test-Environment]]"
test_ids: []
fixture_id: null
base_sha: null
---

# Issue template

Properties: `id`, `type: issue`, `title`, `area`, `state`, `decision`, `milestone`, `priority`, `owner`, optional `parent`, `discovered_in`, `blocked_by`, `work_packages`, `test_environment: "[[05-Test-Environment]]"`, `test_ids`, `fixture_id`, `base_sha`. Only name work packages this issue owns. Cite the blocking acceptance condition, not simply its state.

## Rationale
Limitation or opportunity; evidence and applicability; what is still a hypothesis.

## Designs
Candidate, alternatives, invariants, fallback and trade-offs. Link shared design only when useful.

## Work package
Owner, immutable base/control, dispatch boundaries and paths, steps, dependencies and clear conditions. Select environment fixture/test IDs. Specify scope, metrics, acceptance, and stop/reopen rules.

## Evidence and decision
Links to experiment records, resulting decision and why. Apply [[POL-INTEGRATION]]: a confirmed local win is eligible for integration even without a wall-clock win; state any concrete reason to keep it opt-in. Integrated/released only when backed by exact Git and release records.
