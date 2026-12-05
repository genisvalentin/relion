---
type: "experiment"
id: "EXP-H8-S2"
title: "H8-S2 per-thread stream-ordered allocator cache: FIX-BG-L3 -11.3% at --j 8 (88.8 -> 78.8 s, 2 ABBA pairs); allocator mutex acquisitions -98%, poses identical on L2"
issues: ["[[H8]]", "[[H7]]", "[[H10]]", "[[A2]]"]
kind: "comparison"
test_layer: "L3"
fixture_id: "FIX-BG-L3"
policy_id: "POL-GATES"
execution_state: "complete"
quality_verdict: "pass"
performance_verdict: "gain"
provenance: "measured"
paired_n: 2
wall_delta_pct: -11.3
source_shas: ["20a4f3afeed02bdb45cba8cb8068da3c8ea14502", "b292aa22d2390826bf849f646621bb560acf9415", "0f34758f9c64b9aef087b3cb7665a8381cea18c9"]
harness_shas: []
artifact_paths: ["runs/H8S2/chain1.sh", "runs/H8S2/chain1.out", "runs/H8S2/chain2.sh", "runs/H8S2/chain2.out", "runs/H8S2/l2.out", "runs/H8S2/l3.out", "runs/H8S2/ls.out", "runs/H8S2/ls2.out", "runs/H10/census.out", "runs/H10/census16.out", "runs/H10/cdmc.out", "runs/H10/gpu_busy.py", "runs/H10/api_mix.py", "runs/H10/kern_mix.py"]
---

# H8-S2: per-thread stream-ordered allocator cache

**Summary.**

- **The follower-wide allocator mutex was the per-process limiter.** On `opt/int7` at `--j 8`, every AccPtr allocation and deferred free took the mutex: ≈ 144 times per particle-iteration, 6.87 M per follower per run, 35% found held. Workers waited **68 thread-s** per follower (≈ 12% of worker time); at `--j 16` it was **485 thread-s** (≈ 43%).
- **The fix** (`wp/H8-s2` @ `b292aa22`): a block freed by its allocating thread on stream S is reused by that thread for the next allocation of the same size class on S, without the mutex or a ready event.
  - Acquisitions per follower: 6.87 M → 0.14 M (−98%), 99.1% cache hits. Mutex wait: 68 → 4.8 thread-s.
  - L2 L5/G3/RE2: poses and significant-sample counts identical to `RELION_H8_TCACHE=0` (same binary).
- **FIX-BG-L3 at j8** (2 ABBA pairs, same binary): wall 88.6 / 88.9 → **78.6 / 79.0 s (−11.3%)**.
  - Global iterations: 21.98 → 18.11 s (−17.6%). Local iterations: 35.18 → 30.53 s (−13.2%). it2: 12.46 → 11.85 s. it1: 1.85 → 1.34 s.
  - Gates PASS (strict) vs the session base and the pinned v1 baseline (|Δ| ≤ 0.004 Å at 0.143 and 0.5).
  - [[A2]] statistics unchanged (all 22.8 k global particles batched, no fallbacks).
- **j12 now beats j8 in local iterations** (29.73 vs 30.53 s), but loses overall (86.5 s). The causes are the CPU quota (17.9 s throttled) and one [[A2]] projection-matrix admission failure. RELION reserves 200 MB per worker thread outside the pool, so the pool shrinks with `--j`.
- **Decision:** accept. Default on (`RELION_H8_TCACHE=0` opts out), integrated as `opt/int8`.

## Diagnosis (lock statistics, `RELION_H8_LOCKSTATS=1`, `wp/H8-s2` @ `20a4f3af` = `opt/int7` + counters)

| --j | Acquisitions / follower | Found held | Wait thread-s | Hold s | Mean first-fit walk | Event queries in the mutex |
|---|---|---|---|---|---|---|
| 8 | 6.87 M | 34.9% | 68.1 | 19.9 | 74 regions | 5.3 M |
| 16 | 6.87 M | 46.5% | 485.2 | 33.2 | 127 regions | 5.0 M |

Supporting evidence (traced census, rank 1, local iterations 11–20, `runs/H10/census.out` j8, `census16.out` j16):

- At j16 the per-particle wall of every stage roughly doubles, including pure host loops (`sws: post loops` 0.19 → 0.47 ms), while the CUDA API time per particle hardly changes (2.56 → 2.71 ms traced). Threads were waiting, not computing: stage CPU 458 s vs wall 1023 s per follower at j16 (j8: 317 / 390 s), and 485 of the 565 waiting thread-s are the allocator mutex.
- The GPU was not the limit: during a follower's turn (j8, traced) the kernel+copy union covered 43% (it11) to 72% (it18–20) of the loop.
- `CUDA_DEVICE_MAX_CONNECTIONS=32` is slower at every `--j` (j8 91.8 vs 87.6 s; `runs/H10/cdmc.out`).
- At j16 the A2 projection matrix never fits (`allocator 759.2 MB`, keep-free 1 GB; `proj_alloc_fail=10`, every global iteration falls back).

## Design (as built)

- **Reuse rule.** Work queued on S after the reuse runs after all work queued on S before the free. This allocator's deferred-free rule (one event recorded on S at the free) already assumes that every use of the block is ordered before that point.
- **Cache entries** carry (size class, stream). Size classes are quarter octaves above 8 KB (≤ 25% padding) and 512 B steps below.
- **Limits per thread:** 32 MB, blocks ≤ 4 MB, 256 entries. The oldest entry is evicted through the normal deferred free (fresh event).
- **Pool pressure:** a flush epoch makes every thread return its blocks at its next allocator call. The requester retries for 20 ms without the mutex, then takes the original blocking path.
- **Generations:** caches carry the allocator generation (constructor/resize), so a cache of a destroyed or resized pool is never used.
- **Stale events:** a block reused from a cache marks its old ready event stale, so a `keepRecorded` free records a fresh one.
- **Users:** AccPtr device allocations and frees; cub and `sigfinal` temporary storage. A2 workspaces and matrices keep the shared path.

## Results

**L2 parity** (`runs/H8S2/l2.out`, same binary, `RELION_H8_TCACHE=0` vs default):

| Regime | Poses | Significant samples | Other columns | Cache hits / misses | Mutex acquisitions |
|---|---|---|---|---|---|
| L5 (local) | identical | identical | MaxValueProb ≤ 4e-4 (77), LL ≤ 0.1 (4), NormCorr 1e-6 (5) | 71,761 / 250 | 2,271 |
| G3 (global) | identical | identical | MaxValueProb ≤ 1.2e-4, LL ≤ 5e-4 | 57,594 / 6,553 | 14,036 |
| RE2 (broad) | identical | identical | MaxValueProb ≤ 2.5e-5, LL ≤ 4.5e-5 | 62,260 / 1,875 | 4,210 |

The remaining differences are in the last printed digits of sums, at the level of same-binary repeats.

**FIX-BG-L3** (`runs/H8S2/l3.out`, build `builds/H8S2` @ `b292aa22`; base = `RELION_H8_TCACHE=0`):

| Arm | Wall s | it1 | it2 | Global it3–10 | Local it11–20 | Throttled s |
|---|---|---|---|---|---|---|
| base j8 | 88.6 / 88.9 | 1.82 / 1.88 | 12.52 / 12.40 | 21.97 / 21.99 | 34.88 / 35.48 | 0.1 |
| cand j8 | **78.6 / 79.0** | 1.33 / 1.34 | 11.86 / 11.83 | 17.97 / 18.25 | 30.55 / 30.51 | 0.4–0.6 |
| base j12 | 98.5 | 1.93 | 12.63 | 30.53 | 36.46 | 6.1 |
| cand j12 | 86.5 | 1.38 | 12.30 | 26.44 | **29.73** | 17.9 |

**Lock statistics with the cache** (`runs/H8S2/ls2.out`, untimed runs with counters and stage timers):

| --j | Acquisitions / follower | Wait thread-s | Hold s | Hits | Misses | Evictions |
|---|---|---|---|---|---|---|
| 8 | 0.144 M | 4.8 | 4.5 | 3.36 M | 29.5 k | 10.7 k |
| 12 | 0.153 M | 17.9 | 8.1 | 3.35 M | 38.4 k | 10.7 k |

The remaining acquisitions are slower (mean first-fit walk ≈ 700 regions; cached blocks fragment the pool). Per particle-iteration (stage timers, both followers, whole run), the loop went from 8.06 to 6.84 ms wall per thread and from 6.57 to 6.23 ms CPU.

## Interpretation

- Most of the old mutex wait was on the critical path: the loop gained about as much as the wait removed.
- After the fix, the per-particle stages are CPU-bound (wall ≈ CPU, including spin-waits in syncs). The next levers are fewer CUDA calls and syncs per particle (weights chain, image preparation; [[H7]]) and, for `--j` > 8, GPU memory and CPU quota.
- **Two follow-ups for `--j` > 8.**
  - **Per-thread GPU reservation.** `GPU_THREAD_MEMORY_OVERHEAD_MB` = 200 per worker shrinks the pool from ≈ 2.2 GB (j8) to 0.76 GB (j16) per follower, and A2 then fails its projection-matrix admission. Measure the real per-thread use outside the pool and right-size the reservation.
  - **Leader spin.** The leader's blocking `MPI_Recv` spins on a core for the whole E-step.

## Decision

Accept H8-S2, default on. Integration candidate `opt/int8` = `opt/int7` + H8-S2 (`wp/H8-s2` @ `b292aa22`); FIX-BG-L3 **78.8 s at j8 = 7.6× the 601 s v1 baseline**.
