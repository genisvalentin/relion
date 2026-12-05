---
type: "experiment"
id: "EXP-X10-LOCAL"
title: "Local-search anatomy on the opt/int6 head: GPU busy, launch shapes, MPS bound (no GEMM lever)"
issues: ["[[H7]]"]
kind: "profile"
test_layer: "L3"
fixture_id: "FIX-BG-L3"
policy_id: "POL-GATES"
execution_state: "complete"
quality_verdict: "not-scored"
performance_verdict: "not-scored"
provenance: "measured"
source_shas: ["342ae688668593ec8343a4c04290090dc47d09b1"]
harness_shas: []
artifact_paths: ["runs/X10/local/probe.sh", "runs/X10/local/probe.out", "runs/X10/local/local_kern.py", "runs/X10/local/local_kern.out", "runs/X10/local/grid_local.py", "runs/X10/local/grid_local.out"]
---

# Local-search anatomy on the opt/int6 head: GPU busy, launch shapes, MPS bound

**Issue:** [[H7]]. Build `builds/I59` = `opt/int6` @ `342ae688`. Diagnostic only; nothing here is a candidate.

Script: `runs/X10/local/probe.sh`. It runs `nsys -t cuda` on both followers of FIX-BG-L3, followed by an MPS ABBA (off, MPS, MPS, off; same binary). MPS is a setup change and serves only as a bound.

- `local_kern.py` finds the iteration windows from clusters of back-projection launches and computes busy unions over both followers.
- `grid_local.py` reports the launch shapes.

On BG L3 iterations 1–10 are global (orders 2–3, [[A2]] coarse GEMM). Iterations 11–20 and the final iteration are local (`PRIOR_ROTTILT_PSI`; window ≈ 155 coarse orientations × 9–21 translations). Local searches never use a GEMM: the A2 block size stays 1 unless `orientational_prior_mode == NOPRIOR` (`ml_optimiser.cpp:4479`, `blockEligible` in `a2_batch_driver.cuh`).

## Where the particle loop waits (nsys, both followers)

Spans are within a few % of the untraced runs, e.g. local it11–20 41.7 s traced vs 42.2 s plain.

| Phase | Iterations | Span (s) | GPU busy, kernel+copy | Kernel union | Kernel µs per particle |
|---|---|---|---|---|---|
| it1 (CC, A9) | 1 | 2.48 | 0.79 s (32%) | 0.40 s (16%) | 111 |
| it2 (broad) | 1 | 13.24 | 11.52 s (87%) | 10.96 s (83%) | 3527 |
| global it3–10 | 8 | 28.21 | 12.64 s (45%) | 8.84 s (31%) | 339 |
| **local it11–20** | 10 | 41.68 | 23.47 s (56%) | 16.67 s (40%) | 510 |
| final (local) | 1 | 6.78 | 5.11 s (75%) | 4.01 s (59%) | 1132 |

**Local kernel time per particle (µs, summed over kernels):** coarse 116, BP8 110, fine diff2 93, CUB sorts/reductions 53, other 40, preparation 38, wavg 22, weights 20, FFT 16. That is 60 launches and 11 D2H copies per particle.

**Launch shapes in local iterations** (RTX 2000 Ada: 22 SMs):

| Kernel | Blocks per launch p10/p50/p90 | Threads | Mean duration |
|---|---|---|---|
| `diff2_fine_pre` | 8 / 24 / 64 (42% of launches < 22 blocks) | 256 | 93 µs |
| `diff2_coarse_v3` | 90 / 144 / 144 | 384 | 100 µs |
| BP8 | 416 / 660 / 660 | 128 | 110 µs |
| wavg | 832 / 1664 / 7920 | 128 | 22 µs |
| single-tile radix sort (2 per particle) | 1 | 256 | 14 µs |
| `exponentiate_weights_fine` | 1 | 32 | 3 µs |

**The fine pass is tiny:** median 24 jobs, each one orientation × a run of ≤ 4 significant translations, so ≤ 96 pose pairs per particle. The 4 is `D2F_CHUNK_DATA3D`, which `getAllSquaredDifferencesFine` also passes for 3D references; `makeJobsForDiff2Fine` splits runs at it. At ~10⁴ pixels that is ~2·10⁷ FLOP, about 2 µs at FP32 peak, against a 93 µs kernel. The kernel is limited by occupancy and projection latency, not arithmetic.

## MPS ABBA (host state logged by `runmon`: all arms on AC, CPU median 1.91–2.05 GHz)

| Arm | Wall (s) | E total | it1 | it2 | Global it3–10 | Local it11–20 |
|---|---|---|---|---|---|---|
| off-1 | 102.8 | 82.55 | 2.23 | 12.79 | 25.32 | 42.22 |
| mps-1 | 83.4 | 66.09 | 1.42 | 11.46 | 19.09 | 34.13 |
| mps-2 | 83.9 | 66.58 | 1.40 | 11.48 | 18.75 | 34.95 |
| off-2 | 101.0 | 82.81 | 2.17 | 13.04 | 25.50 | 42.11 |

Mean deltas (MPS vs off):

- **Wall −18.3 s (−17.9%).**
- E-step −16.4 s (−19.8%): local −7.6 s (−18%), global −6.5 s (−26%), it2 −1.4 s (−11%), it1 −0.8 s.
- At v7 the same diagnostic gave −13…−16% wall ([[EXP-X10-WP1]]).

## Conclusions

1. **No GEMM lever in local searches, batched or not.**
   - A GEMM needs an operand shared across particles. Each local particle scores its own prior window, and windows almost never overlap: on BG the expected number of particles per window orientation is 0.79 / 0.10 / 0.01 at orders 5 / 6 / 7 ([[EXP-X10-PROFILE]] §8).
   - Per particle, the shapes are matrix-vector sized (fine 24 orientations × ≤ 4 translations × pixels).
   - The single-particle expanded form already lost to the direct kernel on a larger, global shape ([[A3-SINGLE]]). TF32 in the fine pass would need FP32 rescoring of nearly every candidate ([[07-Handoff-10x]]).
2. **What [[H7]] batching targets is latency and fill, not arithmetic.**
   - In local iterations the GPU does kernel work 40% of the time.
   - Most launches are far too small to fill 22 SMs (fine diff2: median 24 blocks; sorts and weights: 1 block).
   - Each particle has ~9–11 syncs that time-slice between the two follower contexts.
3. **Bounds for a full batched redesign on BG L3:**
   - **About −18 s is demonstrated** by the shared-context diagnostic. It removes the context switching and lets both followers' small kernels overlap.
   - **The idle-GPU ceiling is about −51 s.** Particle-loop spans total 92.4 s, against a kernel union of 40.9 s at unchanged kernel durations. Fuller launches would shorten kernels; segmented device-side bookkeeping would add some.
   - Planning range −20…−30 s (BG ≈ 100 → 70–80 s).
4. **H7 alone does not reach the 60 s target.** Outside-loop serial work (≈ 20 s) plus the kernel union (≈ 41 s) is ≈ 61 s even with zero idle GPU time. The remaining distance needs fewer updates or less kernel work per particle as well.
