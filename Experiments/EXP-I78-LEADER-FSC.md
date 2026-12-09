---
type: "experiment"
id: "EXP-I78-LEADER-FSC"
title: "I78: leader solvent-corrected FSC with both halves processed concurrently"
issues: ["[[I78]]"]
kind: "comparison"
test_layer: "L2"
fixture_id: "FIX-RIB-MB6K"
policy_id: null
execution_state: "complete"
quality_verdict: "not-scored; per-body FSC curves bitwise identical, L3 gates in EXP-INT14-MB"
performance_verdict: "faster; U1 -4.2 s per update (-5.8% of the INT14 update), n=2"
provenance: "measured"
source_shas: ["f8f2a8989b781f5576135f682391ccdebf41ade9", "8225086f42573a96419b066fbb8d98938b68f651"]
artifact_paths: ["runs/INT14/build.sh", "runs/INT14/check-r1", "runs/INT14/ab-r1/summary.md", "runs/INT14/ab-r1/summary.json", "runs/I78/queue-r6.sh", "runs/I78/trpv5-check-r1/run.log", "runs/INT15/diag-r1/U1-ND/run.log", "runs/INT15/diag-r1/U7-ND/run.log", "runs/INT15/diag-r1/U1-NDj6/run.log"]
---

# I78: leader solvent-corrected FSC

## Change

`wp/I78-leader-fsc` (from v12): `reconstructUnregularisedMapAndCalculateSolventCorrectedFSC` on the leader now reads each half map once and runs each half's transforms on its own thread (at most two of `--j`, own `FourierTransformer`).

- **Random phases:** drawn before the concurrent randomisation, in the stock order (n for half 1, then n for half 2, FFTW element order).
- **Exactness:** every half sees the stock operations on the same values.
- **Opt-out:** `RELION_I78_FSC=0`.
- **Check mode:** `=2` runs the stock code (recording its phases) and then the new path with those phases, and aborts unless the unmasked, masked, randomised-masked and true FSC curves match bitwise.

## Receipts

- **Same-call check** (`runs/INT14/check-r1`, `builds/INT14` @ `8225086f`): every active body identical (24.01–24.04 M phases per body).

  | point | arm | bodies checked | randomize_at |
  |---|---|---:|---|
  | U1 | MK | 3 | 21, 20, 21 |
  | U12 | MC | 1 | 21 |
  | J14 | MC | 3 | 21, 19, 14 |

- **Single-body check** (`runs/I78/trpv5-check-r1`, `runs/I78/queue-r6.sh`): one regular TRPV5-50K iteration from trunk it015, `builds/INT14`, `RELION_I78_FSC=2`. Output was `I78_CHECK ok body=1 randomize_at=32 phases=16768024`, exit 0, 136.8 s.
- **Timing** (`runs/INT14/ab-r1`, same binary, interleaved with the other INT14 opt-outs):

  | point | all on (M) | stock FSC only (MF, `RELION_I78_FSC=0`) | delta |
  |---|---|---|---:|
  | U1 | 68.6, 67.7 | 72.6, 72.0 | −4.2 s |

## FSC-phase breakdown after slice 1

Data: INT15 opt-in I78 timers, `runs/INT15/diag-r1`, ND arm, j2. All figures are wall s summed over the active bodies.

| point (bodies) | phase | follower reconstruct (BPref copy + I49) | follower COM translation | follower stats + MRC write | barrier wait | leader read + 2 FFTs per half | leader getFSC + phase draws | leader randomise + mask + FFT | leader total |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| U1 (3) | 12.65 | 0.78 | 0.94–0.99 | 0.33 | ≤ 0.05 | 3.80 | 1.66 | 4.64 | 10.50 |
| U7 (2) | 8.20 | 0.60 | 0.55–0.58 | 0.20 | ≤ 0.07 | 2.52 | 1.10 | 2.92 | 6.77 |
| U1 at j6 (3) | 12.46 | 0.77 | 1.01 | 0.37 | ≤ 0.04 | 3.76 | 1.69 | 4.38 | 10.25 |

- **Leader dominates:** 3.4–3.5 s per body on two threads; followers wait in the broadcast for all of it.
- **Follower part:** about 0.7 s per body (translation 0.31–0.34 s of it, single-threaded).
- **Phase draws:** about 24 M `rand()` calls per body (both halves), inherently serial.
- **`--j` does not help:** the phase is unchanged at j6 because the leader uses at most two threads.

## Slice 2 (opt/int16, queued)

Commits `3084905d`, `c6ee811b`; all three parts are exact:
- **Deferred barrier:** the per-body barrier/broadcast is deferred, which hides the follower part of bodies 2..n behind the leader (≈ 1.4 s at U1).
- **Threaded translation:** the followers' COM translation is row-threaded.
- **Transform reuse:** phase randomisation starts from the unmasked transform of the first FSC instead of transforming the map again, one forward 288³ FFT less per half and body (≈ 0.5 s per body).

Mode 2 checks the curves and the translation; `RELION_I78_FSC=3` keeps slice 1 only.

## Conclusion

Exact. The serial leader phase is about halved at three active bodies on two threads. The gain scales with active bodies (−1.4 s per body-update). More leader threads would need the phase draws spread across bodies; not attempted.
