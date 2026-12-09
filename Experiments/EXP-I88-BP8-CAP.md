---
type: "experiment"
id: "EXP-I88-BP8-CAP"
title: "BP8 pair-buffer overflow on synthetic calls with more than 512 significant translations per orientation"
issues: ["[[I88]]"]
kind: "diagnostic"
test_layer: "L1"
fixture_id: null
policy_id: null
execution_state: "complete"
quality_verdict: "fail: illegal memory access when one orientation has > 512 significant pairs"
performance_verdict: "not applicable"
provenance: "measured"
source_shas: ["5897ed9d0039444a38ad37890d32153539950e64"]
artifact_paths: ["runs/I64/bp8cap/gen.py", "runs/I64/bp8cap/run.sh", "runs/I64/bp8cap/run.out", "runs/I64/bp8cap/receipt.txt", "runs/I64/bp8cap/sanitizer.out"]
---

# BP8 pair-capacity probe

## Setup

`tests/bp8_accum.cu` was built from the V11-Ada source (`5897ed9d`, sm_89). `BP.cuh` is byte-identical on `opt/int16`, `release/relion-opt-v12` and `release/relion-opt-v13`.

`runs/I64/bp8cap/gen.py` writes synthetic calls in the `RELION_BP8_DUMP` format:
- **Geometry:** box 64, padding 2, r_max 31.
- **Inputs:** random image, CTF and Minvsigma2; random rotations.
- **Weights:** significant weights in [1, 2]; the threshold is 0.5.

Each case is replayed alone through the BB7 tiled kernel (twice), BP8 and a double-precision host reference, with one and two orientation ranges.

| case | translations T | orientations | significant per orientation | result |
|---|---:|---:|---:|---|
| A | 400 | 4 | 400 | BP8 vs BB7 6.6e-8 (real), within the BB7 repeat floor |
| B | 600 | 4 | 500 | BP8 vs BB7 1.2e-8; both 8e-7 from the double reference |
| C | 600 | 4 | 600 | `an illegal memory access was encountered` |
| D | 1200 | 2 | 1200 | `an illegal memory access was encountered` |

Case A's 1e-3 to 3e-2 distance from the double reference is identical for BB7 and BP8, so it is a property of that synthetic geometry in the harness, not a kernel difference.

## Finding

`cuda_kernel_backproject3D_bp8` stages the significant (orientation, translation) pairs of a round in shared arrays of `BP8_CAP_PAIRS = 512` entries. The round size is `max(1, 512 / translation_num)` orientations (`BP.cuh:1203–1205`), and the compaction writes `s_pw/s_ptx/s_pty/s_po[pos]` without a bound. Once `translation_num > 512`, a round holds one orientation, and with more than 512 significant translations the stores run past the arrays. B (≤ 512 significant) is correct; C and D fault.

The host dispatch admits BP8 up to `ACC_TILED_MAX_TRANSLATIONS = 4000` (`acc_helper_functions_impl.h:1002–1015`). The defect is present on every BP8 line (v11, v12, v13, `opt/int16`), on Volta and newer; Pascal keeps the scalar tiled kernel. compute-sanitizer memcheck (`runs/I86/queue-s2.sh`, `runs/I64/bp8cap/sanitizer.out`) confirms the attribution:
- **Case B:** 0 errors.
- **Case C:** 1,482 errors, all in `cuda_kernel_backproject3D_bp8`, beginning with out-of-bounds 8-byte `__shared__` reads (thread 96 of block 0).

The overflowing stores themselves land inside the block's shared allocation (the arrays declared after `s_pw`), which memcheck cannot see. Fix and decision: [[I88]].
