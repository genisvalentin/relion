---
type: "experiment"
id: "EXP-I60-FOURIER-BOX-LOG"
title: "I60: verify the per-pass Fourier-window log"
issues: ["[[I60]]"]
kind: "qualification"
test_layer: "L3"
fixture_id: "FIX-BG-L3"
policy_id: "POL-GATES"
execution_state: "complete"
quality_verdict: "serial CUDA/CPU stdout and mixed-optics records pass; all 21 MPI expectations pass; strict masked FSC pass"
performance_verdict: "not a performance change; no performance claim"
provenance: "measured"
source_shas: ["5897ed9d0039444a38ad37890d32153539950e64", "922691014639d4af5013c605e2019058d90d256e"]
harness_shas: ["7f8f873a9440bae27cf53179f979ed3b7867aba2"]
artifact_paths: ["runs/I60/build.sh", "runs/I60/qualify.sh", "runs/I60/two-optics.sh", "runs/I60/red/cuda-adaptive/run.log", "runs/I60/green-r3", "runs/I60/green-r3/l3/gate.txt", "runs/I60/green-r3/l3/fourier-windows.txt", "runs/I60/two-optics-r1/run.log", "runs/I60/green-r2/cuda-nooversampling/run.log", "runs/I60/baseline-nooversample/exit.txt", "builds/I60FourierBoxLog/source.sha", "builds/I60FourierBoxLog/executables.sha256"]
---

# I60 verification

The shared logger emits one `FourierBoxSize:` line per iteration and optics group. The N values are Fourier-window side lengths, not the packed half-spectrum width (`N/2+1`), the source FFT or the backprojection extent. The logger uses the same window predicate as the CPU scoring prep, CUDA coarse/fine prep and A2 batched coarse path. It does not change window sizing or order of sampling updates. MPI emits these records from the existing reporting follower, not once per follower.

The earlier v11 default candidate ran the sub200 fixture successfully, then failed the new assertion because the record was absent. The I60 serial and MPI binaries built for native sm_89, contained the new marker, and passed their hashes before/after qualification. The initial test oracle incorrectly used the model box as the optics box and treated a maximum coarse size as an exact size. The corrected oracle verifies the optics remap, even rounding, angular safety cap and the prior update's order before angular resampling changes it.

| Run | Verified log windows (coarse/fine) |
|---|---|
| CUDA and plain CPU, adaptive | 16 / 76 |
| CUDA, strict high-resolution scoring limit 20 Å | 32 / 32 |
| Plain CPU, no oversampling | 76 / n/a |
| Mixed-optics CUDA smoke, groups 1 and 2 | 16 / 76 and 20 / 94 |
| FIX-BG-L3, n3/j8 | all 21 iterations match independent STAR calculations; first 30 / 34, final 256 / 256 |

Strict masked FSC against pinned `baseline_pad1`: corrected Δ0.143 = −0.00182 Å, Δ0.5 = −0.00083 Å, mean FSC [60:120] Δ = +0.00023. There is no timing claim. Separate inherited CUDA `--oversampling 0` abort was reproduced before the patch on the v11 default candidate and after the patch after it logs 76/76 (see [[I61]]); the log data were emitted but that is not a successful CUDA zero-oversampling run. Intermediate map cleanup is recorded in `runs/I60/green-r3/{cleanup.log,deleted.tsv}`.
