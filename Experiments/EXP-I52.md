---
type: "experiment"
id: "EXP-I52"
title: "CTF cache generation eviction + 512 MiB cap: beta-gal and ribosome transfer"
issues: ["[[I52]]", "[[Q6]]"]
kind: "comparison"
test_layer: "L3"
fixture_id: "FIX-BG-L3"
policy_id: "POL-GATES"
execution_state: "complete"
quality_verdict: "pass"
performance_verdict: "bg-gain; ribosome-screen-no-gain"
provenance: "measured"
source_shas: ["bc7668ed5d1ea24285c41193a457bb1e796d5bdf"]
harness_shas: ["09951dbb1c3204978b5dd81f168cd85690d74384"]
artifact_paths: ["runs/I52/build", "runs/I52/bg-1", "runs/I52/rib-1"]
paired_n: 3
wall_delta_pct: -4.52
---

# CTF cache generation eviction + 512 MiB cap

**Issue:** [[I52]] · parent [[Q6]] · fixtures [[FIX-BG-L3]] (primary, `fixture_id`) and [[FIX-RIB-30K]] (Stage B transfer)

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

- **Build:** `runs/I52/build` (`NATIVE_PASS 589e29a5`; `src/` identical to `bc7668ed`; sm_89; both unit-test builds pass).
- **Stage A, beta-gal (`runs/I52/bg-1`): PASS.**
  - Smoke: verify mode, 0 mismatches on both followers (rank 2: 96 compared = 96 hits); stats mode, hits 56/96 with 0 recomputes; poses identical cache on vs off (geodesic max 0.000°).
  - L3, 3 alternating pairs; off/on wall in s, order alternating, pair 1 off first:

| Pair | Off (s) | On (s) | Δ |
|---|---|---|---|
| 1 | 238.5 | 227.4 | −4.67% |
| 2 | 236.5 | 227.0 | −3.99% |
| 3 | 236.7 | 226.0 | −4.53% |

  - Median −4.53%, meeting the ≥ 2% gate; reference [[EXP-Q6-BG]] −3.16% on the older `opt/int2` base (not a like-for-like comparison).
  - Every pair passes FSC vs its control and vs pinned `baseline_pad1` (0.10 Å and strict; max |Δ0.143| 0.0014 Å).
  - Cache per follower: 47,570/47,859 and 46,374/46,662 hits (99.4%), 27 MB payload, 0 evictions, 0 cap bypasses. As predicted, eviction does not trigger on beta-gal.
- **Stage B, ribosome (`runs/I52/rib-1`), frozen Q6 plan argv (no `--preread_images`), same binary:**
  - **Engagement: PASS.** Hits 463,547/469,092 (98.8%) and 455,361/460,908 (98.8%) per follower; key-cap, byte-cap and allocation bypasses all 0; 4,520 evictions (476 MB) per follower; final payload 296 MB. Compare [[EXP-I47]]: 81.8% hits with 16.8% byte-cap bypasses.
  - **Quality:** on vs off passes 0.10 Å (Δ0.143 +0.002 Å, Δ0.5 +0.027 Å; the historical strict check FAILS on the 0.5 crossing). On vs pinned `baseline-30k-r1` passes 0.10 Å and strict (+0.003 / +0.012 Å). Off vs pinned passes both.
  - **Wall (scored screen): cache-on 2,887.5 s vs off 2,648.8 s = +9.01%.** By the predeclared rule (< 1% reduction) this is **"engaged, no transfer gain"**, and no further pairs are run under this plan.
  - **Diagnostic (not scored):** the arms ran different schedules: on 30 expectations, off 28; earlier ribosome runs at this fixture all ran 28. They diverge at iteration 14, where the on arm took an extra expensive step. Before the divergence (iterations 1–13) summed E-step was on 876.3 s vs off 895.9 s (−2.2%; median per iteration −2.2%). The last 12 iterations, aligned from the end, were −7.2%. Coefficient bytes are identical (verify mode), so the divergence reflects the refinement's existing nondeterminism (split-K atomics, thread order), not the cache. GPU clock, temperature and utilisation matched (median 2,145 MHz, 60 °C, ~60% utilisation in both).
  - Maps removed after scoring.
- Maps were removed after scoring (testbed retention rule; FSC receipts stay in `pp/postprocess.star`).

<!-- relopt:begin stage-a-comparison -->
Fixture `FIX-BG-L3`; control **cache off**, candidate **cache on (I52)**; pinned reference `/opt/relion-opt-tools/testbed/runs/L3/baseline_pad1`.

| Pair | First | Control wall (s) | Candidate wall (s) | Δ wall | Expectations (ctl/cand) | Matched E-step Δ | FSC vs control (Δ0.143 / Δ0.5 Å) | 0.10 Å | strict |
|---|---|---|---|---|---|---|---|---|---|
| 1 | off | 238.5 | 227.3 | -4.70% | 21/21 | -3.98% (21 it) | -0.0000 / -0.0000 | PASS | PASS |
| 2 | on | 236.4 | 227.0 | -3.98% | 21/21 | -3.58% (21 it) | -0.0002 / -0.0002 | PASS | PASS |
| 3 | off | 236.7 | 226.0 | -4.52% | 21/21 | -4.75% (21 it) | -0.0008 / -0.0000 | PASS | PASS |

- **Wall:** n = 3, median -4.52%, range -4.70% to -3.98%; same sign in all pairs: yes; order balanced: yes.
- **Quality:** all pairs pass 0.10 Å: yes; strict: yes; max |Δ0.143| 0.0008 Å, max |Δ0.5| 0.0002 Å.
- **Pinned reference:** every arm passes 0.10 Å vs pinned: yes.
<!-- relopt:end stage-a-comparison -->

## Comparison and conclusion

Eviction plus the 512 MiB cap fixes the engagement failure diagnosed in [[EXP-I47]]: ribosome hits rise to 98.8% with zero bypasses, at unchanged quality on both fixtures. On beta-gal the opt-in cache is a replicated −4.5% wall gain (3 pairs, every FSC gate passes). On the ribosome the single scored pair is +9.0% wall time. The likely cause is a run-to-run schedule divergence (30 vs 28 expectations) rather than per-iteration cost: matched iterations are 2–7% faster. A single ribosome pair cannot separate these, so no transfer gain is claimed.

**Decision:** merge the I52 code change into `opt/int3` as **opt-in** (`RELION_CTF_CACHE=1`); test harnesses stay on the work branch. Default enablement would need replicated ribosome pairs, ideally with an iteration-matched E-step metric predeclared, because schedule variance at this fixture is as large as the effect. Not scheduled now.
