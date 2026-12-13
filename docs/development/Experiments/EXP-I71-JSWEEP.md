---
type: "experiment"
id: "EXP-I71-JSWEEP"
title: "I71: --j sweep for multi-body on opt/int14 with matched all-off controls"
issues: ["[[I71]]"]
kind: "comparison"
test_layer: "L2"
fixture_id: "FIX-RIB-MB6K"
policy_id: null
execution_state: "complete"
quality_verdict: "not-scored; layout change only"
performance_verdict: "guidance only; INT14 j4/j6/j8 -8.5/-11.5/-12.9% at U1, j4 -1.6% at J14; no code credit (all-off control scales better)"
provenance: "measured"
source_shas: ["8225086f42573a96419b066fbb8d98938b68f651"]
artifact_paths: ["runs/I71/queue-r4.sh", "runs/I71/jsweep-r1/summary.md", "runs/I71/jsweep-r1/summary.json"]
---

# I71: `--j` sweep for multi-body

## Setup

- **Build and layout:** `builds/INT14` @ `8225086f`, n3 (leader + two followers), one GPU, no MPS, default splits.
- **Arms:**
  - **M:** all INT14 changes on.
  - **M0:** all off (≈ v12 with H10 turns: `RELION_I66_BODYPRIOR=0`, `RELION_H10_TURNS=2`, `RELION_I78_FSC=0`, `RELION_I67_REFPREP=0`).
- **Order:** interleaved n = 2 per arm.
- **Measure:** update wall from the run's own STARs, on AC power. All runs were valid with no I49 fallback.

## U1 (three active bodies)

| `--j` | M update s | M vs M j2 | M0 update s | M0 vs M0 j2 | M vs M0 |
|---:|---|---:|---|---:|---:|
| 2 | 67.1, 67.1 | — | 88.4, 88.4 | — | −24.1% |
| 4 | 61.7, 61.2 | −8.5% | 72.9, 72.2 | −17.9% | −15.4% |
| 6 | 59.3, 59.5 | −11.5% | | | |
| 8 | 58.4, 58.5 | −12.9% | | | |

- **Memory:** follower host VmHWM at most 4.7 GiB for all-on and 3.7 GiB for all-off at every `--j`. Device use was 5.9 GiB and the cgroup peak at most 16.6 of 24 GiB.

## J14 (joined pass, three bodies)

| `--j` | M update s | M vs M j2 |
|---:|---|---:|
| 2 | 671.0, 671.5 | — |
| 4 | 660.2, 661.2 | −1.6% |

- **Memory at J14:** follower host VmHWM was 6.1 GiB at j2 and j4. The cgroup peak was 19.2–19.7 of 24 GiB, so j6/j8 at J14 need a memory check before use. Device use was 6.1 GiB.

## Reading

- **No code credit for higher `--j`.** The all-off build scales better (−17.9% at j4) than INT14 (−8.5%) because INT14 removed host work that `--j` would otherwise parallelise.
- **Diminishing returns.** INT14 still gains 8.5–12.9% at U1 from j4–j8, and the gain flattens beyond j6. The serial leader FSC phase and set-up (≈ 16 s at j2, [[EXP-INT14-MB]]) do not scale with `--j`.
- **J14 is GPU-limited:** it gains 1.6% at j4.
- **Coarse K-split not screened.** On INT14, coarse squared differences take 1.2% (U1), 3.7% (U7) and 0.6% (J14) of per-particle worker time ([[EXP-INT14-MB]]), so a split default cannot give a measurable gain.
