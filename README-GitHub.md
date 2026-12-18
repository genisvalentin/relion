# RELION optimization development archive

This is a fork of [3dem/relion](https://github.com/3dem/relion). The `relion-glasgow` default branch contains the unchanged **relion-opt-v16** source tree plus development documentation. See [README-opt.md](README-opt.md) for changes, qualification limits and build instructions.

## Development records

- [Development index](docs/development/00-Index.md), [roadmap](docs/development/02-Roadmap.md), [backlog](docs/development/04-Backlog.md), [results](docs/development/03-Results.md), [release ledger](docs/development/06-Releases.md).
- [GitHub issues](https://github.com/tobiassonlab/relion/issues?q=is%3Aissue) import the live issue records with their original IDs and current open/closed states. Historical metadata is retained; GitHub creation timestamps are import timestamps, not original development dates.
- [GitHub releases](https://github.com/tobiassonlab/relion/releases) correspond to the 16 original annotated release tags. Local tested source archives are attached where available; older releases have GitHub-generated source downloads. No draft artifact is promoted.
- `docs/development` is the current Obsidian vault snapshot; `docs/audit` is the retired audit snapshot. Wikilinks are preserved verbatim. To browse with native links, open either directory as an Obsidian vault. GitHub issue/release bodies use ordinary web links.
- Full independent vault Git histories are preserved on `development-history/live/main` and `development-history/audit/master`; publication snapshot commits preserve pending note edits without modifying the local worktrees.

## Git history and provenance

All original source work-package/integration branches and release tag objects retain their commit IDs and authors. The fork's `master` remains real upstream history; the original local master is preserved as `development-history/source-master`. Recovered dangling commits and obsolete annotated tag objects are explicitly namespaced under `development-history/recovered/`; they are historical experiments, not accepted releases.

The historical branch named `upstream/master-c8a33f5` points to locally authored `9aa02d00`, a tree snapshot of upstream, **not** the authentic upstream commit `c8a33f56`. Its original name and commit are retained for historical fidelity; do not infer upstream ancestry from that name.

No source code was changed or newly benchmarked by publication. Previously reported results retain their original hardware, fixture and scientific-gate limitations. Credentials, raw cryo-EM datasets, maps, scratch directories and rebuildable builds are not publication artifacts. Fork Actions are disabled during this historical import.

New publication-only commits use the verified account name and GitHub noreply address; original commit identities have not been rewritten. The pending E1 note has an invalid live state value `[[Issues.base]]`; its GitHub state is mapped from the committed `backlog` value, with the source note preserved unchanged.

See [publication manifest](docs/github-publication-manifest.json) for exact source identities and archive checksums, and [migration mappings](docs/github-migration.json) once the import is complete.
