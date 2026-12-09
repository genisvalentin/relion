---
type: "experiment"
id: "EXP-I86-SIGORIENT"
title: "I86-S1: compacting fine orientations without a significant weight before wavg and back-projection"
issues: ["[[I86]]"]
kind: "comparison"
test_layer: "L2"
fixture_id: "FIX-RIB-MB6K"
policy_id: null
execution_state: "complete"
quality_verdict: "not-scored; per-(orientation, pixel) sums unchanged by construction"
performance_verdict: "neutral; U1 -0.2 s, U7 -0.3 s, J14 +1.8 s per update (within spread); rejected"
provenance: "measured"
source_shas: ["e3e4e9e5591a08733a57f69df1bfe074728b302e", "08fa2092ceb044e0ddc887e495b95b4302a5b7c1"]
artifact_paths: ["runs/I86/build.sh", "runs/I86/queue-r1.sh", "runs/I86/queue-r1.out", "runs/I86/screen-r1/summary.md", "runs/I86/screen-r1/summary.json", "runs/I86/screen-r1/J14-QS/run.log", "runs/I86/screen-r1/U1-QS/run.log", "runs/I86/screen-r1/U7-QS/run.log"]
---

# I86-S1: significant-orientation compaction

## Change

`wp/I86-sig-orient` @ `e3e4e9e5` (on `opt/int16`, build `builds/I86`). Before the copies to the device, storeWeightedSums now keeps only the fine orientations that have at least one weight ≥ `op.significant_weight`, and launches `wavg_tiled` and BP8 over that list (design in [[I86]]).
- **Opt-out:** `RELION_I86_COMPACT=0`.
- **Counters:** `RELION_I86_STATS=1` prints the fine and significant orientation counts per body.

## Counters (QS arm, v2 replay checkpoints, per follower)

| point | body | fine orientations | significant | share |
|---|---|---:|---:|---:|
| U1 | LSU | 60,080 | 24,635 | 41.0% |
| U1 | SSU body | 195,488 | 117,054 | 59.9% |
| U1 | SSU head | 1,515,240 | 1,334,343 | 88.1% |
| U7 | LSU | 29,544 | 4,744 | 16.1% |
| U7 | SSU body | 59,096 | 24,681 | 41.8% |
| J14 | LSU | 116,968 | 76,221 | 65.2% |
| J14 | SSU body | 1,069,888 | 895,212 | 83.7% |
| J14 | SSU head | 3,994,416 | 3,892,393 | 97.4% |

The second follower agrees within 1.5%. The head body carries most of the work, and nearly all of its fine orientations hold a significant pair: 1,331 per particle at J14.

## Timing (`runs/I86/screen-r1`, same binary, update wall s)

| point | on (Q) | off (Q0) | delta |
|---|---|---|---:|
| U1 | 62.6, 62.6 | 62.9, 62.6 | −0.2 s |
| U7 | 34.8, 35.3 | 34.7, 35.9 | −0.3 s |
| J14 | 571.9 | 570.1 | +1.8 s |

The counter arm ran first at each point and was 1–2.5% faster than both timed arms. That is a sequence effect; Q and Q0 were interleaved.

## Conclusion

Neutral, so the slice is rejected and stays off the integration branch. The branch is kept for its counters. What it skips is already cheap: those blocks return early, and BP8 only scans their weights. In the joined pass almost all of the work is on significant orientations, so any saving must come from cheaper work per significant (orientation, pixel, translation) in wavg, BP8 and fine diff2. The ncu profile of those kernels at J14 is next.
