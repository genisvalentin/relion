---
type: "experiment"
id: "EXP-I97-SHIFT-REPLAY"
title: "Ordered GPU shift lists in BP8 and tiled weighted averaging"
issues: ["[[I97]]"]
kind: "diagnostic"
test_layer: null
fixture_id: "FIX-RIB-MB6K"
policy_id: "POL-GATES"
execution_state: "complete"
quality_verdict: "Standalone GPU list checks and replay parity passed; no MPI candidate or final-map gate"
performance_verdict: "Dense-to-CSR replay is slower on Ada; no production promotion or Pascal speed claim"
provenance: "Committed v16 capture and same-binary CUDA-event kernel replay with explicit producer cost"
source_shas: ["8f018c20d92e7fe0c6af5e0f30de6bcd22a021cc", "3b040aa2c3509e9fea886fd37267e1ff54c1e0fc", "af12b70fc6f81f84b509103596c2b2e16ffc2519", "fb12febb29004e24b8ab662a207267609a5f062f"]
artifact_paths: ["runs/I97/summary.json", "runs/I97/j12-capture/run.log", "runs/I97/capture.py", "runs/I97/replay-v2.sh", "runs/I97/j12-v3-inline-bound.log", "runs/I97/j12-v3-table-loose.log", "runs/I97/v3-edge-memcheck.log", "runs/I97/production-tu.log", "runs/I97/capture_manifest.json"]
---

# I97: build significant-shift rows once, share across pixel tiles

## Implemented and verified

`wp/I97-shift-replay` at `fb12febb` has an ordered device CSR producer (count with the stock `>=` cutoff, exclusive integer scan, store shift ID and normalized weight) and explicit CSR specializations in the actual BP8 and ordinary tiled wavg kernels. BP8 retains its round boundaries, per-pixel arithmetic and 512-pair bound. Both consumers share one list but still use different Fourier images. The guarded versions are exercised by the standalone harness, not selected by RELION's production dispatcher. `tests/i97-shifts.cu`, `tests/i97-replay.cu` and `tests/i97-replay-edge.py` are committed. The worst-case pair arena is `8 × O × T` bytes, in addition to two `O+1` integer arrays and CUB workspace; this is a disclosure, not a plan to allocate that alongside the full sort in release code.

- Native Ada `sm_89` (RTX 2000 Ada, CUDA 13.2.86): 21 bitwise row/weight test cases. Included cutoff ties and adjacent floats, absent/sentinel and empty rows, signed zero, NaN, warp/CTA tails, and T=512. Replay additionally exercised full 128-orientation rounds at T=1, full 512-pair rounds and both CTF branches. Five Compute Sanitizer memcheck receipts have zero errors. Largest relative RMS across the recorded dense/list replays was 2.65e-7 for BP8 and 1.80e-7 for wavg (atomic sums, not bitwise expected; compare with fresh dense-dense reference per channel). Exactness only applies to list contents; these are not final-map comparisons.
- Built the final standalone replay with CUDA 12.9.86 and verified native `sm_60` cubins. The real `cuda_ml_optimiser.cu` translation unit compiled in the v16-derived `sm_89` CMake build, and the stock CUDA profile matrix passed. This was not a new linked release. No runtime Pascal experiment, and no use of the pending I96 cluster results.

## Measurement on the captured joined pass

Clean v16 `8f018c20` completed J12 (FIX-RIB-MB6K, 288/288, joined iteration 12, n3/j2 on one Ada GPU). Rank 1 captured 24 real BP inputs, T=36, O=32–1,368, P=41,760, 58–38,515 significant pairs. The masked wavg image and projector reference were deterministic stand-ins: the BP dump does not contain those two inputs. Wavg uses the actual kernel and the captured weights/eulers/geometry. The `table` screen is ordinary tiled wavg plus BP8 table, **not** the default grouped wavg/column combination. No comparison of E-step seconds, MPI throughput, grouped wavg, or masked FSC follows from this test.

Final control restores the one-argument launch-bound equivalent (`MIN_BLOCKS=0` omits the min-blocks directive; `=1` changed the dense control in the exploratory round). All final replay arms use equal launch geometry per call. Times below are the sums of 24 per-call medians (11 repetitions) of wavg → BP8. Candidate includes the list build; both already have dense device input. Tables, when used, are built once outside the timer for both arms.

| BP8/wavg sampling | CSR BP8 bound | Dense (ms) | Build + reuse (ms) | Delta |
|---|---|---:|---:|---:|
| Inline | Uncapped | 461.695 | 493.864 | +6.97% |
| Inline | Four blocks/SM target | 470.161 | 477.776 | +1.62% |
| Table | Uncapped | 398.794 | 415.811 | +4.27% |
| Table | Four blocks/SM target | 439.439 | 464.977 | +5.81% |

The contributor list alone cost 0.31–0.39 ms across the 24 calls. Some isolated BP8 timings improved, but the directly measured combined path did not. An earlier apparent inline win (−2.05%) with an explicitly altered dense launch bound did not survive restoring the v16 bound. The 11-call archive screen was also slower with the initial prototype. No default or release change.

## Decision

Do not add a CSR conversion *after* materializing dense weights just to avoid the consumer compaction. The untested end-to-end opportunity is to avoid materializing and transferring those weights in the first place. Both v16 fine-job builders emit unique rows ordered by orientation and translation (`acc_helper_functions_impl.h:57–72,135–176`); those indices are already uploaded (`acc_ml_optimiser_impl.h:2659–2660`). Next isolate removing the full fine-weight D2H/fence with a device dense mapping control or build rows directly from those device indices. Preserve cutoff/readback, class and body boundaries and I86 admission/fallback; avoid replacing the removed copy with a new per-image synchronization. Only revisit a compact consumer as part of the direct handoff if MPI measurements justify it.
