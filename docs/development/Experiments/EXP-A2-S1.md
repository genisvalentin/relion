---
type: "experiment"
id: "EXP-A2-S1"
title: "A2 slice 1: batched global coarse SGEMM driver (RELION_A2_BATCH), L2 parity/timing and BG L3"
issues: ["[[A2]]"]
kind: "comparison"
test_layer: "L3"
fixture_id: "FIX-BG-L3"
policy_id: "POL-GATES"
execution_state: "planned"
quality_verdict: "pass"
performance_verdict: "gain"
provenance: "measured"
source_shas: ["948398e6547135396fae15af7d605778296699df"]
harness_shas: []
artifact_paths: ["runs/A2", "runs/A2/l3-1", "builds/A2"]
---

# A2 slice 1: batched global coarse SGEMM driver (RELION_A2_BATCH), L2 parity/timing and BG L3

**Issues:** [[A2]]

## Plan (predeclared before any run)

As fixed in [[A2]] "Slice 1 design" (architect). Implementation delegated to a CUDA subagent on `wp/A2-batch` (`948398e6` tested; base `opt/int3` @ `4e887dad`). The subagent ran L2 parity, timing, MPI and fallback tests. The lead verified build provenance and the parity report, and ran [[FIX-BG-L3]] himself: two runs with `RELION_A2_BATCH=8` vs the head reference `runs/INT3/verify-default-1` (same base, 168.7 s).

## Run receipts

`runs/A2/{timing1,parity1,mpi1,k2,fallback1,fallback2,mem1}` (subagent; `REPORT.md`); `runs/A2/l3-1/{b8-r1,b8-r2}` (lead; `A2_STATS` lines in `run.log`).

## Comparison and conclusion

**Lead summary.**
- **L2** (subagent, 3 interleaved repeats):
  - G3 E-step **−36% at B=8** (−39% at B=16), wall −21%; RG3 E-step −27%, wall −9.5% (power-capped arms).
  - Parity vs head: exact-threshold PASS on G3/G2 (all particles batched) and L4/L5 (fall back by design). With `--K 2`, 992 of 1000 particles batched. Forced allocation failures fall back cleanly.
  - B=0 is at head-vs-head noise; no GPU run is bitwise-reproducible.
- **[[FIX-BG-L3]]**, 2 runs at B=8 vs the head (168.7 s):

| Run | updates | wall (s) | Δ wall | Δ0.143 | Δ0.5 | Δmean | gates |
|---|---|---|---|---|---|---|---|
| b8-r1 | 20 (same schedule) | 162.0 | −4.0% | +0.0002 | +0.0003 | +0.0000 | 0.10 Å PASS, strict PASS |
| b8-r2 | 20 (same schedule) | 160.9 | −4.6% | −0.0005 | −0.0002 | +0.0001 | 0.10 Å PASS, strict PASS |

- **Batching coverage:** `A2_STATS` shows every global coarse pass batched (≈20k particle-passes per follower, 0 fallbacks). 9 projection builds totalled ≈2–3 ms per follower.
- **[[FIX-RIB-30K]] transfer** (`runs/A2/rib-1`, same binary `948398e6`, `RELION_A2_BATCH=0` vs `8`, one run each; justified as the specimen with the largest global share):

| Arm | updates | orders | wall (s) | masked 0.143 | masked 0.5 | mean FSC | vs frozen reference (Δ0.143 / Δ0.5 / Δmean) | gates |
|---|---|---|---|---|---|---|---|---|
| head (native) | 29 | 22222222222222333344455667777 | 2190.3 | 3.782 | 4.809 | 0.5559 | +0.0022 / −0.0029 / −0.0005 | PASS / PASS |
| A2 B=8 | 28 | 2222222222222233334445566777 | **1645.9 (−24.9%)** | 3.781 | 4.802 | 0.5555 | +0.0012 / −0.0099 / −0.0009 | PASS / PASS |

  - **Coverage:** every global coarse pass was batched (≈255k particle-passes per follower, 0 fallbacks; 17 projection builds, ≈1.9 GB in total).
  - **Attribution:** the one-update schedule difference is run-to-run variation (the D2 gate is off in both). Per update, 75.5 → 58.8 s (−22%).
  - **Head drift:** the current head's native wall (2190 s) is itself −16 to −22% vs the older-build references (≈2600–2800 s), from the I54/I55/Q5b/Q6/A3s1 changes.
- **Interpretation:** the beta-gal gain is small because its global phase is ≈38% of wall, shared by two followers on one GPU. The ribosome transfer, where global search is 64% of wall, confirms it: **−24.9%** at matched quality.

Pending.

<!-- relopt:begin report -->
# A2 slice 1 — batched global coarse scoring (RELION_A2_BATCH=B)

Branch `wp/A2-batch` (worktree `src/wt/A2`), base `opt/int3` @ 4e887dad. Code SHA built and tested:
`948398e6547135396fae15af7d605778296699df` (`builds/A2/source.sha`, `builds/A2/executables.sha256`);
later commits on the branch only add `tests/` scripts. Control: `builds/INT3` (opt/int3 @ 4e887dad).
All runs: single-process j4 L2 regimes unless noted, laptop RTX 2000 Ada 8 GB, under the build/bench + GPU locks.

## (a) RELION_A2_BATCH=0 vs head (runs/A2/timing1, runs/A2/parity1)
No GPU run is byte-reproducible (head rep1 vs head rep2 already differs). Column-wise byte comparison of
run_it001_data.star (tests/a2_colcmp.py, timing1/colcmp.txt):

| pair | columns that differ (count of 1000 particles) |
|---|---|
| G3 head r1 vs head r2 | NormCorrection 5, LogLikeli 323, MaxValueProb 300 |
| G3 head r1 vs b0 r1 | NormCorrection 5, LogLikeli 334, MaxValueProb 306 |
| RG3 head r1 vs head r2 | NormCorrection 12, LogLikeli 228, MaxValueProb 200 |
| RG3 head r1 vs b0 r1 | NormCorrection 10, LogLikeli 234, MaxValueProb 207 |

All pose, shift, class and nr-significant columns are byte-identical; compare_runs (pairwise.txt) b0 vs head is
at the head-vs-head floor (G3 |Δpmax| 9.8e-5, |ΔLL| 4.9e-4; head-vs-head 1.21e-4 / 4.9e-4).

## (b) Parity, RELION_A2_BATCH=8 vs builds/INT3 (runs/A2/parity1, exact_thresholds of thresholds_pad1.json)

| regime | ang p95 (°) | ang max (°) | frac >1° | shift max (Å) | abs Δpmax max | abs ΔLL max | nr-sig ratio | map FSC min | verdict | batched particles |
|---|---|---|---|---|---|---|---|---|---|---|
| G3 | 0.000 | 0.000 | 0 | 0.000 | 1.21e-04 | 4.88e-4 | 1/1 | 1.0000000 | PASS | 1000/1000 (125 blocks, 1 proj build) |
| G2 | 0.000 | 0.000 | 0 | 0.000 | 3.80e-05 | 8.7e-5 | 1/1 | 1.0000000 | PASS | 1000/1000 |
| L4 | 0.000 | 0.000 | 0 | 0.000 | 1.53e-04 | 9.77e-4 | 1/1 | 1.0000000 | PASS | 0 (local: block size stays 1, driver not entered) |
| L5 | 0.000 | 0.000 | 0 | 0.000 | 4.07e-04 | 0.1 (thr 0.15, floor 0.1) | 1/1 | 1.0000000 | PASS | 0 (same) |

Extra checks: G3 MPI n3 B=8 PASS (mpi1/parity_head_vs_b8.md); G3 `--K 2` B=8: 992 batched, 8 v3 (single-member class
groups), two class matrices, PASS (k2/); forced fallbacks PASS: projection alloc refused (KEEP_FREE_MB=6500, fallback2/),
cuBLAS workspace refused (KEEP_FREE_MB=100000, fallback1/), both logged once and ran 1000 particles on v3.

## (c) Timing (runs/A2/timing1/summary.md; 3 interleaved repeats, order reversed per repeat)
G3 ran at 2160 MHz. RG3 ran power-capped at 1455 MHz (reasons 0x24) for every arm.

| regime | arm | expectation s median (min–max) | WALL s median (min–max) | ΔE | ΔWALL |
|---|---|---|---|---|---|
| G3 | head | 4.652 (4.524–4.675) | 7.747 (7.520–7.757) | — | — |
| G3 | A2 B=0 | 4.638 | 7.758 | −0.3% | +0.1% |
| G3 | A2 B=4 | 3.893 (3.568–3.909) | 6.978 | −16.3% | −9.9% |
| G3 | A2 B=8 | 2.977 (2.935–3.161) | 6.111 (6.030–6.286) | −36.0% | −21.1% |
| G3 | A2 B=16 | 2.827 (2.793–2.866) | 5.938 (5.891–5.979) | −39.2% | −23.4% |
| RG3 | head | 3.775 (3.757–3.822) | 10.287 | — | — |
| RG3 | A2 B=0 | 3.754 | 10.354 | −0.6% | +0.7% |
| RG3 | A2 B=4 | 3.275 | 9.819 | −13.2% | −4.5% |
| RG3 | A2 B=8 | 2.762 (2.664–2.784) | 9.307 (9.281–9.336) | −26.8% | −9.5% |
| RG3 | A2 B=16 | 2.680 (2.645–2.693) | 9.359 (9.205–9.444) | −29.0% | −9.0% |

The expectation time is the RELION TIMING `expectation` entry. doThreadExpectationSomeParticles (thread 0 only) is in results.tsv.
Fixture pools hold 40 particles (`--pool 10`, j4), so B=16 gives 16+16+8 blocks and leaves threads idle.

Projection matrix ([Proj float2 | Q float], O·P·12 bytes, from the bundle's custom allocator):
G3 O=36864 P=1860 → 822.8 MB, build 4.2–4.5 ms. RG3 O=36864 P=1300 → 575.1 MB, build 2.5–2.8 ms. G2 26.5 MB, 0.12 ms.
For MPI, each follower builds its own: 822.8 MB of a 3.10 GB allocator, 9.4–10.1 ms.
Device memory peak (nvidia-smi, mem1/): head 7055 MiB, B=8 7087 MiB, B=16 7087 MiB. The +32 MiB is cuBLAS context
outside the pool; the matrix itself is inside the pre-reserved pool.

## (d) MPI G3 (mpirun -n 3, 2 followers sharing the GPU; runs/A2/mpi1)
| arm | rep | WALL s | expectation s |
|---|---|---|---|
| head | 1 / 2 | 9.977 / 10.173 | 5.05 / 5.094 |
| B=8 | 1 / 2 | 8.481 / 8.592 | 3.405 / 3.451 |
Followers batched 520 + 480 = 1000 particles; one matrix per follower; parity PASS.
<!-- relopt:end report -->

