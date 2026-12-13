# Historical development testbed sources

These are publication-time snapshots of the previously unversioned local testbed helpers, fixture recipes, experiment drivers and experimental source variants. They are preserved for reproducibility and historical context, not represented as current production code or as newly qualified experiments. Original absolute paths and experimental failures are deliberately retained.

Included: source/script/documentation files under `tools`, `fixtures`, `l1bench`, `runs` and `reports`, plus the testbed ownership/locking/run wrappers. Excluded: raw STAR/particle/map datasets, generated outputs and maps, compiler binaries/objects, downloaded dependencies, exported source duplicates, build trees and caches. Fixture recipes still require the original datasets at their documented locations. Evidence and result decisions are in `docs/development` and `docs/audit`; no raw scientific data is distributed here.

The core measurement toolkit self-test was executed at publication against the retained local real benchmark dataset: **19/19 checks passed**. Temporary outputs were cleaned after verification (temporary-directory contexts plus explicit dry-run cleanup). This does not newly qualify all historical drivers or rerun RELION GPU refinements.

The vault checker reports the inherited dirty E1 state/schema error documented in README-GitHub.md; that unrelated source note was preserved rather than silently repaired.
