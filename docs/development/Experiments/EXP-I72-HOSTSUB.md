---
type: "experiment"
id: "EXP-I72-HOSTSUB"
title: "I72-H1: host masked subtraction with reused FFTW plans and cached soft-mask tables"
issues: ["[[I72]]"]
kind: "comparison"
test_layer: "L2"
fixture_id: "FIX-RIB-MB6K"
policy_id: null
execution_state: "complete"
quality_verdict: "not-scored; masked other-body sums bitwise identical (INT15 and INT16 checks)"
performance_verdict: "faster; fixed build U1 -0.7 s (-1.1%), U7 -0.6 s (-1.5%) per update, n=2"
provenance: "measured"
source_shas: ["153b5ce5abf243449102c5fcdeb920ae816efb41", "759c8aad2bc42bbb73944797c5eac161a1783e65", "5c23286f421f61c1abb415bdf2e3fb4a97b25710"]
artifact_paths: ["runs/I72/probe/fftpair_split.cpp", "runs/INT15/build.sh", "runs/INT15/queue-r5.sh", "runs/INT15/check-r1", "runs/INT15/ab-r1/summary.md", "runs/INT15/ab-r1/summary.json", "runs/INT16/queue-r11.sh", "runs/INT16/check72-r1", "runs/INT16/ab72-r1/summary.md", "runs/INT16/ab72-r1/summary.json", "runs/INT16/diag-r1/U1-OD/run.log", "runs/INT16/diag-r1/U1-ODH/run.log", "runs/INT16/diag-r1/U7-OD/run.log", "runs/INT16/diag-r1/U7-ODH/run.log"]
---

# I72-H1: host masked subtraction

## Change

`wp/I72-host-sub` in `getFourierTransformsAndCtfs` changes the masked other-body sum (inverse FFT → soft mask → forward FFT):
- **Scratch array:** the steps run on a per-worker scratch array instead of the particle's image array, so FFTW plans are reused.
- **Soft mask:** the per-pixel soft-mask geometry (radius test, raised cosine) is cached, using the stock expressions and visit order.
- **Opt-out:** `RELION_I72_HOSTSUB=0` runs the stock code.
- **Check mode:** `=2` runs both and aborts unless the masked sum is bitwise identical.

Probe (`runs/I72/probe/fftpair_split.cpp`, 288 px, plans reused): the stock pair costs copy/centre/window 0.056 ms, iFFT 0.644 ms, soft mask 0.716 ms, FFT 0.727 ms and window/centre 0.026 ms per call.

## First build: opt/int15 @ 759c8aad (I72 @ 153b5ce5)

- **Same-call check** (`runs/INT15/check-r1`, NK arm): bitwise identical on every call at U1 and J14, ≥ 8,192 calls per follower each.
- **Timing** (`runs/INT15/ab-r1`, same binary, interleaved, update wall):

  | point | H1 on (N) | H1 off (NH) | delta |
  |---|---|---|---:|
  | U1 | 67.7, 68.4 | 68.2, 67.7 | +0.1 s |
  | U7 | 42.4, 42.5 | 42.0, 42.3 | +0.3 s |

- **Cause of the null result:** the multi-body mask radius depends on the target body, `(max_radius_mask_bodies[ibody] + offset_range) / pixel` (`acc_ml_optimiser_impl.h:874`). Each worker alternates bodies from call to call, so the single-entry table was rebuilt on almost every call, at stock-like cost.

## Fixed build: opt/int16 (I72 @ 5c23286f)

The fix keeps one table per (shape, origin, radius, width), up to 16 per worker (`builds/INT16` @ `08fa2092`, `runs/INT16/queue-r11.sh`).

- **Same-call check** (`runs/INT16/check72-r1`, OK72 arm): bitwise identical on every call; the last `ok` lines are at 8,192 calls (U1) and 4,096 calls (U7) per worker.
- **Timing** (`runs/INT16/ab72-r1`, same binary, interleaved O, OH, OH, O, update wall):

  | point | H1 on (O) | H1 off (OH) | delta |
  |---|---|---|---:|
  | U1 | 65.2, 66.0 | 66.1, 66.6 | −0.7 s (−1.1%) |
  | U7 | 41.0, 41.2 | 41.7, 41.8 | −0.6 s (−1.5%) |

- **Stage timers** (`runs/INT16/diag-r1`, OD vs ODH, nested worker s per follower): `ft: rest` 20.6/20.5 vs 24.4/24.0 at U1 (−3.8 s), 28.4/28.9 vs 29.4/29.3 at U7 (−0.6 to −1.0 s). At U1 the masked FFT pair dominates the subtraction; at U7 the other-body projection does, which H1 does not touch.

## Conclusion

Exact and kept. The wall gain is smaller than the worker-time gain at U1 because the workers then queue behind back-projection ([[EXP-INT14-MB]] traces). The other-body projection, the U7 cost, is left to the CUDA producer of [[I72]].
