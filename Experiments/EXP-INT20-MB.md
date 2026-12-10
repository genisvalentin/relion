---
type: "experiment"
id: "EXP-INT20-MB"
title: "opt/int20 (opt/int19 + I72 GPU other-body sum + I91 single projector copy + I61 job-slot fix): L3-MBRIB qualification on the v3 fixture"
issues: ["[[I72]]", "[[I91]]", "[[I61]]"]
kind: "qualification"
test_layer: "L3"
fixture_id: "FIX-RIB-MB6K"
policy_id: "POL-GATES"
execution_state: "complete"
quality_verdict: "pass against the v3 control (largest coarser delta +0.006 A, LSU at 0.5) and against INT19 l3-r1 (+0.017 A, head at 0.143)"
performance_verdict: "launch wall 763.8 s vs v3 control 1,715.2 s (2.25x) and vs INT19 798.1 s (-4.3%, different sessions); body updates 1-10 -1 to -4 s each"
provenance: "measured"
source_shas: ["51eaff78b66e61eb691db5d9e5a2af9867900c6d"]
artifact_paths: ["runs/INT20/build.sh", "runs/INT20/queue.sh", "runs/INT20/queue.out", "runs/INT20/gates.json", "runs/INT20/gates-vs-int19.json", "runs/INT20/l3-r1/exit.json", "runs/INT20/smoke-r1"]
---

# opt/int20: L3-MBRIB qualification (v3 fixture)

## Candidate and protocol
- **Candidate:** `opt/int20` @ `51eaff78` (build `builds/INT20`) = `opt/int19` plus three merged branches:
  - [[I72]] `wp/I72-gpu` @ `211db5f4`. G1 is on by default: the other-body projections are summed on the GPU. The G2 device tail is off by default (`RELION_I72_DEV=1` enables it).
  - [[I91]] `wp/I91-projmem` @ `a274a78a`: only the K1 projector copy is kept.
  - [[I61]] `wp/I61-jobs` @ `a4c6ab58`: one spare job slot.
- **Smoke at U1** (`runs/INT20/smoke-r1`), all checks within bounds:
  - N20C:
    - I86 table check: 0 mismatches in 6.10e10 + 6.34e10 comparisons;
    - wavg group check: 0 mismatches in 5.81e9 + 5.84e9;
    - I72 device-tail check: 8,192 calls, max relative 3.2e-14.
  - N20G (I72 GPU sum against the host sum): 8,192 calls, max relative 5.0e-8, 0 support mismatches.
  - N20 (default): 8,192 GPU sums, no fallback, 58.0 s.
- **L3-MBRIB:** one run (`runs/INT20/l3-r1`); I49 fallback lines 0.
- **Gates:** per body ([[POL-GATES]]), against the v3 default control `runs/I62/baseline-288-r3/native-a` (1,715.2 s) and against `runs/INT19/l3-r1`.

## Wall per update (s)
| update | control | INT19 | INT20 |
|---|---:|---:|---:|
| 1–5 | 78, 81, 77, 77, 78 | 51, 52, 44, 41, 43 | 50, 48, 41, 37, 39 |
| 6–10 | 68, 68, 69, 61, 65 | 29, 30, 30, 17, 18 | 26, 27, 27, 16, 16 |
| 11 | 6 | 4 | 4 |
| final (joined) | 977 | 429 | 425 |
| **launch wall** | **1,715.2** | **798.1** | **763.8 (2.25×)** |

- **Body updates 1–10:** −1 to −4 s each (−7 to −10%) against INT19, consistent with the I72-G1 census, where U7 was −2.95 s (−8.1%) in interleaved pairs.
- **Joined pass:** −4 s; it is device-bound, and subtraction there is a small share.
- INT19 and INT20 ran in different sessions, so the −4.3% (34.3 s) is not a paired measurement. The per-update pattern matches the paired census.

## Gates (crossing deltas in Å, candidate − control; one-sided limit +0.10)
| body | vs control 0.143 | 0.5 | vs INT19 0.143 | 0.5 | verdict |
|---|---:|---:|---:|---:|---|
| LSU | +0.001 | +0.006 | −0.001 | −0.002 | pass |
| SSU body | +0.001 | −0.001 | −0.002 | +0.001 | pass |
| SSU head | +0.000 | −0.025 | +0.017 | −0.004 | pass |

## Conclusion
`opt/int20` qualifies and replaces `opt/int19` as the multi-body candidate:
- 2.25× against the v3 control, with every per-body gate passing against both controls;
- every same-call check is clean;
- it also fixes the `--oversampling 0` abort and the 288 px out-of-memory with two followers on 8 GB.
