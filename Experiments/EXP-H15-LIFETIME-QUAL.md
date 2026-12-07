---
type: "experiment"
id: "EXP-H15-LIFETIME-QUAL"
title: "CUDA stream lifetime fix: GPU regression, traced beta-gal and untraced parity"
issues: ["[[H15]]"]
kind: "qualification"
test_layer: "L3"
fixture_id: "FIX-BG-L3"
policy_id: "POL-GATES"
execution_state: "complete"
quality_verdict: "strict-pass"
performance_verdict: "not-scored"
provenance: "measured"
source_shas: ["bca0d4902e7a69d68285e1650ff2ddab2f587e12", "b779f5978ae3b56de4e4c58f8e43870c0913c66f"]
harness_shas: []
artifact_paths: ["runs/H15/build-h15.sh", "runs/H15/qualify-h15.sh", "runs/H15/unit-green.out", "builds/H15Lifetime/executables.sha256", "runs/H15/lifetime-qualification/trace-receipt.txt", "runs/H15/lifetime-qualification/trace-a/run.log", "runs/H15/lifetime-qualification/trace-b/run.log", "runs/H15/lifetime-qualification/trace-c/run.log", "runs/H15/lifetime-qualification/l2.txt", "runs/H15/lifetime-qualification/l3.txt"]
---

# CUDA stream lifetime fix qualification

Build `H15Lifetime` at `b779f597`: both CUDA executable hashes verified. The device bundle owns the class and priority streams until its allocator is destroyed. The GPU regression failed on v10, then passed on the candidate: it forced two cache evictions after the first optimiser was deleted, observed successful CUDA event recording on both of that optimiser's streams, and counted all four owned streams destroyed only at bundle teardown.

Three full beta-gal n3/j8 runs with the v10 recurrence-screen configuration (rank-1 CUDA/NVTX, NVTX stages and M-step timers on, memory probe off) exited 0, wrote the it020 and joined outputs, and produced nonempty trace reports. v10 had failed one of two runs in this mode ([[EXP-H15-V10-RECHECK]]). This does not establish the original failing API arguments or guarantee that other Nsight/CUDA combinations are free of related issues.

Untraced G3/L5 each matched all 1,000 particles with identical poses and significant counts. Minimum map FSC was 0.999999993846 and 0.999999999463 respectively. Both untraced beta-gal candidates completed 21 iterations and passed strict FSC gates against the same-session v10 control and the pinned v1 reference. Against v10, masked 0.143 / 0.5 deltas were +0.00006 / −0.00025 Å and +0.00036 / −0.00045 Å. Untraced wall was 66.0 s control, 65.8/65.6 s candidate. No speedup claim and no release tag change.
