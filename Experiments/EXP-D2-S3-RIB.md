---
type: "experiment"
id: "EXP-D2-S3-RIB"
title: "D2 slice 3 transfer to FIX-RIB-30K (independent): quality fail; default reverted"
issues: ["[[D2]]"]
kind: "comparison"
test_layer: "L3"
fixture_id: "FIX-RIB-30K"
policy_id: "POL-GATES"
execution_state: "planned"
quality_verdict: "fail"
performance_verdict: "gain"
provenance: "measured"
source_shas: ["58cb931ffd65171c465f0337375011986f8a7b62", "4e887dad5ff687026b694d3d907019fd2d065739"]
harness_shas: []
artifact_paths: ["runs/D2/s3-rib-1", "runs/INT3/verify-default-1", "runs/INT3/build"]
---

# D2 slice 3 transfer to FIX-RIB-30K (independent): quality fail; default reverted

**Issues:** [[D2]]

## Plan (predeclared before any run)

As predeclared in [[D2]] "Slice 3 transfer to [[FIX-RIB-30K]]": one justified full run of the head default (`builds/D2`, merged `58cb931f` source), fixture `fixtures/RIB30K.sh`, postprocessing `tools/postproc_rib30k.sh`, gate vs `runs/EMPIAR-10028/baseline-30k-r1`. On failure, keep default-on only if the loss is attributable *and* fixable; otherwise default off.

## Run receipts

`runs/D2/s3-rib-1/default` (run log with gate decisions, inventory, `run/pp`); verification `runs/INT3/verify-default-1/default` on `builds/INT3` @ `4e887dad`.

## Comparison and conclusion

**Reading.**
- **The gate fired where predicted from the logged trajectory:** order 2 ends after it08 instead of it14, order 3 after 3 updates. 28 → 20 updates; wall 1407 s against a native ≈2600–2800 s on older builds (about −45%, not a matched-build figure).
- **Quality fails, attributably.**
  - Final 0.5 crossing **+0.22 Å** (5.03 vs 4.81), mean FSC **−0.024**, 0.143 crossing +0.035 Å. The native spread is ≤ 0.009 Å and 0.0006.
  - The trajectories are identical to the native reference through it08 (gold-standard 0.5: 13.84 / 13.99 Å), so the older-build reference is valid and the gate is the sole cause.
  - The native run gains slowly but really over it09–13 at order 2 (13.0 → 12.4 Å). The gate skips these updates and the loss is never recovered: the final unmasked gold-standard 0.5 is 7.63 vs 7.51 Å.
- **Why the gate misfires:** at it08 the 0.5 crossing dips by 3.4% below its best on a trend that is still rising by about 1% per update, and the pose change is falling slowly (−4.5%). "No gain vs best over one update" is a single-update noise test, and a slow creep looks flat to it.
  - Beta-gal and HA did not show this pattern: their order-2 signal saturates.
  - A two-consecutive-flat-updates variant would still advance after it11 here and skip the it12–13 gains, so the loss is **not clearly fixable** within this rule.
- **Decision (predeclared rule):** gate **default OFF** in `opt/int3` (`4e887dad`); `RELION_D2_SIGNAL_GATE=1` opts in. Verified on beta-gal: no gate decisions, the native schedule (20 updates), and quality identical to the head reference (|Δ| ≤ 0.001 Å).
- **Lesson for D0/D2:** a schedule shortcut tuned on two fixtures whose global phases saturate must be checked on a dataset with a slowly creeping global phase. The ribosome is such a case, with the largest potential (64% of wall global) and the largest risk.

Pending.

<!-- relopt:begin runs -->
| Run | Updates | Orders | Wall (s) | masked 0.143 (Å) | masked 0.5 (Å) | mean FSC 60–120 | Δ0.143 | Δ0.5 | Δmean | 0.10 Å | strict |
|---|---|---|---|---|---|---|---|---|---|---|---|
| native baseline-30k-r1 (reference; older build) | 28 | 2222222222222233334445566777 | ≈2600 | 3.780 | 4.812 | 0.5564 | — | — | — | — | — |
| native Q6 off / on (older builds; spread) | 28 | same | 2817 / 2823 | 3.784 / 3.775 | 4.817 / 4.810 | 0.5558 / 0.5563 | | | | | |
| head, slice 3 default-on | 20 | 22222222333445566777 | 1406.9 | 3.815 | 5.031 | 0.5326 | +0.0351 | +0.2195 | -0.0237 | FAIL | FAIL |
| head, gate OFF verification on BG (`runs/INT3/verify-default-1`, `4e887dad`) vs BG reference | 20 | 22222222334455566777 | 168.7 | 3.010 | 3.494 | 0.4970 | −0.0007 | −0.0001 | −0.0002 | PASS | PASS |
<!-- relopt:end runs -->

