# Collaborative contributor contract — shipped to GitHub

## Identity and decision

- Owning issue: https://github.com/genisvalentin/relion/issues/143 — closed, accept/completed.
- PR: https://github.com/genisvalentin/relion/pull/145 — merged into `relion-opt`.
- Base: `e541443038cdc61dc600071d8f38edc970194a6c`.
- Implementation/docs commit: `525f8865da8250ff2af6d9dee19bafbe404313fb`.
- Merge: `e57e23e952ff41d8d67e07726b9ca345a365cfa5`.
- User explicitly authorized repository `AGENTS.md` creation when the file tool requested separate consent.
- Bootstrap integrator acted under the owner's instruction to publish the handbook. Independent scoped agent review was used; no separate authenticated GitHub account approval or CI pass was invented. The handbook makes this sole-maintainer bootstrap exception explicit, not a general scientific-review waiver.

## Published entry points

- [CONTRIBUTING.md](https://github.com/genisvalentin/relion/blob/relion-opt/CONTRIBUTING.md) — newcomer entry route and source-of-truth hierarchy.
- [AGENTS.md](https://github.com/genisvalentin/relion/blob/relion-opt/AGENTS.md) — agent guardrails and accountable handoffs.
- `docs/contributing/WORKFLOW.md` — one owning issue per package, acceptance-based dependency edges, mutually exclusive state/decision labels, serialized claim grants, unique account/session identity, leases/progress/reassignment, isolated branches/worktrees and PRs.
- `docs/contributing/TESTING.md` — portable execution versus fixed scientific identity, test layers, scientific gates, budgets and coverage partners.
- `benchmarks/README.md`, `fixtures.json`, `fixtures.schema.json` — ten fixture contracts, access/version/qualification limits and registration process.
- `benchmarks/legacy/` — previously omitted parity JSONs copied verbatim, not changed to fit new results.
- `docs/contributing/EVIDENCE.md`, receipt schema/template — full source/binary/input/scorer identities, explicit child exits, observed path, raw samples/quality verdicts, retention and cleanup.
- `docs/contributing/REVIEW-AND-RELEASE.md` — independent review, credible local gains, default/rollback scope, one integration L3 by default, preservation of benchmarked SHAs and explicit release authority.
- `docs/contributing/MAINTAINERS.md`, `SECURITY.md`, CODEOWNERS — roles, advisory versus enforced settings, safe automation, minimal dependencies and data licensing/confidentiality.
- GitHub work-package and fixture forms, updated bug template and PR template; corresponding routing/state labels created and read back.
- `development/collaboration/` — offline stdlib target/catalog/schema checks and regression tests, reusing the existing relopt schema validator. No new dependency.
- `.github/workflows/collaboration.yml` — lightweight read-only hosted metadata check, checkout pinned to the verified v7 tag commit. Inherited expensive upstream build matrix changed to manual-only.

## Architectural decisions

1. GitHub issues/PRs own live assignments/decisions; Git owns versioned code, fixtures/protocols and evidence. Imported vault states and absolute workstation paths remain provenance, not a second live assignment queue or universal setup.
2. Contributors choose machine, launcher, scheduler/container, directories and valid rank/thread layout. Scientific input/half/mask/reference/seed/padding/sampling/postprocessing identity remains fixed; candidate/control execution profiles must be matched for attribution. Native coverage, compile coverage, PTX/JIT smoke and runtime speed are separate claims.
3. A claim comment or label is not an atomic lock. A named coordinator serializes grants/reassignment and checks package/path conflicts. Claim ownership and shared-compute permission are separate. Lease expiry never authorizes destruction of another owner's jobs/files.
4. Historical gates conflict: the index says absolute 0.10 Å at both crossings, older POL-GATES/roadmap also say one-sided +0.10 Å; old run budgets differ too. New-work policy `collaboration-v1` explicitly takes the conservative absolute envelope, retains strict/legacy verdicts separately and preserves historical receipts/scorers. Kernel/stage parity stays separate. Default work-package qualification, separately approved formal timing claims and the one-run integration budget are distinguished.
5. Qualified stage/local improvements can integrate even with flat full-runtime timing; changes have scoped default/fallback/opt-out, and combined defaults need qualification before release. A merge is not a release.
6. Canonical fixture definition is not a ready-to-download bundle. Missing access/manifests/permissions are explicit; no canonical digests, raw data or measurements are fabricated. Separate owning package: https://github.com/genisvalentin/relion/issues/144 — backlog/blocked/pending, unassigned.

## Verification

- Executed on actual Python **3.13.18**: offline contributor-document/catalog checks PASS; **16/16** unittest checks PASS, including after fetching the remote merged tree.
- New code parses with Python 3.8 grammar and a missing-3.9-path-API simulation passes. This is **not** a native Python 3.8 runtime result.
- Independent reviewer first found JSON numeric-overflow acceptance, Python bool-versus-int `const` laxity and a 3.9-only Path API. Parent reproduced/fixed with failing-then-passing tests; re-review passed with no security/logic blockers. Empty link targets/no-selected-check false passes also fixed. Nonblocking limitation: the simple Markdown checker does not parse arbitrary nested-parenthesis filenames; it validates target existence, not heading anchors or remote URL availability.
- Real legacy originals match published bytes. SHA-256: `thresholds.json` = `5634a295429fa04eabfa4c51933c23b42e7d2a67bbffcfac337e5e5d039d2f72`; `thresholds_pad1.json` = `37917fdefbda844b620c6d3c3de432bb29c9b7d4fc913ddbecfe8fbea5ea2c9c`.
- GitHub PR merge state and exact merge SHA read back. Recursive remote tree is untruncated; **all 28 changed file blob IDs match** the local merged tree.
- GitHub recognizes both workflow definitions. Global Actions remain disabled; no live CI job, GPU job, full RELION build/scientific qualification, protection rule or runner registration was claimed/enabled.
- `src`, `cmake`, CMakeLists, production `tests`, pyproject, README-opt and archived scientific receipts are unchanged from the base. No release tag created.
- Scoped credential-pattern, syntax and whitespace checks passed. File-tool YAML syntax checks were used; no optional YAML package was installed.
- Local machine-readable verification: `/workspace/projects/RELION-opt/collaboration-final-verification.json`. Read-only extraction artifact: `collaboration-fixture-extraction.json` (mechanical source data, not new fixture qualification).

The existing dirty E1 state/schema problem is not repaired or silently overwritten by this work. Temporary contributor checkouts/caches are removed after final remote verification; the code and Git history remain on GitHub.
