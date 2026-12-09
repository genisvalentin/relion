---
type: "experiment"
id: "EXP-INT17-MB"
title: "opt/int17 (opt/int16 + I86 slices 2/2b + I88 guard): L3-MBRIB qualification on the v2 restart"
issues: ["[[I86]]", "[[I88]]"]
kind: "qualification"
test_layer: "L3"
fixture_id: "FIX-RIB-MB6K"
policy_id: "POL-GATES"
execution_state: "complete"
quality_verdict: "pass on both runs against both controls (largest coarser delta +0.011 A, SSU head)"
performance_verdict: "faster; launch wall 1,105.3 / 1,113.2 s vs session native 2,304.7 s (2.09x / 2.07x) and vs control 2,193.6 s (1.98x / 1.97x)"
provenance: "measured"
source_shas: ["77d41fe270cd0e7761b714ce0d171718714b2174", "5897ed9d0039444a38ad37890d32153539950e64"]
artifact_paths: ["runs/INT17/build.sh", "runs/INT17/queue.sh", "runs/INT17/queue.out", "runs/INT17/smoke.sh", "runs/INT17/smoke.out", "runs/INT17/gates.json", "runs/INT17/gates-vs-session-native.json", "runs/INT17/l3-r1/body_fsc.json", "runs/INT17/l3-r1/quality.json", "runs/INT17/l3-r1/exit.json", "runs/INT17/l3-r2/body_fsc.json", "runs/INT17/l3-r2/quality.json", "runs/INT17/l3-r2/exit.json", "runs/INT17/native-r1/body_fsc.json", "runs/INT17/native-r1/exit.json", "runs/I66/l3.py", "runs/I62/gate_mb.py"]
---

# opt/int17: L3-MBRIB qualification

## Candidate and protocol

- **Candidate:** `opt/int17` @ `77d41fe2` (build `builds/INT17`) = `opt/int16` `08fa2092` + [[I86]] slices 2/2b ([[EXP-I86-SHIFT-TABLES]]) + the [[I88]] dispatch guard.
- **Protocol:** L3-MBRIB on the v2 restart ([[EXP-I62-RESTART-V2]]), 45 updates, `runs/I66/l3.py`. Runs were ordered INT17, native V11-Ada (`5897ed9d`, session bracket), INT17. `runs/I62/gate_mb.py` gated each body against the default control (`runs/I62/baseline-288-r2/native-a`) and against the session native.
- **Smoke** (`runs/INT17/smoke.sh`, U1):
  - **Table check mode:** 0 bitwise mismatches in 1.78e11 and 1.71e11 per-pair comparisons.
  - **Default run:** 72.5 s.
  - **Earlier attempt:** a first attempt inside `queue.sh` never ran (census campaign allowlist) and passed vacuously. Both causes are fixed.

## Wall

| run | launch wall (s) | vs control 2,193.6 s | vs session native 2,304.7 s |
|---|---:|---:|---:|
| INT17 r1 | 1,105.3 | 1.98× | 2.09× |
| INT17 r2 | 1,113.2 | 1.97× | 2.07× |
| session native | 2,304.7 | 0.95× | — |

The session native ran 5.1% slower than the control recorded earlier the same day. The same-session ratios are the claim.

## Per-update wall (s)

| update | control | session native | INT17 r1 | INT17 r2 |
|---|---:|---:|---:|---:|
| 1 | 78 | 82 | 62 | 62 |
| 2 | 96 | 98 | 72 | 73 |
| 3 | 87 | 87 | 64 | 64 |
| 4 | 84 | 86 | 58 | 58 |
| 5 | 88 | 94 | 64 | 65 |
| 6 | 66 | 70 | 32 | 32 |
| 7 | 69 | 74 | 36 | 39 |
| 8 | 72 | 78 | 37 | 36 |
| 9 | 129 | 136 | 38 | 37 |
| 10 | 117 | 134 | 40 | 39 |
| 11 | 167 | 180 | 24 | 22 |
| 12 | 167 | 173 | 24 | 23 |
| 13 | 7 | 7 | 6 | 6 |
| final (joined) | 959 | 998 | 541 | 548 |

The joined Nyquist pass is now 49% of the candidate's wall: 541 of 1,105 s.

## Gates (crossing deltas in Å, candidate − control; one-sided limit +0.10)

| run | control | LSU 0.143 | LSU 0.5 | SSU body 0.143 | SSU body 0.5 | SSU head 0.143 | SSU head 0.5 | verdict |
|---|---|---:|---:|---:|---:|---:|---:|---|
| r1 | default | −0.011 | −0.003 | −0.002 | −0.005 | +0.007 | −0.001 | pass |
| r2 | default | −0.025 | −0.004 | −0.005 | +0.002 | −0.011 | −0.001 | pass |
| r1 | session native | −0.013 | −0.001 | −0.002 | −0.002 | +0.011 | −0.012 | pass |
| r2 | session native | −0.027 | −0.002 | −0.005 | +0.004 | −0.007 | −0.011 | pass |
| session native | default | +0.002 | −0.002 | −0.000 | −0.003 | −0.004 | +0.011 | pass |

## Conclusion

`opt/int17` qualifies: 2.07–2.09× against the same-session native, every per-body gate passes against both controls, and the table check is exact.

Before a release it needs the [[I86]] slice-2 shared-memory guard (`wp/I86-tab-guard` @ `a9e71d1c`, reproduction queued). The guard changes nothing for this fixture (T = 52). The [[I86]] slices 3 and 4 are tested separately and would join a later integration.
