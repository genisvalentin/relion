---
type: "experiment"
id: "EXP-I47"
title: "Active-grid CTF cache retention on the frozen ribosome"
issues: ["[[I47]]", "[[Q6]]"]
kind: "comparison"
test_layer: "L3"
fixture_id: "FIX-RIB-30K"
policy_id: "POL-GATES"
execution_state: "complete"
quality_verdict: "pass"
performance_verdict: "not-run"
provenance: "measured"
source_shas: ["58902ae262deeee4f238ee797ac2a7511f3c44df"]
harness_shas: ["b76f33d3"]
artifact_paths: ["runs/I47/build", "runs/I47/smoke-1", "runs/I47/engage-1"]
---

# Active-grid CTF cache retention on the frozen ribosome

**Issue:** [[I47]] · parent [[Q6]]

## Plan

- **One variable:** `RELION_CTF_CACHE_RETENTION` = `all` (control, original Q6 policy) vs `active` (candidate), same executable, both with `RELION_CTF_CACHE=1`.
- **Source:** `wp/I47-active-grid` @ `58902ae2` (parent `5504fac1` → `390fb6c6`). Harness `tests/i47_smoke.sh`, `tests/i47_ribosome.{sh,py}` @ `b76f33d3` (no `src/` change vs `58902ae2`; checked at launch).
- **Executable:** `builds/I47/bin/relion_refine_mpi` sha256 `990470e3…5793` (Benchmarking, CUDA 13.2, native sm_89; receipts `runs/I47/build/`).
- **Fixture / layout:** [[FIX-RIB-30K]] argv and postprocessing from `runs/Q6-ctf-transfer/plan.json`; only binary, `--o`, TMPDIR and retention env change. n3/j4, pad 1, no MPS.
- **Gates in order:** host unit tests → native build → L2-SMOKE → untimed engagement (grid stats) → one timed screen pair with FSC gates → (if passed) predeclared margin and ≥3 alternating pairs. Stop on the first failure.
- **Primary metrics:** engagement = hits in iterations ≥5 on both followers with zero cap bypasses; performance = summed printed E-step timer and launcher wall, paired.

## Run receipts

- **Host unit tests** (`tests/acc_ctf_cache.cpp` @ `58902ae2`, GCC 14, `-Wall -Wextra -Werror`, plus ASan/UBSan): pass in both modes. ThreadSanitizer cannot run in this container (`unexpected memory mapping`, also for a trivial program); retirement runs only between expectations with workers joined, which the unit tests do not race.
- **Native build:** `runs/I47/build/{build.log,build.exit=0,native.pass,cubins-*.txt,executables.sha256}`.
- **L2-SMOKE** (`runs/I47/smoke-1`, harness `b76f33d3`; sub200 beta-gal, n3/j4, `--iter 3`, pad 1, `--ctf`): **pass** (`smoke.pass`). Both followers mapped to CUDA. Three working grids (26×50, 28×54, 39×76 half-transform), so every boundary retired a grid. Recompute-every-hit diagnostics: `all` 456 hits / 0 mismatches, 0 retired; `active` 457 hits / **0 mismatches**, 95 keys (1.71 MB) retired, 249,600 B retained at exit vs 1,108,992 B for `all`. 600 eligible calls in both modes; no cap, allocation or size bypasses. Grid-stats mode: one `retired` row per expectation on both ranks; retained keys after retirement = 24 (one grid). Cache-off vs active (no diagnostics), `run_it003_data.star`: poses and shifts identical for 200/200, Δpmax max 5.7e-5, Δloglik max 3.6e-4 — within the pad-1 contract.

- **Engagement** (`runs/I47/engage-1`, untimed grid-stats run, `active`, [[FIX-RIB-30K]] argv, exit 0, 29 expectations, converged): **gate FAIL** (`engagement.json`). Per follower: hits 359,112/438,828 (81.8%) and 352,397/431,172 vs 49,458/438,828 (11.3%) for the original policy in [[EXP-Q6-GRID]]; key-cap bypasses 0 (was 388,345); every iteration ≥5 has hits; retained keys ≤ 616 (two grids) before retirement. **But** byte-cap bypasses = 73,578 and 72,640 (16.8%), against the predeclared gate of zero. They occur where the working grid changes at high resolution (iterations 13, 15–17, 20, 21, 23, 25, 27, 29): one grid of 308 keys is 47–67 MB, so the outgoing grid still holds the 64 MiB budget during the transition expectation, and by iteration 29 a single grid alone nearly fills it (737 hits, 14,380 bypasses).
- **Quality** (same run vs pinned reference `baseline-30k-r1`): matched grid, Δ masked 0.143 = −0.004 Å, Δ 0.5 = +0.004 Å, mean FSC[60:120] −0.002; 0.10 Å PASS, strict PASS.
- **Timing:** not run. The engagement failure stopped the chain before `screen-1`, as predeclared. The run's summed printed E-step (2,446 s) is from a grid-stats diagnostic run and is not a timing result.

## Comparison and conclusion

Active-grid retention removes the key-cap failure diagnosed in [[EXP-Q6-GRID]] (hits 11% → 82%) at unchanged quality, but under unchanged caps the 64 MiB byte budget still bypasses about one in six eligible calls on the late ribosome grids. The predeclared engagement gate (zero cap bypasses) fails, so I47 stops here with no timing or default claim. Two separate, not yet authorized follow-ups: retire stale-generation entries under cap pressure (removes transition bypasses only), and raising the byte cap (a resource/default-policy decision). Neither is implied by this result.
