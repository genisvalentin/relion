# Maintainer operations

This is a proposed operating contract adopted with the contributor-handbook PR, not a claim that every GitHub protection is enabled. Initial accountable maintainer/release integrator: `genisvalentin`; add qualified maintainers/reviewers via a reviewed PR and CODEOWNERS changes. Delegate narrow claim/resource-coordination authority explicitly.

## Triage and scheduling

- Search for duplicates and read source evidence. Give each deliverable one issue owner; separate tracking portfolios, accepted prerequisites and readiness from resource authorization. Keep roadmap initiative-level, tactical state in GitHub issues, evidence in versioned records.
- Create/maintain the documented `state:*`, `decision:*`, `blocked` and `kind:*` labels. Use one state and decision label; check open/closed consistency. Templates are intake, not automatic approval.
- Serialize accepted claims and reassignment. GitHub labels/assignees/comments do not implement compare-and-swap leases. A named coordinator arbitrates collisions, checks handoffs/jobs and posts the accepted record.
- Each shared resource has its own owner/queue/locking policy; do not impose the old laptop's paths, power setup, memory quota or one-driver lock on contributors' independent machines.

## Recommended GitHub controls

Before enabling required protections, make sure another eligible reviewer/check producer exists; do not strand a one-maintainer bootstrap repository.

1. Protect `relion-glasgow` from deletion/force-push; require PRs and resolved review conversations. Require independent approval/code-owner review once eligible reviewers exist. Apply sensible emergency handling with an auditable reason, not silent administrator bypass.
2. Prefer merge commits for evidence-bearing work. Disable squash/rebase merging if the team wants server enforcement; do not rewrite existing scientific SHAs/tags. Protect `relion-opt-v*` and restrict release/tag creation to integrators.
3. Restrict Actions token permissions to read-only by default. Never execute untrusted fork code on a privileged/shared self-hosted runner with credentials or private data. CPU/GPU matrices and paid/resource-intensive jobs are opt-in and owner-approved.
4. The new **Collaboration contract** workflow checks only docs/metadata on a hosted disposable runner and uses a pinned checkout action. The inherited upstream build matrix is manual-only, not a required universal environment. This change does not enable Actions globally or register a GPU runner.
5. Actions were disabled during historical import. If enabling them, first review workflows and permissions, then observe a real successful run before making its exact check name required. Missing/disabled CI is not a green check. Contributors may supply equivalent local basic-check receipts; scientific tests still follow the selected per-issue plan.
6. GitHub template/CODEOWNERS discovery uses the default branch. Keep `relion-glasgow` as the contributor default; keep `master` for upstream history. Read back settings after any administrative write; do not merely document a setting as if it were active.

## Integration and release

Use the [review/release checklist](REVIEW-AND-RELEASE.md). Budget one applicable integration L3, not an automatic repeated campaign. Validate combined defaults/rollback and required transfer coverage. Accept a credible relevant local gain without inventing full-runtime credit. Keep historical fixture versions/results immutable and document retired/missing inputs honestly.

## Policy provenance and conflicts

This contract derives from the vault [index](../development/00-Index.md), [issue template](../development/Templates/Issue-template.md), [experiment template](../development/Templates/Experiment-template.md), [test environment](../development/05-Test-Environment.md), [gates](../development/Protocols/POL-GATES.md), [integration policy](../development/Protocols/POL-INTEGRATION.md) and [release ledger](../development/06-Releases.md).

The archive has conflicting absolute/one-sided final-map language, numeric/prose L2 tolerances and old/new run budgets. [TESTING.md](TESTING.md) makes a conservative new-work `collaboration-v1` decision explicit: absolute 0.10 Å at both crossings, issue-scoped parity, cheap work-package qualification versus separately authorized formal claims, and one integration run. Do not change the archived evidence/scorer to hide those conflicts. A policy update needs a reviewed/versioned decision with impact on outstanding work and fixtures.

## Health review

At integration/release milestones, review open ownership leases, blocked dependencies/access gaps, unmerged qualified branches, known regressions/coverage holes, artifact retention and roadmap priorities. Archive decided experiments without deleting their receipts or only replay inputs. Review default-policy, data-access/licensing, contributor permission and reviewer coverage as the team grows.
