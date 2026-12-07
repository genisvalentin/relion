---
type: "experiment"
id: "EXP-H7-FINE-BARRIER-L2"
title: "Fine scoring pixel-pass barriers: bitwise kernel test and L2 parity"
issues: ["[[H7]]"]
kind: "parity"
test_layer: "L2"
fixture_id: "FIX-BG-L2"
policy_id: "POL-GATES"
execution_state: "complete"
quality_verdict: "pass-scoped-l2"
performance_verdict: "not-scored"
provenance: "measured"
source_shas: ["3b93b77b6fbde30b6d4094e4713757ed7853a2e7", "2cc0a1fb3f6a54993f12faa561bf55d7ee98e0b7", "5b724019845758b43cd1d2ec8a7c2bc306f1f2cd"]
harness_shas: []
artifact_paths: ["runs/BacklogReview-20261206/fine-barrier-spike.txt", "runs/BacklogReview-20261206/screen-h7-fine-barrier.sh", "runs/BacklogReview-20261206/H7-fine-barrier-qual/l2.log", "runs/BacklogReview-20261206/H7-fine-barrier-qual/l2/build.txt", "runs/BacklogReview-20261206/H7-fine-barrier-qual/l2/L5/compare-cand.json", "runs/BacklogReview-20261206/H7-fine-barrier-qual/l2/G3/compare-cand.json", "runs/BacklogReview-20261206/H7-fine-barrier-qual/l2/RE2/compare-cand.json"]
---

# Fine scoring pixel-pass barriers: bitwise kernel test and L2 parity

`wp/H7-finebarrier` adds an opt-in launch to the FD1 direct fine scorer (`RELION_H7_FINE_ELIDE_BARRIERS=1`, default off). Before reduction, each thread writes only its own column of the shared partials; replace the pixel-pass barriers with a single block barrier before reduction. Retain the grouped kernel's separate job-index publication barrier, reduction tree, per-thread summation order, and all sampling and geometry.

Standalone test `tests/h7_fine_barrier.cu` on sm_89: six synthetic shapes, including partial/full tiles, contiguous jobs, non-contiguous grouped jobs and a no-pixel path, all bitwise equal. Longer contiguous arms ran **24.745 → 21.694 µs** and **90.838 → 74.498 µs** in batches of 256 launches (−12.33% and −17.99%; ABBA). Grouped nonempty cases improved 1.41–3.53% in the synthetic screen. Neither the synthetic geometry nor launch-batch times establish end-to-end gain.

On the verified `5b724019` build, all three regimes used one iteration and 1,000 particles with four threads. `L5` used the contiguous path (`RELION_H13_FD3=0`); `G3` and ribosome `RE2` selected the grouped path's same-input comparison to the old contiguous kernel (`RELION_H13_FD3=2`). All 9 baseline/repeat/candidate executions completed. Every candidate preserved the stored pose and shift values; the broad RE2 significant-count difference matched the number of differing rows in the no-change repeat. No geometry or optics defaults changed.

| Regime | Repeat vs base: min map FSC | Candidate vs base: min map FSC | Significant counts differing: repeat | Significant counts differing: candidate |
|---|---:|---:|---:|---:|
| L5 | 0.9999999994 | 0.9999999994 | 0 | 0 |
| G3 | 0.9999999939 | 0.9999999938 | 0 | 0 |
| RE2 | 0.9999999829 | 0.9999999830 | 1 | 1 |

The sole RE2 count mismatch was the **same particle and same change** in both arms: `002461@subset.mrcs`, 21,355 in the base and 21,354 in both the repeat and candidate. The L2 gate does not establish full-refinement quality, throughput, or integration eligibility. The same-binary BG L3 comparison is scored separately (`qualify-h7-fine-barrier.sh`).
