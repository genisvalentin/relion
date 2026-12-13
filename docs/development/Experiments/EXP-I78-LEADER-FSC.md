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
performance_verdict: "faster; slice 1 U1 -4.2 s; slice 2 a further U1 -1.9 s (j6 -2.3 s), U7 -1.4 s per update, n=2"
provenance: "measured"
source_shas: ["f8f2a8989b781f5576135f682391ccdebf41ade9", "8225086f42573a96419b066fbb8d98938b68f651", "3084905dbec5515d1a9c2a96e9a0ed2a3c3d396a", "c6ee811b1cb77668d2725058b86c8b6e0284d6ca", "08fa2092ceb044e0ddc887e495b95b4302a5b7c1"]
artifact_paths: ["runs/INT14/build.sh", "runs/INT14/check-r1", "runs/INT14/ab-r1/summary.md", "runs/INT14/ab-r1/summary.json", "runs/I78/queue-r6.sh", "runs/I78/trpv5-check-r1/run.log", "runs/INT15/diag-r1/U1-ND/run.log", "runs/INT15/diag-r1/U7-ND/run.log", "runs/INT15/diag-r1/U1-NDj6/run.log", "runs/INT16/queue-r10.sh", "runs/INT16/check-r1", "runs/INT16/ab-r1/summary.md", "runs/INT16/ab-r1/summary.json", "runs/INT16/diag-r1/U1-OD/run.log", "runs/INT16/diag-r1/U7-OD/run.log"]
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

## Slice 2 (opt/int16)

Commits `3084905d`, `c6ee811b`; all three parts are exact:
- **Deferred barrier:** the per-body barrier/broadcast is deferred, which hides the follower part of bodies 2..n behind the leader (≈ 1.4 s at U1).
- **Threaded translation:** the followers' COM translation is row-threaded.
- **Transform reuse:** phase randomisation starts from the unmasked transform of the first FSC instead of transforming the map again, one forward 288³ FFT less per half and body (≈ 0.5 s per body).

Mode 2 checks the curves and the translation; `RELION_I78_FSC=3` keeps slice 1 only.

Receipts (`builds/INT16` @ `08fa2092`, `runs/INT16/queue-r10.sh`):
- **Same-call check** (`runs/INT16/check-r1`, OK arm): curves bitwise identical for every active body and the threaded translation identical to `selfTranslate`: 3 curve + 6 translation `ok` lines at U1 and J14, 2 + 4 at U7.
- **Timing** (`runs/INT16/ab-r1`, same binary, interleaved, update wall):

  | point | all on (O) | slice 1 only (O3) | delta |
  |---|---|---|---:|
  | U1, j2 | 64.8, 64.7 | 66.5, 66.9 | −1.9 s (−2.8%) |
  | U7, j2 | 39.6, 39.3 | 40.8, 40.8 | −1.4 s (−3.4%) |
  | U1, j6 | 57.3, 57.2 | 59.4, 59.5 | −2.3 s (−3.9%) |

- **Breakdown after slice 2** (`runs/INT16/diag-r1`, OD arm, j2, wall s summed over the active bodies):

  | point (bodies) | phase | follower reconstruct | follower COM translation | follower stats + write | followers waiting for the leader | leader read + FFTs | leader getFSC + phase draws | leader randomise + mask + FFT | leader total |
  |---|---:|---:|---:|---:|---:|---:|---:|---:|---:|
  | U1 (3) | 9.80 | 0.61 | 0.61 | 0.37 | 8.17 | 3.74 | 1.53 | 3.61 | 9.25 |
  | U7 (2) | 7.26 | 0.52 | 0.45 | 0.24 | 6.03 | 2.57 | 1.14 | 2.64 | 6.63 |

## Conclusion

Exact. Slices 1 and 2 together cut the U1 phase from about 16.5 s (v12: the INT14 phase of 12.3 s plus the 4.2 s slice-1 saving) to 9.8 s. The leader is now the whole critical path, 3.1–3.3 s per body on two threads, while the followers wait; the next step is leader concurrency across bodies (slice 3 in [[I78]]).
