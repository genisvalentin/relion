---
type: "experiment"
id: "EXP-I93-MEM"
title: "Memory-pressure test of the slower opt/int23 TRPV5/RIB transfer walls: page-cache eviction of the particle stack, not code"
issues: ["[[I93]]"]
kind: "diagnostic"
test_layer: "L3"
fixture_id: "FIX-TRPV5-50K"
policy_id: "POL-INTEGRATION"
execution_state: "complete"
quality_verdict: "not assessed (truncated runs, timing and memory only)"
performance_verdict: "slowdown reproduced by sustained page-cache pressure alone (+13 s/iteration); under identical pressure opt/int23 is 2.5 and 5.6 s/iteration faster than opt/int13; with the stack cached it ties on TRPV5 (-0.3/-0.7 s/iteration) and is faster on RIB (-1.6 s/iteration); no optimisation removed"
provenance: "measured"
source_shas: ["ad90b6dc21e418018888154387fde9f978901811", "3b5f1654c19226f79a765a97ff484d834c02de19"]
artifact_paths: ["runs/I93/mem1.sh", "runs/I93/mem1.out", "runs/I93/mem2.sh", "runs/I93/mem2.out", "runs/I93/memmon.py", "runs/I93/stackcache.py", "runs/I93/memhog.py", "runs/I93/hogcal.sh", "runs/I93/mem1_summary.py", "runs/I93/mem1/builds.txt", "runs/I93/mem1/T23w/memmon.csv", "runs/I93/mem1/T13w/memmon.csv", "runs/I93/mem2/P23/memmon.csv", "runs/I93/mem2/P13/memmon.csv", "runs/I93/mem2/hog.txt", "runs/I93/build-V10.out", "runs/I93/CLEANUP.md"]
---

# Was the slower q12 transfer caused by memory pressure?

**Question (user, 2026-12-10):** were the slower `opt/int23` transfer walls in [[EXP-I93-EXT]] (TRPV5-50K 1,586 s and RIB-30K 1,666 s, against 1,276 s and 1,339 s for `opt/int13`) caused by paging and memory pressure? If one of the optimisations causes the pressure, remove it.

**Answer: memory pressure, from outside the code.** Neither fixture prereads its particles, so every iteration re-reads the 13 GB (TRPV5) or 15.6 GB (RIB) stack from page cache. In q12 the host kept the TRPV5 stack only about 8.8 GB resident. Applying the same squeeze deliberately reproduces the slowdown with any build. Under identical pressure `opt/int23` is faster than `opt/int13`, not slower, so there is nothing to remove.

## Set-up

- **Runs:** truncated refinements (`--auto_iter_max 9`: the CC iteration, then global iterations 2–9 at orders 2–3), n3/j4, PAD 1, laptop on AC with EPP `performance`. Kernel 7.0.0-48 after the host reboot.
- **Builds:**
  - `builds/I93g` = `opt/int23` @ `ad90b6dc`;
  - `builds/V10-Ada` = `opt/int13`, rebuilt from tag `relion-opt-v10` @ `3b5f1654`, the tree of the q12 record build `H7FineDefault`, whose binaries had been pruned;
  - all-off arm = `I93g` with every I93 switch at 0 (`INITOVL PREREAD HOSTLIST VOLPACK FAUXPACK D2CACT WAVGACT`).
- **Page-cache control:**
  - `runs/I93/stackcache.py` warms the stack fully before each arm, or evicts an evenly spread fraction with `posix_fadvise(DONTNEED)`.
  - `runs/I93/memhog.py` holds N GB of continuously touched anonymous memory, so the kernel keeps reclaiming page cache: sustained pressure. Calibrated with `hogcal.sh`: 10.5 GB leaves about 8.3–9 GB of the stack resident while RELION runs, as in q12.
- **Memory evidence per arm** (`runs/I93/memmon.py`, 5 s samples):
  - rank memory: summed RSS and peak VmHWM;
  - cgroup memory: anon and file;
  - reclaim: cgroup page scans and file refaults, major faults;
  - pressure stall information: memory and IO.

## Results: iterations 2–9 (s)

| arm | build | stack | it2–9 | wall | resident (min) | refaults | IO stall (s) |
|---|---|---|---:|---:|---|---:|---:|
| T23w | `opt/int23` | cached | 397.5 | 432.7 | 13.0 GB | 29k | 0.4 |
| T23w2 | `opt/int23` | cached | 393.9 | 428.2 | 13.1 GB | 45 | 0.2 |
| T13w | `opt/int13` | cached | 399.9 | 435.6 | 13.1 GB | 7 | 0.2 |
| T00w | `opt/int23`, I93 off | cached | 393.8 | 429.3 | 13.1 GB | 0 | 0.2 |
| T23c | `opt/int23` | 33% evicted once | 393.3 | 436.4 | 11.7 GB | 1 | 1.7 |
| T13c | `opt/int13` | 33% evicted once | 401.5 | 447.2 | 11.8 GB | 0 | 1.6 |
| P23 | `opt/int23` | sustained pressure | 501.0 | 541.1 | 8.3 GB | 10.7 M | 18.8 |
| P13 | `opt/int13` | sustained pressure | 520.8 | 572.8 | 8.8 GB | 11.2 M | 20.8 |
| P00 | `opt/int23`, I93 off | sustained pressure | 517.3 | 568.4 | 8.1 GB | 11.1 M | 21.6 |
| P23b | `opt/int23` | sustained pressure | 552.6 | 601.9 | 5.8 GB | 15.9 M | 25.1 |
| P13b | `opt/int13` | sustained pressure | 597.4 | 648.6 | 6.0 GB | 22.1 M | 29.8 |
| R23w | `opt/int23` (RIB-30K) | cached | 254.6 | 288.4 | 13.4 GB | 0.9 M | 1.6 |
| R13w | `opt/int13` (RIB-30K) | cached | 267.4 | 299.7 | 15.6 GB | 89 | 0.1 |

**Paired, per iteration (it2–9):**
- **Cached, TRPV5:** `opt/int23` − `opt/int13` −0.3 / −0.7 s; `opt/int23` − I93 off +0.5 s. A tie, within the spread.
- **Cached, RIB:** −1.6 s per iteration for `opt/int23`.
- **Evicted once:** iteration 1 is 8–10 s slower while the stack refills, then the stack is fully cached again. A one-off eviction does not explain q12.
- **Sustained pressure:**
  - The cost is +13 s per iteration (P23 vs T23w), which reproduces q12's +13–17 s.
  - `opt/int23` − `opt/int13` is −2.5 s (round 1) and −5.6 s (round 2) per iteration.
  - I93 off − `opt/int23` is +2.0 s per iteration.
  - Pressure also grows within a session: the round-2 arms had less of the stack resident and were slower, for both builds.

## Footprint

- **Rank memory:** in the cached arms, `opt/int23` ranks hold about 0.4–1.0 GB more in total than `opt/int13` (summed RSS 4.4–5.0 vs 4.0 GB; peak per rank 2.25 vs 1.6–1.8 GB).
- **Source:** the same with every I93 switch off (4.8 GB, 2.25 GB), so the extra comes from changes made between v10 and `opt/int22`, not from I93.
- **Effect:** under identical pressure it does not cost time. The int23 arms finish faster despite slightly lower residency, because per-iteration compute is lower.

## Decision

- **No optimisation removed.** Neither `opt/int23` nor any I93 switch is responsible for the slower q12 transfer walls.
- **Cause:** host-wide memory pressure on 2026-12-10 afternoon kept the non-preread stacks partly evicted.
- **Comparing transfer walls:** do it only with the stack fully cached (`stackcache.py warm`, confirmed by `tools/mincore.py`) or with arms interleaved under the same pressure. Wall time on fixtures without `--preread_images` measures host memory as much as code.
