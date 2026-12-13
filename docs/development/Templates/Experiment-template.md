---
type: "experiment"
id: ""
title: ""
issues: []
kind: "comparison"
test_layer: null
fixture_id: null
policy_id: null
execution_state: "planned"
quality_verdict: "not-scored"
performance_verdict: "not-scored"
provenance: ""
artifact_paths: []
---

# Experiment template

Properties: `id`, `type: experiment`, `title`, `issues`, `kind`, `test_layer`, `fixture_id`, `policy_id`, `execution_state`, `quality_verdict`, `performance_verdict`, `provenance`, `artifact_paths`; include `paired_n` and `wall_delta_pct` only when one well-defined paired summary applies.

## Plan
One allowed variable; matched control and independent science reference; revision and fixture IDs; allowed overrides. Define a stopping rule and primary metric before scoring.

## Run receipts
For each unique arm/repeat: full source and base SHA, executable/builder/tool hashes, exact argv/cwd/env, feature setting and backend engagement, fixture manifest, postprocess/scorer identity, rank/threads, seed, hardware/toolchain, load and ordering, warm-up flag, actual refinement/postprocess/scorer exits, outputs and immutable artifact root-relative paths. Keep raw data outside the vault.

## Comparison and conclusion
Record both corrected masked FSC crossings and historical strict verdict where applicable; performance and quality verdicts are independent. Record estimator, spread, exclusions and limitations. Distinguish no measured gain from a measured regression. For a measured kernel or stage improvement with flat wall time, report both metrics independently and link [[POL-INTEGRATION]]. Link issue and review scope; rerun or rescore creates a new record, not a rewrite of old evidence.
