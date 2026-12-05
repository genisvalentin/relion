---
type: "experiment"
id: "EXP-H7-JSCALE"
title: "--j scaling of the opt/int6 head on FIX-BG-L3 with FSC gates: --j 8 is the new operating point (90.7 s, 6.6x vs v1)"
issues: ["[[H7]]"]
kind: "comparison"
test_layer: "L3"
fixture_id: "FIX-BG-L3"
policy_id: "POL-GATES"
execution_state: "complete"
quality_verdict: "pass"
performance_verdict: "gain"
provenance: "measured"
source_shas: ["342ae688668593ec8343a4c04290090dc47d09b1"]
harness_shas: []
artifact_paths: ["runs/H7/s7/jscale.sh", "runs/H7/s7/jscale.out", "runs/H7/s7/jscale", "runs/H7/jsweep.sh", "runs/H7/jsweep.out"]
---

# --j scaling of the opt/int6 head (FIX-BG-L3, gated)

**Rule (user, 2026-12-05):**

- Raising `--j` counts as a valid speedup. On v1, more threads made runs slower because of bottlenecks this project has since removed: one core per MPI rank ([[H4]] BB6 affinity), allocator churn ([[H8]]) and the serial M-step ([[I49]], [[I59]]).
- MPS and rank or GPU layouts stay excluded.

**Setup:**

- Head build `builds/I59` = `opt/int6` @ `342ae688`, unchanged fixture flags except `--j` (`NTHREADS`).
- Order j4, j8, j10, j12, j12, j10, j8, j4, all in one session on AC (`jscale.sh`).
- The container is capped at 16 CPUs (`cpu.max 1600000 100000`) on a 22-thread Core Ultra 7 165H. "CPUs used" is the cgroup CPU time divided by run time; "throttled" is the cgroup's throttled time during the run.

| `--j` | Wall (s) | it1 | it2 | Global it3–10 | Local it11–20 | CPUs used | Throttled (s) |
|---|---|---|---|---|---|---|---|
| 4 | 100.8 / 99.6 | 2.22 / 2.16 | 13.06 / 12.90 | 25.32 / 25.27 | 42.00 / 41.11 | 5.97 / 6.01 | 0 / 0 |
| 8 | 90.9 / 90.5 | 1.82 / 1.83 | 12.55 / 12.47 | 22.03 / 22.03 | 37.07 / 36.83 | 8.26 / 8.34 | 0 / 0 |
| 10 | 90.7 / 90.6 | 1.88 / 1.90 | 12.50 / 12.45 | 22.35 / 22.24 | 36.61 / 36.63 | 8.91 / 9.05 | 0 / 0 |
| 12 | 95.2 / 93.6 | 2.00 / 1.98 | 12.48 / 12.60 | 26.69 / 25.06 | 36.75 / 36.74 | 9.21 / 9.29 | 0 / 0.01 |

**Quality:** every arm passes the one-sided 0.10 Å gate and the strict gate. This holds against the session j4 run (masked crossing deltas −0.0033…−0.0011 Å at 0.143 and −0.0013…+0.0012 Å at 0.5) and against the pinned v1 baseline (all deltas negative, i.e. finer).

**Result:**

- **`--j 8` = 90.7 s** (mean of 2), −9.5% vs j4 (100.2 s), **6.6× vs the 601 s v1 baseline**.
- `--j 10` is equal (90.65 s). `--j 12` is slower (94.4 s): its global iterations lose 3.6 s against j8, while its local iterations stay flat.
- An earlier, ungated sweep on the same build (`runs/H7/jsweep.out`) gave j4 102.0 / 100.6, j6 93.8 and j8 91.7 s.

**What limits the loop at j8 and above:**

- **Local iterations** stop scaling at j8 (37.0 → 36.6 → 36.7 s), yet the container uses only 8–9 of its 16 CPUs and is never throttled.
- **Thread time per particle nearly doubles** from j4 to j8: ≈ 7.3 → 13.0 ms, estimated as local time × threads / rank-1 particle-iterations. The extra threads mostly wait, either on the GPU (two contexts take turns, [[EXP-X10-LOCAL]]) or on locks. Diagnosis: H7-S7 j8 profiles.
- **Global iterations get worse at j12.** A plausible cause, not verified: the [[A2]] task blocks of 8 particles against `--pool 30` leave threads without blocks, while each extra thread still adds overhead.
