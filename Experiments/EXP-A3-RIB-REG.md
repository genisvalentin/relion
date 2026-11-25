---
type: "experiment"
id: "EXP-A3-RIB-REG"
title: "A3 on the ribosome: one-iteration regimes RG3/RL5 (box 360) and coarse-kernel share"
issues: ["[[A3]]"]
kind: "diagnostic"
test_layer: "L2"
fixture_id: "FIX-RIB-30K"
policy_id: "POL-GATES"
execution_state: "planned"
quality_verdict: "n/a"
performance_verdict: "n/a"
provenance: "measured"
source_shas: ["58cb931ffd65171c465f0337375011986f8a7b62"]
harness_shas: []
artifact_paths: ["runs/A3/rib"]
---

# A3 on the ribosome: one-iteration regimes RG3/RL5 (box 360) and coarse-kernel share

**Issues:** [[A3]]

## Plan (predeclared before any run)

User direction: after D3, move A3 to the ribosome (larger box). New regime fixtures mirror beta-gal G3/L5:
- `fixtures/regimes/common_rib.sh`, `RG3.sh` (`--healpix_order 3 --ini_high 12`), `RL5.sh` (`--healpix_order 5 --sigma_ang 1.2 --ini_high 4.5`).
- Subset `fixtures/rib_sub1000.star`: every 30th particle of the frozen 30k.
- Reference: the frozen control's final map, box 360, `--particle_diameter 360`, C1.
- Measured with `tests/a3_kernel_time.sh` (`builds/D2`, head kernels) for impl 0 (original) and impl 1 (tiled + A3 slice 1).

## Run receipts

`runs/A3/rib/ktime-{RG3,RL5}-impl{0,1}` (nsys `kern.csv`, `regime.log`).

## Comparison and conclusion

| Regime | impl | coarse kernel total (1000 particles) | all GPU kernels | coarse share | regime wall |
|---|---|---|---|---|---|
| RG3 | 0 | 4617 ms | — | — | 21.5 s |
| RG3 | 1 | 2403 ms (+13 ms prep) | 3128 ms | **76.8%** | 17.6 s |
| RL5 | 0 | 1100 ms | — | — | 17.2 s |
| RL5 | 1 | 49 ms (+41 ms prep) | 584 ms | 8.5% | 15.0 s |

**Reading.**
- **Global search on the ribosome is coarse-kernel bound.** In RG3, kernel time (3.1 s) roughly equals the E-step thread time (3.2 s), and the tiled coarse kernel is 77% of it. On beta-gal L3 the coarse scorer was mostly off the critical path ([[EXP-A3-S1]], −0.6% wall).
- **Local search (RL5) is not coarse-bound.** `diff2_fine` leads (27%), and the coarse kernel is 8.5%.
- **Weight in a full run:** the native ribosome refinement (`runs/EMPIAR-10028/baseline-30k-r1`) spends **64% of wall in global iterations** (orders 2–3; it01–18 of 28). A coarse-kernel speed-up there translates almost one-to-one into wall, up to that share.
- **A3 development loop:** RG3 replay/regime (~18 s) for kernel work; one full [[FIX-RIB-30K]] run only for final transfer.

Pending.
