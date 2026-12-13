---
type: "experiment"
id: "EXP-INT19-MB"
title: "opt/int19 (opt/int18 + I86 slice 6, BP8 translated column and packed pairs): L3-MBRIB qualification on the v3 fixture"
issues: ["[[I86]]"]
kind: "qualification"
test_layer: "L3"
fixture_id: "FIX-RIB-MB6K"
policy_id: "POL-GATES"
execution_state: "complete"
quality_verdict: "pass against the v3 default control (largest coarser delta +0.009 A, LSU at FSC 0.5)"
performance_verdict: "launch wall 798.1 s vs v3 control 1,715.2 s (2.15x); increment over opt/int18 measured on J12 only (-26 s, EXP in I86 slice 6)"
provenance: "measured"
source_shas: ["7fef0707eef2e7782908066ae9a935ff24149387"]
artifact_paths: ["runs/INT19/build.sh", "runs/INT19/queue.sh", "runs/INT19/queue.out", "runs/INT19/gates.json", "runs/INT19/l3-r1/exit.json", "runs/INT19/smoke-r1"]
---

# opt/int19: L3-MBRIB qualification (v3 fixture)

## Candidate and protocol
- **Candidate:** `opt/int19` @ `7fef0707` (build `builds/INT19`) = `opt/int18` plus [[I86]] slice 6 as default (`RELION_I86_BP8COL=2`: per-block translated pixel columns in shared memory, one packed entry per significant pair).
- **Smoke (U1, v3):** N19C check mode: table check 0 mismatches in 6.10e10 + 6.34e10 comparisons; wavg group check 0 in 5.81e9 + 5.84e9. N19 default 59.5 s.
- **L3-MBRIB:** one run (`runs/INT19/l3-r1`). The queued INT18 bracket and second INT19 run were cancelled (2026-12-10) under the one-L3-run budget; the increment over INT18 is the slice-6 J12 measurement (two interleaved pairs, −26.0 s, −5.6%).
- **Gates:** per body ([[POL-GATES]]) against the v3 default control `runs/I62/baseline-288-r3/native-a` (1,715.2 s).

## Wall per update (s)
| update | control | INT19 |
|---|---:|---:|
| 1–5 | 78, 81, 77, 77, 78 | 51, 52, 44, 41, 43 |
| 6–10 | 68, 68, 69, 61, 65 | 29, 30, 30, 17, 18 |
| 11 | 6 | 4 |
| final (joined) | 977 | 429 |
| **launch wall** | **1,715.2** | **798.1 (2.15×)** |

The joined pass is 54% of the candidate's wall (429 of 798 s).

## Gates (crossing deltas in Å, candidate − control; one-sided limit +0.10)
| body | 0.143 | 0.5 | verdict |
|---|---:|---:|---|
| LSU | +0.002 | +0.009 | pass |
| SSU body | +0.003 | −0.001 | pass |
| SSU head | −0.016 | −0.021 | pass |

## Conclusion
`opt/int19` qualifies and replaces `opt/int18` as the multi-body candidate: 2.15× against the v3 control with every per-body gate passing, and both exactness checks clean.
