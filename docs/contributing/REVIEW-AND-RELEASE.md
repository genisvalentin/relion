# Review, integration, defaults and releases

## Review responsibilities

The author/issue owner supplies a bounded change and honest evidence; a reviewer independent of the implementation checks it; an authorized integrator accepts/merges it. A human maintainer is accountable for project decisions even when agents perform the work. Initial maintainer: [genisvalentin](https://github.com/genisvalentin); [CODEOWNERS](../../.github/CODEOWNERS) is review routing, not a promise that protection is enforced.

Review at least:

- Design/invariants against the actual affected call path, guards, callers and unsupported modes.
- Lifetime/ownership, CUDA streams/events and host/device race/error paths; MPI rank symmetry/collectives; workspace capacity/fallback; initialization/teardown and cleanup.
- Numerical precision, sampling/priors/halves/mask/postprocessing identity and scientific gate scope. Stage parity is not replaceable with final-map tolerance.
- Portability: affected CPU/CUDA/backends and architectures, memory constraints, source/archive builds and absence of accidental host-path assumptions. No claim beyond measured coverage.
- Reproducible source/binary/input/scorer identities, observed path, separate child exits and raw measurements. Regression/resource/maintenance costs, code clarity, dependency necessity and security.
- Exact issue ownership, no scope creep/duplicate package, usable rollback and updated developer/user documentation.

Request changes with a file/path and concrete failure or violated contract. The author cannot mark their own implementation independently approved. With shared accounts, record distinct agent identities and reviewer provenance; automated review is not a separate authenticated GitHub approval.

## Integration is not a headline speedup contest

The [vault integration policy](../development/Protocols/POL-INTEGRATION.md) accepts a credible repeatable gain in a relevant kernel/stage/workload even if full-refinement wall time is flat. Correctness/scientific gates, safe dispatch/fallback, material regressions and maintenance risk still matter. Operation counts, predicted gains and noisy one-offs are not measured improvements.

Qualified useful changes should be default-on in their validated scope, with an opt-out/guard for rollback. Keep opt-in only for an explicit unresolved risk/coverage gap, not merely because total wall time was flat. Combined defaults must be qualified before release. One fixture showing a real gain can justify integration; it does not imply universal speedup.

**Default integration budget:** one applicable L3 integration run to catch interaction/quality problems; smoke/check modes cover engagement/fallback. The work package's measurements own its speed claim. Do not launch repeated integration brackets or redo completed old campaigns without an approved new question. Scope exceptions are written in the issue before execution.

Merge with a **merge commit**, preserving evidence-bearing commits and original authors. No automatic squash/rebase of measured history. An integrator may ask for another targeted check if the merged tree materially differs. Close/update the issue with acceptance, merged SHA, qualified modes, remaining gaps and links; never mark an unmerged PR released.

## Bootstrap exception

The initial repository has one named maintainer. That maintainer may explicitly authorize a documentation-only/bootstrap PR to merge after recorded independent read-through and executed local checks, even without a second GitHub account approval. Record the exception in the PR. This does not waive code/scientific review or allow an agent to bypass required protections. Add qualified maintainers/reviewers rather than inventing approvals or permanently normalizing self-review.

## Releases are explicit maintainer decisions

A merge is not permission to tag or upload a release. Only the authorized integrator creates the next immutable annotated `relion-opt-vN` tag after qualifying the combined default tree. Keep source/control SHAs, build/install/launch receipts, native target coverage, final-map or mode-specific gates, rollback checks and limitations. Protect existing tags; never retag an old release to fix it.

Build/distribute from the exact tag in a clean source/archive tree. Verify the archive against tagged files, record SHA-256, exercise the installed artifact and read back uploaded bytes/hashes. Notes state what changed, default/enable/opt-out instructions, exact supported paths, measured scope/hardware, failures/unknowns and transfer limitations. List only shipped changes; accepted but untagged work is Unreleased. Never promote a draft or substitute a new archive as an original historical tested delivery.

Keep the release ledger linked to GitHub releases. Public artifacts must have an intentional retention/access/license plan and no secrets/raw confidential data. No deployment into a running job or automatic replacement of users' binaries.
