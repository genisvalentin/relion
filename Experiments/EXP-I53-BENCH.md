---
type: "experiment"
id: "EXP-I53-BENCH"
title: "Host CUDA API overhead classes sized untraced (focused microbenchmark)"
issues: ["[[Q5b]]", "[[I53]]"]
kind: "diagnostic"
test_layer: null
fixture_id: "FIX-BG-L3"
policy_id: "POL-GATES"
execution_state: "complete"
quality_verdict: "not-applicable"
performance_verdict: "not-applicable"
provenance: "measured"
source_shas: ["3c1bbd12beb7ebfe9faf29e2dbadc6793625841a"]
harness_shas: []
artifact_paths: ["runs/I53/bench-1", "runs/I53/bench-2"]
---

# Host CUDA API overhead classes sized untraced (focused microbenchmark)

**Issues:** [[I53]]

## Plan (predeclared before any run)

Defined in [[I53]]. `tests/host_api_bench.{cu,sh}` on `wp/I53-host-api` replays one follower thread's per-particle-pass CUDA call pattern measured in [[EXP-P1]], untraced: 2 processes × 4 threads, no MPS. Arms change one overhead class at a time. Metric: µs per pass per thread (slowest thread), median over 5 interleaved repeats × 2 processes. Each delta is expressed as a fraction of the real L3 pass (182 s E-step ÷ 11,965 passes per worker thread = 15.2 ms).

## Run receipts

`runs/I53/bench-2` (binary hash, source SHA and GPU in the run directory; `bench-1` without the last two arms agrees within 1%):

| Arm | µs/pass/thread (median; range) | Δ vs base | Share of a real 15.2 ms pass |
|---|---|---|---|
| base (pageable copies, allocator events) | 4,855 (4,774–4,900) | — | — |
| pinned (pinned buffers, sync after each D2H to keep RELION's semantics) | 5,841 | **+986** | **+6.5%** |
| noevents (no event record/query) | 4,395 | −460 | −3.0% |
| nocopies | 2,814 | −2,041 | −13.4% |
| nosmall (drop the 22 + 15 copies < 4 KB) | 3,426 | −1,429 | −9.4% |
| batched (pinned, one wait per pass) | 4,495 | −359 | −2.4% |
| kernels only | 1,990 | −2,865 | −18.8% |

## Comparison and conclusion

- **Copies are the largest host CUDA overhead (~13% of a pass), and the 37 tiny copies under 4 KB account for most of it (~9%).** Removing every per-copy wait saves only ~2.4%, so the cost is the number of tiny pageable copy calls, not the waits or the staging.
- **Pinning with RELION's current semantics is counterproductive (+6.5%):** an explicit sync after every download costs more than the pageable fast path. This supports [[Q5b]]'s "no blanket pinning" and removes pinning as a lever.
- **Allocator events are worth ~3%.**
- **Implication for [[I53]] step 2:** pack the tiny per-particle uploads and readbacks (scalars, indices, small weight arrays) into one staging buffer per direction, or keep them on the device. Size the candidate copies by call site before implementation. A microbenchmark only bounds the gain; L3 pairs decide it.
