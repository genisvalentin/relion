# Contributing to RELION optimization

This fork develops faster RELION without silently changing its scientific contract. Human and agent contributors use the same workflow. **Start from `relion-glasgow`, not upstream `master` or an archived experiment.**

## First contribution

1. Read [AGENTS.md](AGENTS.md), the [workflow](docs/contributing/WORKFLOW.md), and the [test contract](docs/contributing/TESTING.md).
2. Search [all issues](https://github.com/tobiassonlab/relion/issues?q=is%3Aissue) and [PRs](https://github.com/tobiassonlab/relion/pulls), including closed decisions. Read the [roadmap](docs/development/02-Roadmap.md) as historical context, not an automatic assignment.
3. Open an issue using a work-package, bug, or fixture form. One deliverable has one owning issue. Obtain an accepted claim before implementation; see [ownership and handoffs](docs/contributing/WORKFLOW.md#ownership-is-not-a-comment-race).
4. Choose a build, machine, scheduler and execution profile suitable for your scope. A laptop, workstation, cluster, container or CPU-only environment is welcome. There is **no required local directory layout, GPU model, rank/thread count, cloud, agent framework or scheduler**. Scientific fixture identity and evidence obligations do not change with the machine.
5. Pin the base/control, commit before evidence-producing builds, and use an isolated branch/worktree. Run the cheapest relevant checks; obtain missing coverage from a named collaborator rather than claiming it passed.
6. Open a draft PR early against `relion-glasgow`, link the owning issue, and attach [evidence](docs/contributing/EVIDENCE.md). Ask for independent review and a maintainer integration decision.

## Pick a contribution path

| Work | Minimum starting point | What it does **not** establish |
|---|---|---|
| Documentation/tooling | `python3 development/collaboration/check.py` and its unit tests | RELION scientific or CUDA correctness |
| CPU/build portability | Your supported CPU build and affected tests | GPU runtime coverage |
| CUDA/kernel work | Affected backend build/link, targeted parity/engagement/fallback tests | Full-refinement quality from a kernel replay alone |
| Scientific/schedule changes | Pre-agreed scientific plan and applicable full-map/transfer gates | Permission to loosen gates after seeing results |
| Performance claims | Matched, unprofiled measurements with a declared estimator and resource profile | Cross-machine gains from old absolute timings |

If data or hardware are missing, say **blocked/not run**. Submit a useful partial contribution or request a testing partner; never substitute fabricated results.

## Maintained developer contract

- [Issue ownership, dependencies, branching and PR lifecycle](docs/contributing/WORKFLOW.md)
- [Testing, heterogeneous compute, scientific gates and budgets](docs/contributing/TESTING.md)
- [Benchmark fixtures, access, versions and registration](benchmarks/README.md)
- [Evidence and run-receipt requirements](docs/contributing/EVIDENCE.md)
- [Review, integration, defaults and releases](docs/contributing/REVIEW-AND-RELEASE.md)
- [Maintainer operations and GitHub settings](docs/contributing/MAINTAINERS.md)
- [Security and data handling](SECURITY.md)
- [Existing build recipes](README-opt.md), [license](LICENSE), [full development archive](README-GitHub.md)

**Authority:** these contributor-facing documents govern new collaborative work. GitHub issues/PRs are authoritative for live ownership, decisions and review. Versioned evidence/fixture contracts live in Git. The imported vault remains provenance and scientific context; archived statuses, absolute paths and machine-specific launchers are not live ownership or universal setup instructions. Do not edit historical receipts to match a new policy. Policy changes require a reviewed PR, a versioned decision and an impact statement.

Respect the existing license and third-party/data terms. Keep dependencies minimal. Be specific and respectful in review: cite a failing path, evidence or an invariant, and record negative results as carefully as successful ones.
