---
type: "experiment"
id: "EXP-H7-S7"
title: "H7-S7 host cuts at --j 8 (-0.8 s) and the j8 local-loop limiter: GPU time per particle on a GPU time-sliced between the two followers"
issues: ["[[H7]]"]
kind: "comparison"
test_layer: "L3"
fixture_id: "FIX-BG-L3"
policy_id: "POL-GATES"
execution_state: "complete"
quality_verdict: "pass"
performance_verdict: "gain"
provenance: "measured"
source_shas: ["0772eac7006468a686706621cb69234596f0cec2", "3da17a82b635fa6ee9d40a204357a5da818e1e46", "4dde00efa342ffea5c0b5f2750c58264e017b283"]
harness_shas: []
artifact_paths: ["runs/H7/s7/ab8.sh", "runs/H7/s7/ab8.out", "runs/H7/s7/s7b.sh", "runs/H7/s7/s7b.out", "runs/H7/s7/block.out", "runs/H7/s7/mps8.sh", "runs/H7/s7/mps8.out", "runs/H7/s7/cdmc.out", "runs/H7/s7/pad.out", "runs/H7/s7/pool.out", "runs/H7/s7/osrt.out", "runs/H7/s7/j8prof.sh", "runs/H7/s7/j8_offcpu.out", "runs/H7/s7/j8b_offcpu.out", "runs/H7/s7/j8b_cpu_local.out", "runs/H7/s7/ctxsw.sh", "runs/H7/s7/ctxsw_an.py", "runs/H7/s7/utilwin.py", "runs/H7/s7/work_items.py", "runs/H7/s7/j8_work_items.out", "runs/H7/s7/kconc.py", "runs/H7/s7/offcpu.py", "runs/H7/s7/cpu_samples.py", "runs/H7/s7/jscale.sh"]
---

# H7-S7: host cuts at `--j 8`, and what limits the local loop

**Summary.**

- Slice a (exact host cuts) and slice b (driver lock cuts) together save **0.8 s** at `--j 8` (FIX-BG-L3 ≈ 89.5 s; poses identical on L2; FSC gates pass). Both are exact and stay opt-out switches.
- Slice b removes most lock sleeps, but the workers then spin instead of sleeping. Time per particle-iteration stays ≈ 12.2 ms per worker. This is the fourth time a host-side cut has only moved the wait (S1, S3a, S6, S7b).
- **The j8 local loop is bound by GPU time per particle on a GPU shared by two contexts.** NVML reports 98% utilisation; a context is resident 88.7% of the time and the rest is switching. Added exclusive GPU time reaches the wall at **0.74–0.87 s per s**. Host changes cannot shorten this loop. Only less GPU work per particle can: fewer and fuller kernels, fewer copies and fewer context switches.
- Consequence: H7 moves to **H7-S8**, batched execution of several particles per worker (design in [[H7]]).

## Setup

- FIX-BG-L3 at the operating point `--j 8`, same session, laptop host on AC, container capped at 16 CPUs. Every timed arm is FSC-gated against the session base and the pinned v1 baseline ([[POL-GATES]]); all gates pass.
- Builds: `builds/H7S7` from `wp/H7-s7` at slice a (`0772eac7`), slice b (`3da17a82`) and the diagnostic pad (`4dde00ef`, default off). The base arms use the same binary with the slice switched off.
- Columns: E-step seconds for it2, the global iterations it3–10 and the local iterations it11–20.

## Slice a — exact host cuts (`0772eac7`)

Switches `RELION_H7_S7_ASSIGN`, `RELION_H7_S7_RESIZE`, `RELION_H7_S7_DOT` (design in [[H7]]). L2 L5/G3/RE2: poses identical, with the `=2` check modes on (no bit difference).

| Arm (ABBA, `ab8.sh`) | Wall s | Global s | Local s |
|---|---|---|---|
| base (slice a off) | 91.3 / 90.3 | 22.21 / 21.87 | 37.11 / 36.79 |
| slice a | 90.0 / 90.0 | 21.78 / 21.70 | 36.38 / 36.46 |
| slice a + `RELION_H7_SCHED=yield` | 90.3 / 89.8 | 21.95 / 21.91 | 36.54 / 36.38 |

Slice a: wall −0.8 s, local −0.5 s. Yield equals spin.

A `--pool` screen on the head (`POOL` 30/60/120, `pool.out`) gave 90.6–91.9 s in every arm: no effect.

## Slice b — CUDA driver lock cuts (`3da17a82`)

**Why.** An OS-runtime trace at j8 (`osrt.out`, perturbed run, attribution only) put the lock sleeps of the follower in two places:

- 28.5 s in `pthread_mutex_lock` inside `cudaMemcpyAsync` (the driver's shared staging mutex for pageable copies).
- 8.4 s in `pthread_rwlock_wrlock` inside the legacy `cudaEventRecord` entry point (a context write lock), called from host-compiled allocator code.

**Change.**

- Allocator ready events and the class-stream fork/join record through `cudaEventRecord_ptsz`, which takes the read lock (`RELION_H7_S7_EVPTSZ=0` restores).
- D2H copies up to 4 MB go through a per-thread pinned staging buffer, with the same blocking semantics (`RELION_H7_S7_D2H=0` restores).

**L2:** L5, G3 and RE2 poses identical (`s7b.out`).

| Arm (`s7b.sh`) | Wall s | Local s | CPUs used | Throttled s |
|---|---|---|---|---|
| base (slice b off) | 90.1 / 90.0 | 36.56 / 36.54 | 8.1 | 0 |
| slice a + b | 89.7 / 89.3 | 36.43 / 36.27 | 11.7 | 0.04 |
| slice a + b, `--j 12` | 95.9 / 96.9 | 36.59 / 36.61 | 12.7 | 7.3–7.5 |

Slice b: wall −0.55 s. **CPU use rises by 45%** while the wall barely moves: the workers no longer sleep on the locks, they spin in the driver instead. At j12 the spinning hits the 16-CPU cap (7.4 s throttled), and the global iterations slow down.

**Off-CPU accounting, follower rank 1, local iterations, j8** (`offcpu.py`; nsys CPU sampling and context switches):

| | on-CPU ms per particle-iteration | off-CPU ms | total |
|---|---|---|---|
| head (`342ae688`) | 6.66 | 5.89 | 12.55 |
| slice a + b | 9.04 | 3.19 | 12.23 |

After slice b, 65% of on-CPU samples sit in `libcuda` (5.9 ms per particle-iteration, spinning at syncs). RELION's own code takes 1.16 ms and libc 1.31 ms. Gaps longer than 2 ms between particles on a thread (job tails at `--pool 30`) take 19% of worker time in both builds.

## Host wait-policy screen at j8 (`block.out`)

| Arm | Wall s | Local s | CPUs used |
|---|---|---|---|
| base (slice b off) | 90.3 / 90.3 | 36.65 / 36.54 | 8.0 |
| `RELION_H7_SCHED=block` | 95.9 / 96.3 | 39.40 / 39.42 | 5.6 |
| block + slice b | 91.9 / 92.2 | 37.36 / 37.40 | 5.7 |
| block + slice b, `--j 12` | 96.6 / 97.5 | 37.02 / 37.16 | 6.2 |

Blocking sync saves CPU but costs wake-up latency at every synchronisation point: +1.7 to +5.8 s. Spin stays the default.

## Where the j8 local loop waits

**1. Utilisation.** NVML `utilization.gpu`, sampled every 10 s by `runmon.sh` and attributed to iteration windows (`utilwin.py`):

- Two contexts (normal runs): **98%** in the local iterations, 90–99% in the global iterations.
- MPS: 73–96% in the local iterations, 79–80% in the global iterations.

**2. GPU context-switch trace** (`ctxsw.sh`: nsys `--gpuctxsw=true`, system scope, no CUDA API tracing; slice a + b; local iterations it11–20, 38.7 s window; `ctxsw_an.py`):

- **2,152 context switch-ins per second**, strictly alternating between the two followers (100% of consecutive switch-ins). At most one context is resident at any time.
- A context is resident **88.7%** of the time. The remaining 11.3% is switching, 44 µs per switch.
- Residency length: median 246 µs, p90 ≈ 700 µs, p99 2.1 ms (the timeslice).
- Global iterations: 3,525 switches per second, median residency 138 µs. it2: 948 per second, median ≈ 450 µs, p90 at the 2.2 ms timeslice.
- Each process shows eight context IDs, one per hardware connection.

**3. GPU work per particle-iteration** (local iterations, follower rank 1, nsys CUDA trace of the head at j8; `work_items.py`):

- **60 kernels, 630 µs.** The median kernel lasts 2.2 µs; 77% last under 5 µs.
- **47 copies, 444 µs.** 6.5 H2D copies of 64 KB–1 MB take 191 µs, 3 D2H copies take 82 µs (the image round trips), plus 22.6 H2D and 8 D2H copies under 4 KB.
- **7 memsets.**
- Largest kernels:

| Kernel | µs per particle | Blocks per launch |
|---|---|---|
| back-projection (BP8) | 117 | 640 |
| fine diff2 | 110 | **24** |
| coarse diff2 (tiled v3) | 107 | 144 |
| radix sort, single tile (2 launches) | 32 | **1** |
| wavg | 25 | 1664 |
| shift images | 21 | 5940 |
| 8 single-tile reductions | 18 | **1** |

Within one follower, at least two kernels run concurrently during only 29% of kernel-active time (`kconc.py`, it15).

**4. More hardware queues make it worse** (`cdmc.out`). `CUDA_DEVICE_MAX_CONNECTIONS=32`:

| Arm | Wall s | Local s |
|---|---|---|
| base | 89.7 / 89.1 | 36.45 / 36.27 |
| CDMC=32 | 92.3 / 92.0 | 37.21 / 37.16 |
| CDMC=32, `--j 12` | 98.9 / 99.1 | 37.37 / 37.44 |

More connections mean more context IDs to schedule. j8 is not limited by queue aliasing.

**5. MPS bound at j8** (`mps8.sh`; a setup change, not a candidate; slice b off):

| Arm | Wall s | E-step s | Global s | Local s |
|---|---|---|---|---|
| off | 90.4 / 89.9 | 72.92 / 72.50 | 21.77 / 21.75 | 36.70 / 36.48 |
| MPS | 79.0 / 78.9 | 62.42 / 62.37 | 17.67 / 17.73 | 31.96 / 31.82 |

One shared context saves **11.2 s (−12.4%)**: local −4.7 s, global −4.1 s, it2 −1.1 s.

**6. GPU-time sensitivity** (`pad.out`; `RELION_H7_GPUPAD_US=N` at `4dde00ef` enqueues, after every local-search particle, a kernel that occupies every SM for N µs, with no host wait):

| Arm | Wall s | Local s | Local Δ | Added exclusive GPU time |
|---|---|---|---|---|
| base | 89.9 / 89.4 | 36.33 / 36.40 | — | — |
| pad 100 µs | 93.6 / 93.1 | 39.75 / 39.74 | +3.38 s | 4.56 s |
| pad 200 µs | 97.6 / 97.5 | 43.77 / 43.67 | +7.35 s | 9.12 s |

**74–87% of added exclusive GPU time reaches the wall.** The local loop runs on the GPU's critical path, with little slack.

## Conclusion and decision

- **Mechanism.** At j8 each follower runs 8 worker streams. Every particle-iteration submits about 115 GPU work items: 60 mostly tiny kernels and 47 copies, with 9 host syncs in between. The GPU serves one follower's context at a time, switching about 2,150 times per second. Within a residency, kernels rarely overlap; fine diff2 and the significance sorts run on 1–24 blocks. The workers wait on this GPU timeline for about 75% of their time, so host-side cuts only change how they wait.
- **Lever.** GPU time per particle. The candidates, each attacking a measured term:
  1. Fill and fewer launches: batch the underfilled kernels (fine diff2, sorts, reductions, small prep kernels) across particles. About 250 µs per particle-iteration runs in kernels of 1–24 blocks.
  2. No image round trips: keep each particle's transforms on the device from preparation to back-projection (≈ 270 µs of large copies per particle-iteration).
  3. Fewer submissions and syncs: pack the 30 small copies per particle, so each context drains less often.
- **Bounds.** MPS shows −4.7 s local for switching alone. The pad slope converts each microsecond of GPU time removed per particle-iteration into ≈ 0.8 µs × 45,580 ≈ 36 ms of local-loop wall. Removing 300 µs would bring local ≈ −11 s.
- **Decision.**
  - Keep slices a and b (exact, −0.8 s): opt-out switches, merge with the next H7 integration.
  - Keep spin as the wait policy; `CUDA_DEVICE_MAX_CONNECTIONS` stays at the default.
  - The pad stays a diagnostic (default off).
  - Next: **H7-S8** in [[H7]] (lockstep particle groups with batched launches, then device-resident images).
