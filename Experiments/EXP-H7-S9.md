---
type: "experiment"
id: "EXP-H7-S9"
title: "H7-S9 slice a: per-thread pinned staging ring for host-to-device copies is neutral on FIX-BG-L3 (78.6 vs 78.7 s at j8); 20/40 extra empty launches per local particle cost 0.5/1.0 s"
issues: ["[[H7]]"]
kind: "comparison"
test_layer: "L3"
fixture_id: "FIX-BG-L3"
policy_id: "POL-GATES"
execution_state: "complete"
quality_verdict: "pass"
performance_verdict: "neutral"
provenance: "measured"
paired_n: 2
wall_delta_pct: -0.1
source_shas: ["02fb7f7c5fad95181099934e95a55540558e5611", "b292aa22d2390826bf849f646621bb560acf9415"]
harness_shas: []
artifact_paths: ["runs/H7S9/chain3.sh", "runs/H7S9/chain3.out", "runs/H7S9/chain3b.sh", "runs/H7S9/chain3b.out", "runs/H7S9/l2b.out", "runs/H7S9/l3b.out", "runs/H8S2/census8.out", "runs/H8S2/census8_api.out", "runs/H8S2/census8_kern.out", "runs/H8S2/census8_busy.out"]
---

# H7-S9 slice a: pinned staging ring for host-to-device copies

**Issue:** [[H7]]. Branch `wp/H7-s9` (worktree `src/wt/H7S9`) on `opt/int8` @ `b292aa22`; build `builds/H7S9` @ `02fb7f7c`. Same-binary arms (`RELION_H7_S9_H2D=0` = base).

## Why

The traced census of `opt/int8` at j8 (rank 1, local iterations 11-20, `runs/H8S2/census8*.out`) showed per particle 47 `cudaMemcpyAsync` calls at 22 us mean API time, among them 4.8 pageable host-to-device copies of 64-256 KB at 104 us and 1.7 of 256 KB-1 MB at 118 us (0.7 ms of the 5.1 ms thread time per particle). The GPU of the active follower is busy 76-90% of the loop (kernel + copy union), 131 us per particle of it with only copies running.

## Change (slice a)

Host-to-device copies of 16 KB-4 MB issued through `AccPtr::cpToDevice` / `cudaCpyHostToDevice` go through a per-thread pinned ring (4 segments, 16 MB): `memcpy` into the ring, DMA queued from there, one event per (segment, stream) re-recorded after every staged copy; a segment is rewritten only after its events completed. Same bytes, same stream order; the call returns after the host copy as before.

- First build fenced segments by recording events on remembered streams when a segment closed. The streams die with the E-step bundles while the ring lives on: BG L3 aborted in iteration 3 (CUDA error 709, context destroyed, surfacing in the next launch check). Fixed by recording at copy time (`a2c9ddb2`, `02fb7f7c`). L2 runs a single iteration and cannot catch this class of bug; L3 did.

## Results (same session, AC, `runs/H7S9/l3b.out`)

| Arm | Wall (s) | E total | it1 | it2 | Global it3-10 | Local it11-20 |
|---|---|---|---|---|---|---|
| base-1 (`RELION_H7_S9_H2D=0`) | 78.7 | 62.06 | 1.29 | 12.09 | 17.96 | 30.72 |
| cand-1 | 78.6 | 61.86 | 1.35 | 12.09 | 18.03 | 30.39 |
| pad20-1 | 79.2 | 62.44 | 1.33 | 12.10 | 18.09 | 30.91 |
| cand-2 | 78.6 | 61.75 | 1.31 | 12.08 | 17.91 | 30.44 |
| base-2 | 78.7 | 61.97 | 1.33 | 12.05 | 17.97 | 30.61 |
| pad40-1 | 79.7 | 62.88 | 1.33 | 12.09 | 17.99 | 31.47 |

- **Slice a: wall -0.1 s (-0.1%), local -0.25 s (-0.8%)**, inside the base spread. L2 L5/G3: poses identical to the same-binary base. FSC gates pass (one-sided and strict) against the session base and the pinned v1 baseline.
- **Empty-launch pad** (`RELION_H7_EMPTYPAD=K`, K single-warp empty kernels on the worker stream after every local-search particle, on top of slice a): +20 launches per particle cost +0.5 s wall (local +0.3 s), +40 cost +1.0 s (local +0.9 s), i.e. about 0.05 us of wall per extra launch. The GPU front end and launch path have spare capacity; launch-count reduction (fusing small kernels) cannot shorten the local loop.

## Conclusion

Not merged (no gain). The local loop of the active follower is bound by GPU execution of the real work (kernel union 0.43 ms and kernel + copy union 0.56 ms per particle, of 0.66 ms wall per particle at j8), not by copy API time or launch count.
