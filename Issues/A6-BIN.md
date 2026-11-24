---
type: "issue"
id: "A6-BIN"
title: "Screen orientation-sharing factor before backprojection binning"
aliases: ["F29", "M5"]
area: "science"
state: "backlog"
decision: "pending"
milestone: "later"
priority: 3
owner: "unassigned"
parent: "[[A6]]"
discovered_in: null
blocked_by: ["[[I21]]"]
work_packages: ["M5"]
test_environment: "[[05-Test-Environment]]"
test_ids: []
---

# A6-BIN — Screen orientation-sharing factor before backprojection binning

## Rationale

### Summary (F29 source context)

Within one iteration all particles share the same perturbed orientation grid, and backprojection is linear. For particles in a batch that share a significant (orientation, class), their CTF- and translation-weighted 2D images can be summed first and backprojected once per distinct orientation. This is exact by linearity and divides the 3D scatter work by the sharing factor s. Experiment M5 measures s; after K2 made backprojection cheap on the current kernels, the idea matters mainly inside the batched E-step (A6).

### Evidence (F29 source context)

- The grid perturbation is drawn once per iteration in `expectationSetup` (`ml_optimiser.cpp:4014`), so all particles of an iteration use identical orientations.
- Backprojection touches only pass-1 significant samples (`acc_ml_optimiser_impl.h:2539, 2784, 3410`) and is never a GEMM: it remains a 3D trilinear scatter after [[A0|F24-TensorCore-GEMM-Batching]].
- Measured (K2, per particle): BP 29 µs at L5, 17 µs at L4, 20 µs at G3 ([[K2|F01-BP-Wavg-Atomics]]). Before K2, BP was 25 % of L3 kernel time; after K2 it is a small share.
- Iteration 2 (after the CC first iteration) has very broad posteriors: median 237 significant samples, max 6653, vs ≤20 later; s is largest there and in global iterations.

## Designs

> Historical design options below are retained for provenance. They do not assign package ownership, set present status or supersede the current work package.

### Proposed change / implementation (F29 source context)

- Per batch and (orientation, class): accumulate Σ_b c_b·Σ_t w(b,o,t)·s_t·X_b and the weight image Σ_b c_b²·Σ_t w(b,o,t) as dense 2D sums (GEMM-like), then backproject once per distinct orientation.
- Form batches by sorting particles by prior pose (as A4 does), which raises s in local searches.
- Build inside A6 (wavg GEMM fused with backprojection); not worth a standalone kernel on today's per-particle driver.

### Expected impact (F29 source context)

Model: BP scatter operations ÷ s, with s = #(particle, orientation) pairs / #distinct orientations per batch. Unmeasured; high in global and early iterations, low in late local searches unless batches are pose-sorted.

### Gate / tests (F29 source context)

- **M5:** from L1 captures of significant sets at G3/L4/L5, compute s for batch sizes B ∈ {16, 64, 256}, random vs pose-sorted batches. **Go:** s ≥ 3 in at least one regime that carries a meaningful share of BP time.
- If built: L1/L2 storeWeightedSums timer and BP scatter count; backprojector delta ≤ 1e-5 relative; L3 acceptance rule.

## Work package

- **Parent:** [[A6]]
- **Prerequisites:** [[I21]]. Read each issue decision and check the required scope; closure alone does not clear a block.
- **Test environment:** [[05-Test-Environment]].
- **Owned work packages:** `M5`.

Requires a new L1 BP replay test, not yet registered. Requires an appropriate BP capture, not legacy coarse replay; I21 must explicitly cover or spawn the BP scope before use. A6 can evaluate non-binned variants separately.

## Evidence and decision

No new decision in this migration. See linked reports, if any, for existing limitations.
