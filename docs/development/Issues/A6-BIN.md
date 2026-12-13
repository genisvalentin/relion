---
type: "issue"
id: "A6-BIN"
title: "Screen orientation-sharing factor before backprojection binning"
aliases: ["M5"]
area: "science"
state: "closed"
decision: "reject"
milestone: "later"
priority: 3
owner: "unassigned"
parent: "[[A6]]"
discovered_in: null
blocked_by: ["[[I51]]"]
work_packages: ["M5"]
test_environment: "[[05-Test-Environment]]"
test_ids: []
---

# A6-BIN — Screen orientation-sharing factor before backprojection binning

## Rationale

### Summary

The global perturbation may be common, but effective per-particle transforms and eligible views need not match. Backprojection is linear for contributions with the same effective projection and destination. For particles in a batch that share a significant (orientation, class), their CTF- and translation-weighted 2D images can be summed first and backprojected once per distinct orientation. This is exact by linearity and divides the 3D scatter work by the sharing factor s. Experiment [[POL-GATES#M5 — Orientation sharing|M5]] measures s; after [[K2]] made backprojection cheap on the current kernels, the idea matters mainly inside the batched E-step ([[A6]]).

### Evidence

- The grid perturbation is drawn once per iteration in `expectationSetup` (`ml_optimiser.cpp:4014`), but per-particle plans can change the effective views. Count sharing only after matching actual transforms and destination backprojectors.
- Backprojection touches only pass-1 significant samples (`acc_ml_optimiser_impl.h:2539, 2784, 3410`) and is never a GEMM: it remains a 3D trilinear scatter after [[A0]].
- Measured ([[K2]], per particle): BP 29 µs at [[05-Test-Environment#Available tests|L5]], 17 µs at [[05-Test-Environment#Available tests|L4]], 20 µs at [[05-Test-Environment#Available tests|G3]] ([[K2]]). Before [[K2]], BP was 25 % of [[05-Test-Environment#Available tests|L3]] kernel time; after [[K2]] it is a small share.
- Iteration 2 (after the CC first iteration) has very broad posteriors: median 237 significant samples, max 6653, vs ≤20 later; s is largest there and in global iterations.

## Designs

> Candidate designs and estimates are not qualification evidence. Current ownership and acceptance are below.

### Proposed change / implementation

- Per batch and (orientation, class): accumulate Σ_b c_b·Σ_t w(b,o,t)·s_t·X_b and the weight image Σ_b c_b²·Σ_t w(b,o,t) as dense 2D sums (GEMM-like), then backproject once per distinct orientation.
- Form batches by sorting particles by prior pose (as [[A4]] does), which raises s in local searches.
- Build inside [[A6]] (wavg GEMM fused with backprojection); not worth a standalone kernel on today's per-particle driver.

### Expected impact

Model: BP scatter operations ÷ s, with s = #(particle, orientation) pairs / #distinct orientations per batch. Unmeasured; high in global and early iterations, low in late local searches unless batches are pose-sorted.

### Gate / tests

- **[[POL-GATES#M5 — Orientation sharing|M5]]:** from [[05-Test-Environment#Available tests|L1]] captures of significant sets at [[05-Test-Environment#Available tests|G3]]/[[05-Test-Environment#Available tests|L4]]/[[05-Test-Environment#Available tests|L5]], compute s for batch sizes B ∈ {16, 64, 256}, random vs pose-sorted batches. **Go:** s ≥ 3 in at least one regime that carries a meaningful share of BP time.
- If built: [[05-Test-Environment#Available tests|L1]]/[[05-Test-Environment#Available tests|L2]] storeWeightedSums timer and BP scatter count; backprojector delta ≤ 1e-5 relative; [[05-Test-Environment#Available tests|L3]] acceptance rule.

## Work package

- **Prerequisite:** [[I51]] supplies the stage-matched BP capture and identity map. A coarse replay or matching orientation labels alone cannot clear it.
- **Test environment:** [[05-Test-Environment]] · [[FIX-BG-L2]]. Count exactly shared effective transformations and destinations, and report validity and sharing as well as cost. Only attempt binning if the M5 result justifies it under the tested geometry. [[A6]] can evaluate non-binned work independently.

## Evidence and decision

**Closed by upper bound (2026-11-25, current head `4e887dad`):** after [[K2]], backprojection costs 17–29 µs per particle. On [[FIX-BG-L3]] that is at most ≈4501 × 20 updates × 30 µs ≈ 2.7 s of 168.7 s, **≤1.6% of wall**. On HA and the ribosome the per-particle E-step costs milliseconds, so the share is smaller still. Orientation sharing can only remove part of that. No experiment can pay back the complexity. **Reject.** Reopen only if a batched E-step ([[A6]]) makes backprojection a measured bottleneck.

No new decision in this migration. See linked reports, if any, for existing limitations.
