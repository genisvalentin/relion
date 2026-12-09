---
type: "experiment"
id: "EXP-I79-PTXJIT"
title: "I79: multi-body launches without CUDA_DISABLE_PTX_JIT, proof arms and new L3-MBRIB timing control"
issues: ["[[I79]]"]
kind: "comparison"
test_layer: "L3"
fixture_id: "FIX-RIB-MB6K"
policy_id: "POL-GATES"
execution_state: "complete"
quality_verdict: "pass; all six per-body crossings within 0.03 A of native-a"
performance_verdict: "not-scored; control change, not a speedup"
provenance: "measured"
source_shas: ["5897ed9d0039444a38ad37890d32153539950e64"]
artifact_paths: ["runs/I62/baseline.py", "runs/I62/replay288.py", "runs/I63/census.py", "runs/I66/queue-r2.sh", "runs/I79/jit-r1", "runs/I79/control-r1/quality.json", "runs/I79/control-r1/body_fsc.json", "runs/I63/probes/jit_cache_probe.txt"]
---

# I79: PTX-JIT launch rule for multi-body runs

## Harness change

The I62/I63 launchers (`runs/I62/{baseline,baseline288,replay288,smoke,smoke_two_body,probe_j2}.py`, `runs/I63/census.py`) no longer set `CUDA_DISABLE_PTX_JIT` and strip an inherited `CUDA_DISABLE_PTX_JIT`/`CUDA_FORCE_PTX_JIT`.

- **Receipts:** every run records `i49.json` / `exit.json:i49_fallback_lines`, the number of `I49 cuFFT|CUDA error` and `I49: … CPU reconstruct` lines in `run.log`. Any fallback line fails the run.
- **Diagnostic flag:** `replay288.py --disable-ptx-jit` is a diagnostic only; it tolerates fallback.

## Proof arms (L2-MBSMOKE, U1 replay, `builds/V11-Ada`, one fresh `CUDA_CACHE_PATH`, run in order A, C, B by `runs/I66/queue-r2.sh`)

| arm | launch | result |
|---|---|---|
| A | `CUDA_DISABLE_PTX_JIT=1`, empty cache | exit 1 after 9 s: `failed to create cufft plan` at `projector.cpp:94` (I49 projector `cufftMakePlanMany`) on both followers; no I49 line reached |
| C | JIT enabled, same cache | exit 0, `I62_REPLAY_FIRST_UPDATE_PASS`, 0 fallback lines; cache 4 → 276 kB |
| B | `CUDA_DISABLE_PTX_JIT=1`, the cache warmed by C | exit 0, pass, 0 fallback lines |

With the flag set, the outcome therefore depends on the cache history:

- **Cold cache:** the run aborts.
- **Partly warm cache** (projector plans cached, the 288³ Z2D plan not): the I62 repeats ran, with every I49 reconstruction falling back to the CPU.
- **Warm cache:** GPU reconstruction (as in the I63 census).

Without the flag the GPU path is used regardless of the cache.

## L3-MBRIB timing control

`runs/I79/control-r1` was run with `replay288.py --updates 45`, `builds/V11-Ada` (`5897ed9d`), no flag, n3/j2, from the frozen 288-grid restart, on AC power. It exited 0 with native convergence: 13 regular updates plus the joined pass, and 0 I49 fallback lines.

| run | launch wall s | updates 1–8 s | updates 9–12 s | final joined s |
|---|---:|---|---|---:|
| I62 native-a (flag, CPU reconstructions) | 2,544.1 | 89, 105, 99, 100, 104, 79, 82, 83 | 149, 146, 218, 233 | 1,042 |
| I62 native-b (flag, CPU reconstructions) | 2,552.0 | 104, 119, 105, 106, 105, 81, 86, 89 | 166, 155, 201, 200 | 1,015 |
| **I79 control (GPU reconstructions)** | **2,485.0** | 90, 108, 101, 100, 104, 80, 84, 82 | 155, 146, 196, 201 | 1,021 |

Update 13 (all bodies fixed) took 8–9 s in every run.

Per-body corrected masked crossings: the native-b − native-a repeat spread was +0.038/+0.003, +0.006/−0.019 and −0.025/−0.009 Å.

| body | control − native-a at 0.143 / 0.5 Å | [[POL-GATES]] (0.10 Å one-sided) |
|---|---|---|
| LSU | −0.001 / +0.003 | pass |
| SSU body | +0.005 / −0.030 | pass |
| SSU head | −0.028 / −0.005 | pass |

## Conclusion

Launches without the flag are now the rule. The new timing control is 2,485.0 s, 2.3–2.6% below the flagged I62 receipts: this is a control change, not a speedup, mostly in the later updates where I49 now reconstructs on the GPU. Quality is within the repeat spread. Later multi-body speedups on FIX-RIB-MB6K are measured against this control.
