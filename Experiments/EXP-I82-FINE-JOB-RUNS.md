---
type: "experiment"
id: "EXP-I82-FINE-JOB-RUNS"
title: "Fine-job bitmap emitter: exact live worklists and local qualification"
issues: ["[[I82]]"]
kind: "qualification"
test_layer: "L3"
fixture_id: "FIX-BG-L3"
policy_id: "POL-GATES"
source_shas: ["171d217344c2f30aa6f05274ac2ae38ebccc04a2", "5119645236dad3e59ba3e5432452261801a40655"]
execution_state: "complete"
quality_verdict: "exact same-call worklist outputs; all three Ada L3 final-map pairs pass strict FSC"
performance_verdict: "local median paired wall -0.81%, mixed sign and near repeat spread; no P100 wall result"
provenance: "Hash-checked CUDA 12.9 stock-layout build of exact root tree c64754da7466d02bd48ad1e1d28e74f21c07eee3. Local runtime on Ada; sm_60 cross-build."
artifact_paths: ["builds/I82-Mixed/executables.sha256", "runs/I82/screen-r1/fd3-0.log", "runs/I82/screen-r1/fd3-2.log", "runs/I82/qual-r1/rib/run.log", "runs/I82/qual-r1/fsc-gates.txt", "runs/I82/v13-stage/artifact.sha256", "runs/I82/v13-stage/executables.sha256", "runs/I82/v13-stage/verified.txt", "runs/I82/v13-stage/fsc-gate.txt"]
---

# I82 — Fine-job bitmap emitter

The CPU packs one short row of coarse significance flags per parent orientation into a scalar mask, reuses it across orientation children, visits surviving translation parents in bit order, and splits jobs at the identical row/chunk/translation-gap boundaries. No scientific cutoff, posterior, or sample changes. Only eligible single-body, 2D CUDA and at most 64 coarse translations; other calls retain the legacy builder. This is a scalar bit scan, not an AVX2 implementation.

## Build and exact worklist checks

The pinned Haswell-host build compiled native `sm_60` and `sm_89` images and verified both binaries. The first review found an undeclared external CUDA helper; the prototype was corrected to declare it in `acc_helper_functions.h` and emit the definition once before the build. `screen-r1` audited 1,000 real emitted worklists on G3 with grouping disabled and 1,000 with FD3 grouping and kernel score-check enabled. I82 exact-compares all four GPU-consumed index streams and both descriptor arrays against the original builder before uploading the new values. G3 used GEMM and logged the same window (`60/76`) in both arms.

The initially selected MPI restart was never launched: both numbered reference half-maps were missing from disk, and the input hash check correctly failed. `qual-r1` used a fresh 240-particle, 360 px, explicitly single-body C1 initialization with the same particle selection, not foreign half-maps. Direct scoring and both MPI followers passed 120 checks each in each of three iterations (720 comparisons). This is a same-call audit and smoke, not a claim of full ribosome convergence or quality transfer.

## Local beta-gal MPI qualification

Same binary, n3/j8, default GEMM/other settings, one Ada GPU. `RELION_I82_FINE_JOBS=0` versus `=1`, off1/on1/on2/off2/off3/on3. No shadow audit in timed runs. [[I60]]'s independent expected-window oracle passed all 21 records in all six runs. Both FSC thresholds were compared on matched final outputs and mask.

| Pair | Legacy, s | Bitmap, s | Paired wall delta | Masked 0.143 ΔÅ | Masked 0.5 ΔÅ | Strict |
|---|---:|---:|---:|---:|---:|---|
| 1 | 63.6 | 62.2 | −2.20% | +0.00113 | +0.00025 | PASS |
| 2 | 62.0 | 61.5 | −0.81% | +0.00115 | −0.00282 | PASS |
| 3 | 62.2 | 62.6 | +0.64% | +0.00262 | −0.00076 | PASS |

Median unprofiled paired delta **−0.81%** near the local spread; not a reproducible full-refinement gain or a native production estimate. The measured local result and exact unchanged work support qualifying the default only within its narrow scope. Operational release gating separately reruns default and opt-out from a clean source archive.

## Source archive handoff

The v13 tree `5119645236dad3e59ba3e5432452261801a40655` adds default enablement, per-iteration engagement and the displayed release suffix. A fresh extraction without `.git` configured the default Pascal profile, built and installed the mixed native profile, reported `5.1.1-relion-opt-v13`, and ran installed MPI n3/j8 default vs opt-out on Ada. Both arms passed all 21 window records; the default engaged 21 times on each follower, the opt-out did not. This separate functional handoff pair ran 62.8 s opt-out / 63.4 s default and passed strict masked FSC (0.143 Δ −0.00121 Å, 0.5 Δ −0.00088 Å). Keep the handoff pair separate from the earlier timing series; both support a near-flat timing interpretation, not a cluster speedup.
