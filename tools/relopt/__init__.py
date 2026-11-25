"""relopt — stdlib-only helpers for the RELION CUDA optimisation project.

Modules
-------
logs       parse relion_refine(_mpi) stdout logs (iterations, sampling, -DTIMING tables, auto-refine state)
artifacts  parse testbed artifacts: CTF-cache reports, fsc_metrics gate output, compare_runs text, postprocess.star FSC
stats      paired wall comparisons and iteration-matched E-step comparisons
nsys       stream-aggregate nsys sqlite exports (kernels, copies by memory kind, API time, GPU busy union)
schema     JSON Schema (subset) validator and the project schemas in relopt/schemas/
vault      Obsidian vault access: flat frontmatter read/write, generated sections, Bases (.base) views
report     render Markdown experiment sections from summaries
cli        `python3 -m relopt ...` (run from the vault's tools/ directory or with it on PYTHONPATH)
"""
__version__ = '0.1.0'
