---
type: "experiment"
id: "EXP-I21"
title: "Integrated K1 coarse capture and same-call replay"
issues: ["[[I21]]", "[[I23]]"]
kind: "qualification"
test_layer: "L2"
fixture_id: "FIX-BG-L2"
policy_id: "POL-GATES"
execution_state: "complete"
quality_verdict: "pass"
performance_verdict: "not-applicable"
provenance: "measured"
source_shas: ["1bde6eea8d089baefe018f79698c6802af3fba67", "380fd4c356476dd80f0edbaa18ac2d1b1762d83d"]
harness_shas: ["380fd4c356476dd80f0edbaa18ac2d1b1762d83d"]
artifact_paths: ["runs/I21/build", "runs/I21/qualify-1"]
---

# Integrated K1 coarse capture and same-call replay

**Issues:** [[I21]] · consumer [[I23]]

## Plan

- **Source:** `wp/I21-capture` from the integrated K1 control `ac37b9d8`. Captures were made with `1bde6eea`; replay and scoring use `380fd4c3`, whose `src/` is identical to `1bde6eea` (`git diff 1bde6eea 380fd4c3 -- src` is empty; only `tests/` changed).
- **Capture boundary:** `runDiff2KernelCoarse`, K1 tiled branch (`!do_CC`, 3D reference, 2D data, scratch present, `RELION_D2C_IMPL=1`). Scope: one image, one body, one active class. Recorded per call: inputs, pre-launch seeded `diff2s`, `iorientclasses`, same-call golden, resolved `cfg`/`ksplit`/`cps`/grid, and a projector model stored once per content hash. Format and contract: `tests/I21-capture.md`.
- **Replay:** `tests/i21_replay.cu` calls the worktree's `d2c_tiled::run` (actual prep and v3 kernels) with the captured impl/cfg/ksplit and textures built with AccProjector's descriptors. 3 repeats per capture.
- **Fixtures:** `fixtures/regimes/G3.sh` (serial j4) and `L5.sh` (MPI n3/j4), sub200, pad 1. Arms: capture off, capture on (MAX 8 per rank), capture off again.

## Run receipts

- **Build:** `runs/I21/build` (native sm_89 for `relion_refine`, `relion_refine_mpi`, `i21_replay`; host format test passes, plus ASan/UBSan locally).
- **Capture neutrality:** capture-on vs off and off vs off2 give identical poses and shifts for 200/200 particles in both regimes (`*-vs-*.txt`).
- **Accounting:** G3 rank 0: 8 captured, 192 over the call cap. L5: 8 per follower, 112/72 over the cap. All exclusion and error counters 0; capture bytes 66 MB (G3) and 38 MB per follower (L5).
- **Replay (`receipt.json`, 24/24 PASS):**
  - G3: O=36,864, T=21, P=1,860, cfg 50, ksplit 1. Bitwise identical in 8/8.
  - L5: O 40–52, T=21, P=13,612, cfg 50, ksplit up to 95. Bitwise for 26–41% of values; max rel 4.5e-7, worst error 0.157× the reassociation bound. Argmin identical in every repeat and launch geometry identical in all 16.
- **Contract revision:** the first contract (1e-5 relative on score-minus-minimum, floored at 1) failed L5 call 0 at 6.4e-5. The kernel's own repeat-vs-repeat difference was 4.1e-5, so that limit was tighter than split-K `atomicAdd` reproducibility. It was replaced by the reassociation bound `|Δ| ≤ ksplit·2⁻²⁴·|value|` before rescoring all captures. Both receipts are kept (`qualify-1.log`, `qualify-1.rescore.log`).

## Comparison and conclusion

The integrated K1 coarse call can be captured without changing results and replayed offline through the production entry point. Replay matches the same-call golden bitwise when there is no split-K, and otherwise within FP32 reassociation with an identical argmin. This is the replay recipe [[I23]] needs. **Coverage limit:** only config 50 (T=21), single class, pad 1, CTF on. Config 57 (T ≤ 9), `RELION_D2C_IMPL=2`, multi-class and near-tie cases were not exercised and must not be inferred.
