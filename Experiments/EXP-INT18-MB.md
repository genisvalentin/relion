---
type: "experiment"
id: "EXP-INT18-MB"
title: "opt/int18 (opt/int17 + I86 slice-2 guard, slice 3, slice 4 at group 8): L3-MBRIB qualification on the v2 restart"
issues: ["[[I86]]"]
kind: "qualification"
test_layer: "L3"
fixture_id: "FIX-RIB-MB6K"
policy_id: "POL-GATES"
execution_state: "complete"
quality_verdict: "pass on both runs against the default control, the session native and the INT17 bracket (largest coarser delta +0.007 A)"
performance_verdict: "faster; launch wall 1,017.9 / 1,021.9 s vs same-session INT17 1,085.2 s (-6.2% / -5.8%); 2.26x vs session native 2,304.7 s; 2.16x / 2.15x vs control 2,193.6 s"
provenance: "measured"
source_shas: ["d0c66fe75f57e4855de00549fb7a07bba1625e19", "77d41fe270cd0e7761b714ce0d171718714b2174"]
artifact_paths: ["runs/INT18/build.sh", "runs/INT18/queue.sh", "runs/INT18/queue.out", "runs/INT18/gates.json", "runs/INT18/gates-vs-session-native.json", "runs/INT18/gates-vs-int17.json", "runs/INT18/l3-r1/body_fsc.json", "runs/INT18/l3-r1/exit.json", "runs/INT18/l3-r2/body_fsc.json", "runs/INT18/l3-r2/exit.json", "runs/INT18/int17-r3/body_fsc.json", "runs/INT18/int17-r3/exit.json", "runs/I66/l3.py", "runs/I62/gate_mb.py"]
---

# opt/int18: L3-MBRIB qualification

## Candidate and protocol

- **Candidate:** `opt/int18` @ `d0c66fe7` (build `builds/INT18`) = `opt/int17` ([[EXP-INT17-MB]]) plus three [[I86]] changes:
  - the slice-2 shared-memory guard `a9e71d1c`;
  - slice 3 `3ff72844` (BP8 per-orientation pair ranges);
  - slice 4 `198c9f87` (wavg over groups of consecutive orientations, default group 8).

  Each changed file is byte-identical to its separately tested branch.
- **Smoke** (U1):
  - N18C, check mode: table check 0 mismatches in 9.12e10 + 9.46e10 comparisons; group check 0 in 6.17e9 + 6.20e9.
  - N18, default: 70.0 s.
- **L3-MBRIB** (v2 restart, 45 updates): runs in the order INT18, INT17, INT18. The INT17 run is the same-session bracket for the increment. The native ratio uses today's session native `runs/INT17/native-r1` (2,304.7 s, run 2 h earlier).
- **Gates:** per body ([[POL-GATES]]) against the default control `runs/I62/baseline-288-r2/native-a`, the session native and the INT17 bracket.

## Wall

| run | launch wall (s) | vs INT17 bracket 1,085.2 s | vs session native 2,304.7 s | vs control 2,193.6 s |
|---|---:|---:|---:|---:|
| INT18 r1 | 1,017.9 | −6.2% | 2.26× | 2.16× |
| INT18 r2 | 1,021.9 | −5.8% | 2.26× | 2.15× |
| INT17 r3 (bracket) | 1,085.2 | — | 2.12× | 2.02× |

INT17's earlier runs took 1,105.3 and 1,113.2 s ([[EXP-INT17-MB]]); session-to-session variation is about 2%.

## Per-update wall (s)

| update | INT17 r3 | INT18 r1 | INT18 r2 |
|---|---:|---:|---:|
| 1–5 | 63, 72, 63, 58, 64 | 61, 71, 64, 60, 64 | 61, 71, 62, 58, 64 |
| 6–10 | 32, 36, 37, 37, 38 | 32, 39, 36, 37, 37 | 32, 38, 36, 40, 37 |
| 11–13 | 21, 21, 5 | 21, 21, 5 | 21, 22, 6 |
| final (joined) | 529 | 460 | 465 |

- **Where the gain is:** almost entirely in the joined Nyquist pass, −66.5 s (−12.6%). The separate J14 measurements predicted about −71 s: slice 3 −19.5, slice 4 at group 4 −46.5, group 8 a further −5.5.
- **Other updates:** unchanged within ±3 s.
- **Share:** the joined pass is now 45% of the candidate's wall (460 of 1,018 s).

## Gates (crossing deltas in Å, candidate − control; one-sided limit +0.10)

| run | control | LSU 0.143 | LSU 0.5 | SSU body 0.143 | SSU body 0.5 | SSU head 0.143 | SSU head 0.5 | verdict |
|---|---|---:|---:|---:|---:|---:|---:|---|
| r1 | default | +0.003 | −0.001 | −0.000 | −0.004 | +0.003 | +0.005 | pass |
| r2 | default | −0.030 | −0.002 | −0.005 | −0.002 | −0.035 | +0.005 | pass |
| r1 | session native | +0.000 | +0.001 | −0.000 | −0.001 | +0.007 | −0.006 | pass |
| r2 | session native | −0.032 | −0.001 | −0.005 | +0.000 | −0.031 | −0.006 | pass |
| r1 | INT17 bracket | +0.004 | +0.002 | +0.004 | +0.001 | −0.017 | +0.006 | pass |
| r2 | INT17 bracket | −0.028 | +0.001 | −0.001 | +0.003 | −0.055 | +0.006 | pass |
| INT17 r3 | default | −0.001 | −0.003 | −0.004 | −0.005 | +0.021 | −0.001 | pass |

## Conclusion

`opt/int18` qualifies and replaces `opt/int17` as the multi-body candidate:
- 6% faster than INT17 in the same session, and 2.26× against the session native;
- every per-body gate passes against all three controls;
- both exactness checks are clean.
