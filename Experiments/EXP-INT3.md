---
type: "experiment"
id: "EXP-INT3"
title: "Combined I27 + I40 integration qualification on beta-gal"
issues: ["[[I27]]", "[[I40]]"]
kind: "comparison"
test_layer: "L3"
fixture_id: "FIX-BG-L3"
policy_id: "POL-GATES"
execution_state: "complete"
quality_verdict: "pass"
performance_verdict: "pass"
provenance: "measured"
source_shas: ["78a07e2ccc5044f5a215bc74249354a31571fd66"]
harness_shas: ["runs/INT3/qualify.py (testbed run dir)"]
artifact_paths: ["runs/INT3/build", "runs/INT3/q1"]
---

# Combined I27 + I40 integration qualification on beta-gal

**Issues:** [[I27]] · [[I40]]

## Plan

- **Source:** `opt/int3` @ `78a07e2c` = `opt/int2` `ac37b9d8` + I27 scoped-default projection reuse + I40 opt-in bounded CTF cache, with the diagnostic tooling removed (review `runs/I27-I40-review/review.md`; port corrections `33d7d5cb`, `88fd5b40`, `78a07e2c`).
- **Executables:** `builds/INT3` (Benchmarking, CUDA 13.2, native sm_89; `runs/INT3/build/{build.log,cubins-*.txt,executables.sha256,native.pass}`; host cache unit tests pass in both modes).
- **Arms (same binary, one variable each):** control = `RELION_T1_ACCURACY_REUSE=0` (original accuracy estimation, cache off); candidate = default (I27 on, cache off); cache-on = default + `RELION_CTF_CACHE=1`.
- **Fixture:** [[FIX-BG-L3]] `fixtures/L3.sh` (n3/j4, pad 1, no MPS), `tools/postproc.sh`, `tools/fsc_metrics.py --gate` vs matched control and pinned `runs/L3/baseline_pad1`. Three alternating pairs (control first in odd pairs). Cache smoke: L2 G3 sub200 MPI.

## Run receipts

- **Cache smoke** (`q1/smoke-*`): all arms exit 0 with CUDA mapping on both followers. Recompute-every-hit diagnostics on both ranks: `compared == hits` (56 on rank 1) and **0 mismatches**. Exclusion counters are present (all 0 on this fixture). Cache-on vs off `compare_runs` shows identical poses.
- **L3:** 7 runs, all `EXIT_CODE 0`, converged, both half-maps present. Postprocessed masked resolution is 3.033 Å for every pair run.

| Pair | First | Control wall (s) | Candidate wall (s) | Δ | FSC vs control | FSC vs pinned (ctl / cand) |
|---|---|---|---|---|---|---|
| 1 | control | 239.7 | 235.4 | −1.80% | PASS (Δ0.143 +0.0007 Å) | PASS / PASS |
| 2 | candidate | 238.6 | 234.8 | −1.61% | PASS (+0.0010 Å) | PASS / PASS |
| 3 | control | 238.8 | 233.5 | −2.21% | PASS (0.0000 Å) | PASS / PASS |

- **Cache-on** (single run, not paired): 225.7 s; vs pinned Δ0.143 = +0.002 Å, Δ0.5 = −0.001 Å; 0.10 Å and strict PASS.
- **Caveat:** an unlocked ~15 s single-core `nvcc` compile (I21 replay) may have overlapped the start of pair 1's control. Excluding pair 1 does not change the sign or size (−1.61%, −2.21%).
- **Accuracy estimates:** final `acc_rot` alternates between 0.504 and 0.505 across runs, and the controls of different pairs differ from each other in the same way. This is run-to-run variation (split-K atomics), not attributable to reuse.

## Comparison and conclusion

The combined default path (I27 reuse on, cache off) passes every quality gate against the matched control and the pinned reference. It is faster in all three alternating pairs (median −1.80% wall, range −1.61% to −2.21%). This is the first repeatable wall gain recorded for I27; [[EXP-T1-ACCURACY]] had a flat wall time on its own control. The opt-in cache also passes on the combined branch. Its single unpaired run is not a timing claim; [[EXP-Q6-BG]] remains its paired evidence.
