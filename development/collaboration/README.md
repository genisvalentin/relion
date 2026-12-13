# Offline collaboration checks

Requires Python 3.8 or newer, standard library only. Reuses the repository's existing `relopt.schema` subset validator; no pip install, raw data, GPU, credentials or network are needed.

```sh
python3 -B development/collaboration/check.py
python3 -B -m unittest discover -s development/collaboration/tests -v
python3 -B development/collaboration/check.py --receipt /path/to/real-receipt.json
```

The default check covers maintained contributor entry documents, local Markdown **target existence** (not heading anchors or remote URL availability), fixture schema/duplicate IDs/recipe-source paths, and a receipt's JSON/schema structure if requested. `--links-only FILE...` is a narrow document check. A receipt template is deliberately invalid until filled; synthetic unit-test metadata is explicitly not experiment evidence. A structural PASS does not prove runtime success, true hashes, data access, scientific quality or performance.

The checker never runs historical launchers, executes a supplied receipt command, follows URLs, downloads fixtures or probes shared machines. Failed/malformed input exits nonzero. Tests use temporary directories and remove them automatically. See [CONTRIBUTING.md](../../CONTRIBUTING.md) and [the evidence contract](../../docs/contributing/EVIDENCE.md).
