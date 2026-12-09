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
artifact_paths: ["runs/INT14/build.sh", "runs/INT14/check-r1", "runs/INT14/ab-r1/summary.md", "runs/INT14/ab-r1/summary.json", "runs/I78/queue-r6.sh", "runs/I78/trpv5-check-r1/run.log"]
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

## Conclusion

Exact. The serial leader phase is about halved at three active bodies on two threads. The gain scales with active bodies (−1.4 s per body-update). More leader threads would need the phase draws spread across bodies; not attempted.
