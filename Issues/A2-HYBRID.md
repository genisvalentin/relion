---
type: "issue"
id: "A2-HYBRID"
title: "Evaluate hybrid coarse dispatch and host lookahead"
aliases: []
area: "runtime"
state: "closed"
decision: "reject"
milestone: "later"
priority: 3
owner: "unassigned"
parent: "[[A2]]"
discovered_in: null
blocked_by: ["[[A3-SINGLE]]", "[[A3]]"]
work_packages: ["A2-HYBRID"]
test_environment: "[[05-Test-Environment]]"
test_ids: ["L2-G3", "L2-L5", "L3-BG"]
fixture_id: "FIX-BG-L2"
---

# A2-HYBRID — Evaluate hybrid coarse dispatch and host lookahead

## Rationale

When both forced paths are useful in different measured scopes, an online selector may preserve throughput without waiting for a batch. A ready-queue policy is not justified by the existence of two kernels alone.

## Designs

Use the two ready lanes and single-owner descriptor contract in [[A2]]. First eligible ready work can launch; if both lanes are ready, compare expected useful cost and bound the age of sparse groups. Use local slot credits and never wait for a full group if useful single-particle work can launch. Prepare immutable host descriptors for the next batch while the current submission runs. Do not put live particle state on two streams or cross an expectation/assignment lifetime without a proven retirement contract.

### Cross-series implementation contract

Route on ready valid pairs per issued tile, measured reuse and oldest-job wait. Never change a local center, shift grid or significant-parent list to fill a batch. Drain short assignments on the qualified direct or single-particle route; test that no particle commits weighted sums twice.

## Work package

- **Prerequisites:** [[A3-SINGLE]] and [[A3]] supply same-mode forced comparisons and qualified paths, plus [[A2]]'s grouping/lifetime interface through the shared scorer. If there is no evidence that dynamic selection or overlap can add value, close or park this issue instead of wiring a hybrid by default.
- **Test environment:** [[05-Test-Environment]] · [[FIX-BG-L2]] · [[FIX-BG-L3]] for combined/default qualification. Compare original, forced single, forced shared, hybrid without lookahead, and hybrid with bounded immutable lookahead. Run local or otherwise ineligible fallbacks as controls.
- Verify exact-once assignment retirement, no cross-generation reuse, and unchanged scientific selection. Test short assignments, sparse/incompatible groups, resource limits and multiple workers. Report useful scores, fill and age, idle gaps, projection/packing/transfers, live bytes and scoped time. Apply [[POL-INTEGRATION]] without converting a stage result to a wall-time claim.

## Evidence and decision

Pending; no existing result establishes a benefit from hybrid dispatch or lookahead.

**Closed 2026-12-02 (reject, no measurable value).** A hybrid selector needs a scope where both forced paths are useful. On the head the global phase is fully batched (`A2_STATS` on G3/RG3: 1000/1000 particles batched, 0 fallbacks, 0 single-particle v3 blocks) and local searches are ineligible by design (per-particle orientation sets) and host-bound (GPU kernels 31–38% of the L5/RL5 E-step, current-head attribution `runs/HEADPROF/summary.md` (opt/int3 @ 18f23ed4, nsys kernel time / RELION E-step wall per L2 regime, 2026-12-02)). There is no idle-batch wait to remove and no second useful path to select. Reopen only if a layout shows partial batches or batch-fill stalls in `A2_STATS`.
