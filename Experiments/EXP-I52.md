---
type: "experiment"
id: "EXP-I52"
title: "CTF cache generation eviction + 512 MiB cap: beta-gal and ribosome transfer"
issues: ["[[I52]]", "[[Q6]]"]
kind: "comparison"
test_layer: "L3"
fixture_id: "FIX-BG-L3, FIX-RIB-30K"
policy_id: "POL-GATES"
execution_state: "planned"
quality_verdict: "not-scored"
performance_verdict: "not-scored"
provenance: "measured"
source_shas: ["bc7668ed"]
harness_shas: ["09951dbb"]
artifact_paths: ["runs/I52/build"]
---

# CTF cache generation eviction + 512 MiB cap

**Issue:** [[I52]] · parent [[Q6]]

## Plan (predeclared before any run)

**Unit gate (passed before build, `bc7668ed`):** `tests/acc_ctf_cache.cpp`, normal and ASan/UBSan builds, covering:
- eviction order (oldest generation first) and protection of current-generation entries;
- key-cap eviction;
- readers concurrent with eviction;
- a hit reference outliving eviction of its own entry; the raw-pointer negative control is detected as heap-use-after-free;
- a ribosome-like 30-iteration grid-churn simulation with zero key-cap and byte-cap bypasses.

**Native build gate:** `tests/i52_build.sh`, which produces sm_89 cubins and reruns the unit tests in both builds.

**Stage A — beta-gal (fastest; `i52_qualify.sh bg <c> 3`), same binary with env arms:**
- **L2 smoke (G3 sub200, MPI n3/j4):** verify mode gives 0 mismatches with `compared == hits > 0` on both followers; stats mode gives hits > 0 with no recompute; poses identical cache-on vs off.
- **L3:** 3 alternating pairs, cache off vs cache on (`STATS_DIR`). Quality: every pair passes the 0.10 Å and strict FSC gates vs its control and vs the pinned `runs/L3/baseline_pad1`. Performance: median paired wall reduction ≥ 2%. This is the regression check for the eviction/refcount overhead; [[EXP-Q6-BG]] measured −3.16% before I52. Eviction is not expected to trigger on beta-gal; reported, not gated.

**Stage B — ribosome transfer ([[FIX-RIB-30K]], frozen Q6 plan argv; `i52_qualify.sh rib <c>`), run only if Stage A passes:**
- **Arm 1: cache on with `STATS_DIR` (timed).** Engagement gate on both followers: `key_cap == 0`, `byte_cap == 0`, `allocation == 0`, hits ≥ 90% of eligible. On failure, stop: no control run and no timing claim.
- **Arm 2: cache off (same binary), run only if the engagement gate passes.** Quality: on vs off and both vs pinned `baseline-30k-r1` pass the 0.10 Å and strict gates. Performance: this single pair is a **screen**. A wall-time reduction ≥ 1% justifies 2 further alternating pairs before any transfer claim; < 1% is recorded as "engaged, no transfer gain".

## Run receipts

Pending.

## Comparison and conclusion

Pending.
