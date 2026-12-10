---
type: "experiment"
id: "EXP-I95-BASE"
title: "FIX-RIB-CLS CPU baselines (I95 Phase 0): native master vs opt/int24 on the CPU path, run-to-run floors"
issues: ["[[I95]]"]
kind: "comparison"
test_layer: "L3"
fixture_id: "FIX-RIB-MB6K"
policy_id: "POL-GATES"
execution_state: "complete"
quality_verdict: "floors: class agreement 98.97% (native repeat) and 99.08% (opt/int24 repeat), main-class map rel-RMS 3.3-3.7e-3; opt/int24 vs native 97.3% (systematic, unexplained; minor classes only)"
performance_verdict: "25 iterations: native 749.1 / 744.8 s (29.5 s per iteration), opt/int24 CPU 502.3 / 502.6 s (19.8 s per iteration, 1.49x)"
provenance: "measured"
source_shas: ["80eba3245c9080066f8c47a33490470d3edbbe7a", "9aa02d00b8fd965dd08b71bf8d40ba91f1e9f789"]
artifact_paths: ["fixtures/RIBCLS.sh", "runs/I95/p0.sh", "runs/I95/p0.out", "runs/I95/cls_floor.py", "runs/I95/p0/NAT.1.log", "runs/I95/p0/F.1.log", "runs/I95/p0/KEEP"]
---

# FIX-RIB-CLS CPU baselines

**Setup:**
- `runs/I95/p0.sh`: four full runs of `fixtures/RIBCLS.sh` (25 iterations, K = 4, `--skip_align`, LSU mask, n3/j8, seed 9500), interleaved NAT.1, F.1, NAT.2, F.2.
- NAT = `builds/NAT-master` (upstream master, RELION 5.1.1); F = `builds/I93i` (`opt/int24`, MSTEP timers on).
- Both run on the CPU: `--skip_align` switches the GPU off.
- The final iteration (it025) is kept as the gate reference (`runs/I95/p0/KEEP`).

## Time

| run | wall (s) | per iteration, mean (it1 → it25) |
|---|---:|---|
| NAT.1 | 749.1 | 29.5 s (24 → 33 s) |
| NAT.2 | 744.8 | |
| F.1 (`opt/int24`, CPU) | 502.3 | 19.8 s (18 → 21 s) |
| F.2 | 502.6 | |

The iterations grow because the image size follows the resolution. `opt/int24` is already 1.49× native on the CPU path, from the earlier host-side changes.

## Floors (`runs/I95/cls_floor.py`, it025, best class permutation)

| pair | class agreement | main class: occupancy, resolution, map rel-RMS | minor classes |
|---|---:|---|---|
| NAT.1 vs NAT.2 | 98.97% | 0.852 / 0.852, 9.65 Å, 3.7e-3 | 12% class 34.5 Å, rel-RMS 0.14; junk classes (≤ 2.4%) 0.11–0.14 |
| F.1 vs F.2 | 99.08% | 0.852, 9.65 Å, 3.3e-3 | 0.11–0.19 |
| NAT.1 vs F.1 | 97.30% | 0.852, 9.65 Å, 5.9e-3 | 0.18–0.43 |
| NAT.2 vs F.2 | 97.38% | 0.852, 9.65 Å, 5.0e-3 | 0.19–0.49 |

**Finding (cause UNVERIFIED): on the CPU path `opt/int24` differs systematically from native, beyond the repeat floor.**
- **Where:** the 12% low-resolution class is 0.127 / 0.126 in both F runs and 0.117 / 0.116 in both NAT runs, and the junk classes differ. The class order also differs (best permutation [2, 1, 4, 3]).
- **Main class:** unchanged (5,113 particles, 9.65 Å).
- **Hypothesis:** this points to a deterministic difference in some host-path change, not to noise. Which one is not known yet.
- **Next step:** bisect it with the opt-out switches and the integration lineage before the GPU gates use native as their reference.

## Use as gates for I95

- **Reference:** a GPU run is compared against native.
- **Pass:**
  - class agreement no lower than the native–`opt/int24` level (97.3%);
  - main-class occupancy within ±0.005 of native, and resolution equal;
  - main-class map rel-RMS within 3× the repeat floor (≤ 1.1e-2);
  - minor classes reported, not gated.
- **Revisit:** these thresholds are revisited once the systematic difference above is explained.
