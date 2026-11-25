# Migration verification

This new vault is independent of the original. No build, GPU experiment, scorer or test launcher was run. Imported outcomes remain reported historical evidence.

## Static check

From the vault root:

```bash
python3 tools/check_vault.py --testbed /opt/relion-opt-tools/testbed
```

Omit `--testbed` for an offline document-only check. It checks note links, dependency/parent cycles, one work-package owner, legacy destinations, test/fixture names, and parsed Bases structure. With the testbed mounted it also checks existing artifact paths, exact Git object references, and selected release ancestry. This is not verification of historical run quality or rendering in Obsidian.

## Independent fresh-agent handoff

Starting at [[00-Index]], a reviewer found [[I47]], explained the ribosome grid-cap rationale, located its exact base and existing-retention control, selected the source of the launcher and postprocess recipe, identified the fresh output paths, scorer, quality gates and lock order, and explained the stop conditions without running anything. The review distinguished [[EXP-Q6-BG]] (replicated beta-gal opt-in), [[EXP-Q6-RIB]] (single transfer pair with no observed gain), [[EXP-Q6-GRID]] (untimed diagnostic), and [[06-Releases#v1 — relion-opt-v1|REL-v1]] (none of these experiments establishes release inclusion).

The separate consistency review confirmed that [[EXP-Q5-CORRECT]] (legacy I42) qualifies two independent fixes without adding an implementation owner. [[A0]] and [[G0]] are portfolios, not dispatch items; reduced precision and graph capture have scoped prerequisites distinct from the FP32/AOT paths. The historical schedule rejections and setup-assisted headline do not contribute code-only release credit.

The Obsidian UI was not run in this environment. Open the new folder as a vault, then use the three embedded Bases on [[04-Backlog]], [[02-Roadmap]], and [[03-Results]].
