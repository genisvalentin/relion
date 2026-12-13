# Vault tools

Stdlib-only Python (3.11+). Run from this directory: `python3 -m relopt <command>`. No packages to install.

| Tool | Purpose |
|---|---|
| `check_vault.py [--testbed DIR]` | Static vault validation: links, issue/experiment rules, dependency cycles, crosswalk, Bases shape, **frontmatter JSON schemas**, and (with `--testbed`) artifact paths, commit pointers and release tags from `06-Releases.md`. Run it before every vault commit. |
| `relopt/` | Parsers, statistics, nsys aggregation, schemas, vault and Bases editing, report rendering, CLI. |
| `tests/test_relopt.py` | `python3 -m unittest discover -s tests -v`. Synthetic cases always run; real-data cases read testbed runs and skip if those are gone. |

## Commands

```bash
python3 -m relopt log  RUN_DIR_OR_LOG [--iterations] [--json out.json]   # RELION log -> JSON
python3 -m relopt run  RUN_DIR [--arm NAME] [--json out.json]            # log + FSC + cache reports (schema-checked)
python3 -m relopt fsc  REF_DIR CAND_DIR...                               # 0.10 Å and strict gates from pp/postprocess.star
python3 -m relopt itercmp CAND_RUN CTL_RUN                               # iteration-matched E-step, schedule divergence
python3 -m relopt compare --fixture FIX-BG-L3 --control off --candidate on \
        --pair CTL1 CAND1 off --pair CTL2 CAND2 on --pair CTL3 CAND3 off \
        [--pinned runs/L3/baseline_pad1] [--json cmp.json] [--md cmp.md]  # paired comparison + Markdown table
python3 -m relopt nsys r1.sqlite [--trace cuda] [--json] [--md]          # kernels, copies by memory kind, API, busy union
python3 -m relopt schema list | schema validate NAME FILE.json
python3 -m relopt exp new EXP-X --title "..." --issue I52 --layer L3 --fixture FIX-BG-L3   # also backlinks the issue
python3 -m relopt exp set EXP-X paired_n=3 wall_delta_pct=-4.53 execution_state='"complete"'
python3 -m relopt exp put EXP-X bg-comparison --heading "Run receipts" --file cmp.md     # idempotent generated block
python3 -m relopt exp link EXP-X I52
python3 -m relopt base show ../Views/Experiments.base
python3 -m relopt base add-column ../Views/Experiments.base execution_state --view "All evidence" --after fixture_id
python3 -m relopt check [--testbed /opt/relion-opt-tools/testbed]
```

`exp set` values are parsed as JSON when possible (`paired_n=3`, `issues='["[[I52]]"]'`), otherwise taken as strings. It refuses to save frontmatter that fails `experiment-frontmatter.schema.json`.

## Conventions the tools encode

- **Generated blocks:** report tables live between `<!-- relopt:begin NAME -->` and `<!-- relopt:end NAME -->`. Re-running replaces only that block; hand-written analysis is never touched. Frontmatter edits keep key order and unrelated lines; untouched notes and `.base` files re-serialise byte-identically (tested).
- **Bases** (`Views/*.base`) read only frontmatter. Updating `paired_n`, `wall_delta_pct`, `execution_state` and the verdicts through `exp set` is how results reach the Bases tables. `check_vault.py` requires `wall_delta_pct` to come with `kind: comparison` and `paired_n > 0`.
- **Wall estimator:** per-pair `candidate/control − 1` using the launcher's `WALL_SECONDS` (0.1 s resolution); median, range, sign consistency and order balance. POL-GATES needs ≥ 3 alternating pairs for a performance claim.
- **Schedule and geometry divergence:** auto-refine is not bitwise deterministic. Differences in iteration IDs, angular/translation sampling or (when reported in both logs) actual Fourier windows end the comparable prefix. `log --iterations` attaches window and I82/I85 rank-engagement lines by their explicit iteration numbers, even if stdout/stderr order differs. In `itercmp`, missing window telemetry (e.g. v12) is unknown, not a match; check `fourier_windows_compared` and mismatches. The E-step delta uses only iterations with timers in both logs (`matched_timed_iterations`); a standard Release run with no E-step timing cannot yield a per-iteration speedup from this parser. Whole-job wall and masked FSC remain separate evidence.
- **FSC:** `artifacts.fsc_metrics` re-implements `testbed/tools/fsc_metrics.py` in pure Python (same interpolation, float64). Tests check it against the recorded gate output.
- **nsys:** exports are multi-GB. Never copy them to `/tmp` (512 MiB tmpfs); SQLite's temp store is pointed at a directory next to the export and removed afterwards. `WALL_SECONDS` of a traced run includes nsys report generation after the application exits. On v7 the application itself ran 12–15% longer under `-t cuda` (BG L3 it000→end 149.0 vs 133.3 s; [[EXP-X10-PROFILE]]), so treat API durations from traced runs as somewhat inflated; kernel durations are fine. `nsys -d N` terminates the application when the window closes (EXIT 143 under MPI, rank streams lost); use `-y` with an iteration limit instead.
- **Writing in this vault:** Hermes `write_file`/`patch` misreport hash mismatches here. Check the file on disk (`tail`, `python3 -c 'import ast…'`) rather than rewriting it.

## Schemas (`relopt/schemas/`)

`run-summary`, `paired-comparison`, `nsys-summary`, `experiment-frontmatter`, `issue-frontmatter` (JSON Schema 2020-12 subset; validator in `relopt/schema.py`). The frontmatter schemas follow the vault's actual vocabulary: `milestone` includes `history`, and imported historical experiments have no `execution_state`.
