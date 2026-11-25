---
type: "experiment"
id: "EXP-J8"
title: "Layout: 8 vs 4 threads per MPI follower on beta-gal L3 (setup effect, not code)"
issues: ["[[T1]]"]
kind: "comparison"
test_layer: "L3"
fixture_id: "FIX-BG-L3"
policy_id: "POL-GATES"
execution_state: "planned"
quality_verdict: "not-scored"
performance_verdict: "not-scored"
provenance: "measured"
source_shas: []
harness_shas: []
artifact_paths: []
---

# Layout: 8 vs 4 threads per MPI follower on beta-gal L3 (setup effect, not code)

**Issues:** [[T1]]

## Plan (predeclared before any run)

**Authorisation:** user instruction (2026-11-25): "you can also increase the number of threads per mpi to 8". This is a **setup/layout effect** and is reported separately from code-only gains (operating instruction 4). The code-only fixture layout stays n3/j4 for code accounting unless the user re-pins it.

- **Single variable:** `--j 8` vs `--j 4` (fixture `NTHREADS`); same build `builds/I52` (`opt/int3` @ `c1424c86` src), n3, pad 1, `--pool 30`, unchanged scientific flags, no MPS. Default configuration (CTF cache off).
- **Resources:** container quota of 16 CPUs (`cpu.max`), 24 GiB memory, 22 logical CPUs. j8 uses 2 × 8 workers.
- **Runner:** `tests/l3_pairs.sh` on `bench/harness` @ `b9117164`; 3 alternating pairs, pair 1 j4 first.
- **Gates:** every pair passes 0.10 Å corrected masked FSC vs its j4 control and vs pinned `runs/L3/baseline_pad1`. A layout gain needs a median wall reduction ≥ 2% with the same sign in all 3 pairs. Schedule divergence is reported (iteration-matched E-step).

## Run receipts

Pending.

## Comparison and conclusion

Pending.
