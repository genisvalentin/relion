---
type: "issue"
id: "Q5b"
title: "Retire remaining per-particle CUDA transfers and workspace overhead"
aliases: []
area: "runtime"
state: "tracking"
decision: "pending"
milestone: "next"
priority: 3
owner: "unassigned"
parent: null
discovered_in: null
blocked_by: []
work_packages: []
test_environment: "[[05-Test-Environment]]"
test_ids: []
---

# Q5b — Retire remaining per-particle CUDA transfers and workspace overhead

## Rationale

[[Q5]] removed the first sync/copy batch. The remaining runtime inventory has different lifetime and dispatch risks.

Scope: remaining [[Q5]] items: pinned host buffers, persistent device workspace, CTF arrays on the GPU, [[I14]]/[[I16]]/[[I17]].

## Designs

Use `reports/Q5-sync-inventory.md` for original candidate definitions. Preserve separate acceptance for device workspace, host staging, and upload reuse.

## Work package

- **Test environment:** [[05-Test-Environment]].

Portfolio only, not dispatchable. Sequence only the child with an evidence-backed scope. No blanket host pinning, and no assumed integration or speedup from an opt-in result.

## Evidence and decision

No new decision in this migration. See linked reports, if any, for existing limitations.

<!-- relopt:begin evidence-links -->
Evidence: [[EXP-P1]]
<!-- relopt:end evidence-links -->

