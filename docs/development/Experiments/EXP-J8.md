---
type: "experiment"
id: "EXP-J8"
title: "Layout: 8 vs 4 threads per MPI follower on beta-gal L3 (setup effect, not code)"
issues: ["[[T1]]"]
kind: "comparison"
test_layer: "L3"
fixture_id: "FIX-BG-L3"
policy_id: "POL-GATES"
execution_state: "complete"
quality_verdict: "pass"
performance_verdict: "no-gain-slower"
provenance: "measured"
source_shas: ["589e29a54ecd7358944763555d82b57dcc13e8f7"]
harness_shas: ["b9117164"]
artifact_paths: ["runs/J8/pairs-1", "runs/J8/cache-1"]
paired_n: 3
wall_delta_pct: 0.81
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

Campaign `runs/J8/pairs-1`: 6 runs, all exit 0 and converged with both half-maps; maps removed after postprocessing. Generated table (relopt):

<!-- relopt:begin pairs-1 -->
Fixture `FIX-BG-L3`; control **j4**, candidate **j8**; pinned reference `/opt/relion-opt-tools/testbed/runs/L3/baseline_pad1`.

| Pair | First | Control wall (s) | Candidate wall (s) | Δ wall | Expectations (ctl/cand) | Matched E-step Δ | FSC vs control (Δ0.143 / Δ0.5 Å) | 0.10 Å | strict |
|---|---|---|---|---|---|---|---|---|---|
| 1 | j4 | 234.9 | 235.8 | +0.38% | 21/21 | +1.05% (21 it) | +0.0003 / -0.0002 | PASS | PASS |
| 2 | j8 | 234.1 | 236.0 | +0.81% | 21/21 | +1.05% (21 it) | +0.0021 / +0.0002 | PASS | PASS |
| 3 | j4 | 234.2 | 236.5 | +0.98% | 21/21 | +1.11% (21 it) | -0.0014 / +0.0003 | PASS | PASS |

- **Wall:** n = 3, median +0.81%, range +0.38% to +0.98%; same sign in all pairs: yes; order balanced: yes.
- **Quality:** all pairs pass 0.10 Å: yes; strict: yes; max |Δ0.143| 0.0021 Å, max |Δ0.5| 0.0003 Å.
- **Pinned reference:** every arm passes 0.10 Å vs pinned: yes.
<!-- relopt:end pairs-1 -->

## Comparison and conclusion

- **No layout gain: `--j 8` is consistently slightly slower** (median +0.81%, range +0.38% to +0.98%, same sign in all 3 pairs; matched E-step +1.05% to +1.11% with identical schedules). Quality is unchanged: every pair passes both gates vs control and pinned.
- **Interpretation:** doubling worker threads per follower doesn't raise throughput, so the head is not limited by the number of host threads. It is limited by something they share: the CUDA driver/context path for the per-particle API calls ([[EXP-P1]], [[EXP-I53-BENCH]]), the allocator mutex, or the GPU time-slicing between the two follower processes. This supports reducing the per-particle CUDA call count ([[Q5b]]) rather than adding threads.
- **Run-to-run spread is low on this fixture:** the j4 arms took 234.1–234.9 s. Screens can start with 1–2 pairs (user guidance); performance claims still need ≥ 3 ([[POL-GATES]]).
- **Follow-up with the CTF cache on** (user request after the v2 release; screen of 1 pair, `runs/J8/cache-1`, common env `RELION_CTF_CACHE=1`): j8 is again slightly slower (+0.71% wall, matched E-step +0.89%, quality pass). The cache does not unlock thread scaling. This result agrees in direction and size with the 3-pair cache-off result, so no further pairs were run. **Conclusion: keep n3/j4.** The generated table follows.

<!-- relopt:begin cache-1 -->
Fixture `FIX-BG-L3`; control **j4c**, candidate **j8c**; pinned reference `/opt/relion-opt-tools/testbed/runs/L3/baseline_pad1`.

| Pair | First | Control wall (s) | Candidate wall (s) | Δ wall | Expectations (ctl/cand) | Matched E-step Δ | FSC vs control (Δ0.143 / Δ0.5 Å) | 0.10 Å | strict |
|---|---|---|---|---|---|---|---|---|---|
| 1 | j4c | 226.9 | 228.5 | +0.71% | 21/21 | +0.89% (21 it) | -0.0006 / +0.0004 | PASS | PASS |

- **Wall:** n = 1, median +0.71%, range +0.71% to +0.71%; same sign in all pairs: yes; order balanced: yes.
- **Quality:** all pairs pass 0.10 Å: yes; strict: yes; max |Δ0.143| 0.0006 Å, max |Δ0.5| 0.0004 Å.
- **Pinned reference:** every arm passes 0.10 Å vs pinned: yes.
- POL-GATES: a full-refinement performance claim needs ≥ 3 scored pairs; this has 1.
<!-- relopt:end cache-1 -->

