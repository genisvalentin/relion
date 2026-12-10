---
type: "experiment"
id: "EXP-I93-QUAL"
title: "opt/int22 (opt/int21 + I93 S1/S2/S4/V1) qualification: FIX-BG-L3 interleaved vs v13 and opt/int21, L3-MBRIB transfer"
issues: ["[[I93]]", "[[I92]]"]
kind: "qualification"
test_layer: "L3"
fixture_id: "FIX-BG-L3"
policy_id: "POL-INTEGRATION"
execution_state: "complete"
quality_verdict: "every check mode bitwise clean (U1 and BG L3); strict FSC PASS on all BG arms vs pinned and same-session v13; L3-MBRIB per-body gates PASS vs native and vs opt/int20"
performance_verdict: "BG L3 59.5 s twice = 10.10x vs pinned 601.0 s; same session -1.7 s vs opt/int21 (-2.8%), -2.85 s vs v13 (-4.6%), faster in every pair; start-up 3.5 -> 2.0 s; L3-MBRIB 776.5 s single run (2.21x), no claim"
provenance: "measured"
source_shas: ["b16079065ff5c5e1869c9323f0d8ad5b72346a6f", "2b4b8126ece2a2b74373664e62087d15c682a178", "5119645236dad3e59ba3e5432452261801a40655"]
artifact_paths: ["runs/I93/q6.sh", "runs/I93/q6.out", "runs/I93/q6/table.json", "runs/I93/q6/T93F/mstep.txt", "runs/I93/q6/C93F/run.log", "runs/I93/q7.sh", "runs/I93/q7.out", "runs/I93/q7-gates.json", "runs/I93/q7-gates-vs-int20.json", "runs/INT21/build.sh", "runs/INT21/build-I93e.out"]
---

# `opt/int22` qualification

**Candidate:** `opt/int22` @ `b1607906` (build `builds/I93e`, V11-Ada recipe) = `opt/int21` @ `2b4b8126` ([[I92]]: `opt/int20` + v13) + [[I93]] S1, S2, S4 and V1, all default-on. Opt-outs: `RELION_I93_INITOVL=0`, `RELION_I93_PREREAD=0`, `RELION_I93_HOSTLIST=0`, `RELION_I93_VOLPACK=0`. Laptop RTX 2000 Ada, 2026-12-10, runs in `runs/I93/q6` (FIX-BG-L3) and `runs/I93/q7-mbrib` (L3-MBRIB).

## Checks

- **U1 multi-body smoke** (F93C, F93): I86 table/group checks 0 mismatches; V1 check 6 + 6 reconstruct calls, 0 mismatching; the leader printed all three host lines and the S4 notice: `I93_F_U1 PASS`.
- **FIX-BG-L3 check arm C93F** (`RELION_I93_PREREAD=2 RELION_I93_INITOVL=2 RELION_I93_VOLPACK=2`, I86 table/group and I82 fine-job checks): pre-read byte-identical on all three ranks (0 / 2,279 / 2,222 images); overlapped low-pass bitwise; V1 43 + 42 calls, 0 mismatching; I86 tables 0 mismatches in 4.6e10 + 5.1e10: `I93_F_L3_CHECK PASS`.

## FIX-BG-L3 timing, n3/j8, interleaved twice

Order per round: v13, `opt/int21`, `opt/int22` with every I93 switch off (F93X), `opt/int22` default (F93). Wall from `WALL_SECONDS`.

| arm | wall (s) | mean | it2 | it3–10 | it11–20 | final |
|---|---|---:|---:|---:|---:|---:|
| v13 (`V13-Ada`) | 62.2, 62.5 | 62.35 | 10.21 | 13.93 | 25.42 | 6.91 |
| `opt/int21` | 61.5, 60.9 | 61.2 | 9.13 | 14.22 | 25.30 | 6.79 |
| `opt/int22`, I93 off | 61.3, 60.4 | 60.85 | 9.00 | 14.25 | 25.04 | 6.85 |
| **`opt/int22`** | **59.5, 59.5** | **59.5** | 8.87 | 14.22 | 25.23 | 6.86 |
| `opt/int22` + MSTEP timers (T93F) | 59.5 | — | 9.07 | 13.77 | 25.51 | 6.91 |

- **Paired:** `opt/int22` − `opt/int21` −2.0 / −1.4 s (mean −1.7 s, −2.8%); − I93-off −1.8 / −0.9 s; − v13 −2.7 / −3.0 s (−4.6%). Faster in every pair, as pre-registered.
- **Start-up** (launch → it000): 2.06 s for F93.2 and 1.96 s for T93F, against 3.51 s for F93X.2 and 3.53–3.56 s for `opt/int21`. The round-1 start-up values of F93X.1 and F93.1 (7.09, 5.96 s) include waiting for the bench lock held by the P2 harness between arms; their walls (measured inside the lock) are unaffected.
- **Rank-1 start-up split (T93F):** exec → main 0.19 s, GPU/MPI set-up 0.20 s, `initialiseGeneral` 0.33 s, threaded pre-read 0.11 s, sigma2 0.34 s ‖ low-pass 0.64 s (join 0.30 s), initial write 0.06 s; `initialise()` 1.67 s.
- **Quality:** every arm passes the strict gate against the pinned baseline (masked 0.143 / 0.5: `opt/int22` 3.0047 / 3.4937 and 3.0083 / 3.4960 Å vs 3.0087 / 3.4951 Å) and against same-session v13.

## Ledger

- **Pinned baseline:** 601.0 s ([[FIX-BG-L3]], `opt/base`, n3/j4). `opt/int22` at n3/j8: 59.5 s in both runs, **10.10×**, 0.6 s under the 60.1 s target ([[02-Roadmap]]). `--j 8` counts under the user's accounting rule.
- **Same-session code-only deltas** (the change's own credit): −1.7 s (−2.8%) against `opt/int21`, −2.85 s (−4.6%) against v13, faster in every pair. I93 alone (same binary, switches off): −1.35 s.
- **Caveat carried from [[I92]] step 2:** machine state drifts between sessions (v11 ran 66.0–66.5 s on 12-07 and 62.2–62.6 s on 12-10). The pinned ratio is the project's convention; the same-session deltas above are the controlled evidence. No fresh native run, by the user's budget rule.

## L3-MBRIB transfer (one run, budget rule)

`runs/I66/l3.py runs/I93/q7-mbrib --build I93e` on [[FIX-RIB-MB6K]] v3 (288-grid restart, 45 updates):
- Engagement: S1 overlap and S4 host list printed; V1 served 52 + 55 reconstruct calls per follower, 50.3–50.4% of the bytes (multi-body has no symmetrisation); S2 does not apply to a `--continue` restart.
- Wall 776.5 s: 2.21× against the v3 native control (1,715.2 s). `opt/int20`'s l3-r1 ran 763.8 s in an earlier session (+1.7%, a cross-session single-run difference: updates 1–11 within 2 s each, the final pass +4 s). No speed claim either way.
- Per-body gates (Δ crossing 0.143 / 0.5, Å): against native LSU −0.001 / +0.003, SSU body +0.006 / +0.006, SSU head +0.025 / −0.005; against `opt/int20` LSU −0.002 / −0.004, SSU body +0.004 / +0.006, SSU head +0.025 / +0.019. All pass.

## Decision

`opt/int22` is the qualified candidate for the beta-gal 10× goal and the source for the next release or P100 test package. Release tagging is a separate user decision ([[06-Releases]]).
