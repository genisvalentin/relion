# D4 step 1 — BG L3 posterior-mode trace (bg-trace-1)

- Source: wp/D4-trace @ 060adcb36396321f9f408d7c0db2f38c947d0489 (opt/int3 54e2dc7c + trace instrumentation); build builds/D4
  (source.sha, executables.sha256 there). Analysis: tests/d4_modes.py @ 7e8431547906031b9531f9b9b52f41cbad6b45e3.
- Arm env: RELION_D4_TRACE=/opt/relion-opt-tools/testbed/runs/D4/bg-trace-1/trace/d4, RELION_A2_BATCH=0 (unbatched coarse path, so every particle has a per-particle
  pass-1 timer; the A2 stage-C hook exists, path=1, but cannot time pass 1). Untimed run (trace adds a D2H copy + sync).
- Runner: HARNESS tests/d0_fork.sh, reference runs/INT3/verify-default-1/default/run.
- Quality line: | trace | 20 | 22222222334455566777 | 167.4 | 3.010 | 3.494 | 0.4971 | +0.0000 | +0.0001 | +0.0001 | PASS | PASS |
  (updates, schedule, wall s, masked 0.143 / 0.5 crossings, mean FSC 60-120, deltas vs reference, relaxed / strict gate)
- Smoke (runs/D4/smoke, G3 serial one-iteration, A2_BATCH=0): trace-on vs trace-off run_it001_data.star differ only in
  NormCorrection=6, LogLikeliContribution=320, MaxValueProbDistribution=297 (head-vs-head off/off2: 3/296/263);
  A2_BATCH=8 trace-on vs off: 5/329/288. Trace final pose = data.star pose for 1000/1000 (max 7.5e-5 deg).
- Trace: trace/d4/d4_it001..010_rank0{1,2}.csv (global updates it01-it10; format documented in src/d4_trace.cpp).
  image_name is '?' in MPI followers -> join on part_id (= data.star row), validated: pose/nsig/half match 1.0000 all iters.
- Results: analysis.md / analysis.json. Maps: only final maps + run/pp kept.
