---
type: "experiment"
id: "EXP-I49-WARM-REF"
title: "Bounded host Fourier destination retention on opt/int13"
issues: ["[[I49]]"]
kind: "comparison"
test_layer: "L3"
fixture_id: "FIX-BG-L3"
policy_id: "POL-GATES"
execution_state: "complete"
quality_verdict: "strict-pass"
performance_verdict: "within-spread-not-integrated"
provenance: "measured"
paired_n: 3
wall_delta_pct: -0.46
source_shas: ["3b5f1654c19226f79a765a97ff484d834c02de19", "71fafeb90d49c92e494e7b90fa8317d6aed1acce"]
harness_shas: []
artifact_paths: ["runs/BacklogReview-20261206/qualify-i49-warm.sh", "runs/BacklogReview-20261206/test-i49-warm.py", "runs/BacklogReview-20261206/I49-warm-qual/build.txt", "runs/BacklogReview-20261206/I49-warm-qual/unit.log", "runs/BacklogReview-20261206/I49-warm-qual/timed.log", "runs/BacklogReview-20261206/I49-warm-qual/diag.log", "runs/BacklogReview-20261206/I49-warm-qual/summary.txt", "runs/BacklogReview-20261206/I49-warm-qual/fsc.svg"]
---

# Bounded host Fourier destination retention on opt/int13

`wp/I49-warm-ref` (`71fafeb9`), CUDA 13.2 sm_89 `builds/I49Warm`. Both executables passed their hash checks. The linked `Projector` reset test passed: off and over-cap release storage; bounded retention preserves the small view, origin and samples; rebuilding the same shape reuses the storage and a growth case reallocates. Only the single-reference, single-body, 3-rank CUDA gold-standard path retains bytes (up to 96 MiB per follower); the final joined update releases them. No device residency or copy elision is implemented.

One discarded warm-up followed by three n3/j8 same-binary pairs with `RELION_I49_KEEP_FOURIER_HOST=1` versus unset. All arms completed the joined iteration. The five candidate arms passed both strict FSC crossings vs the session and pinned v1 references.

| Pair | Off wall (s) | On wall (s) | Paired wall Δ |
|---|---:|---:|---:|
| A (off, on) | 66.0 | 65.2 | −1.21% |
| B (on, off) | 65.2 | 65.1 | −0.15% |
| C (off, on) | 65.1 | 64.8 | −0.46% |

Paired median −0.46%; off span 0.9 s. Candidate j12/j16 screens: 65.4/68.1 s. No j8 cgroup throttling. SM clock medians differed by +75/−210/−15 MHz (candidate minus control), so do not attribute small differences to the retention mechanism. The most favorable wall pair was not isolated to reference setup.

| Diagnostic follower | Retentions / same-size reuse | Fourier D2H API off → on (s) | Reference build off → on (s) |
|---|---:|---:|---:|
| 1 | 20 / 5 | 1.478 → 1.414 | 2.464 → 2.445 |
| 2 | 20 / 5 | 1.453 → 1.404 | 2.430 → 2.419 |

The diagnostic pair is separate from timed runs. The D2H API includes waiting and staging; its 49–64 ms reduction was not replicated independently, and the inclusive reference-build change was only 11–19 ms over 21 calls per follower. **Do not merge**: no credible wall or stage gain sufficient to keep up to 192 MiB of extra live host allocations across M-step. Leave `opt/int13` unchanged. See [[EXP-INT12-TRACE-RECHECK]] for evidence that a wider all-device handoff cannot simply drop the host Fourier consumer.
