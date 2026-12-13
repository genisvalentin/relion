---
type: "experiment"
id: "EXP-D4-STRATEGY-REPORTS"
title: "D4 strategy report bundle: per-iteration tables, run comparisons and FSC figures for all 64 runs (FP3 and the global-only ladder GO/GOF on BG, HA and RIB)"
issues: ["[[D4]]"]
kind: "comparison"
test_layer: "L3"
policy_id: "POL-GATES"
execution_state: "complete"
quality_verdict: "mixed (no default candidate)"
performance_verdict: "mixed"
provenance: "measured"
harness_shas: []
artifact_paths: ["runs/D4/reports", "runs/D4/global"]
---

# D4 strategy report bundle: per-iteration tables, run comparisons and FSC figures for all 64 runs (FP3 and the global-only ladder GO/GOF on BG, HA and RIB)

**Issues:** [[D4]]

## Purpose

One place for the per-iteration and final-FSC evidence of every D4 refinement-strategy arm on BG, HA and RIB, so a strategy can be read without opening 64 run directories. Inputs are the saved iteration STARs and `postprocess.star` of each run; the bundle itself runs no refinement and does no re-scoring. Gates shown are the campaign's own ([[POL-GATES]]); `refine_report.py` does not recompute them.

Source bundle (read-only): `/opt/relion-opt-tools/testbed/runs/D4/reports`, indexed by its `README.md`. Figures are copied to `Experiments/assets/D4-reports/`.

## Strategy legend

| key | what it is |
|---|---|
| native | native schedule, no intervention: the uninterrupted trunk or a no-intervention `--continue` repeat (`cnf-1` BG, `cont` HA/RIB; `cnf`/`cont` are the repeats, `N2` the FL-campaign native baseline) |
| native-trunk2 | the trunk re-run on 2026-11-28 (`fp3/trunk/{bg,ha,rib}`) to rebuild the it003 fork points lost on 2026-11-27; FP3's prefix. Same fixture/build recipe, native re-realization, not the original bytes ([[D4]]) |
| p3g | pass 3 in the **global** phase only (`RELION_D4_PASS3=1`, `PASS3_LOCAL=0`), from update 4 (`PASS3_FROM=4`); native flags |
| p3f | pass 3 **global + local** (`PASS3_LOCAL` default on), from update 4; native flags (no `--auto_*`) |
| F | `--auto_resol_angles --auto_ignore_angles` from it003, no mover — flags alone |
| M / MG / M2 / MG2 | mover safeguards **with F** (F = both flags on native two-pass RELION, no pass 3): `D4_MOVER` (M), M + pass 3 gated on resolution (MG), `D4_MOVER2` pass-A/pass-B split (M2), M2 + pass 3 (MG2) |
| FL | F's flags applied **only from the local phase** (continuation from N2's last global update: BG it010, HA it011, RIB it018); the global phase stays native |
| PL | pass ladder: 2 → 3 → 4 passes on the order-2 grid, then local search at order 4; no auto flags |
| PLF | PL + the F flags |
| FP3 | F's two flags **plus** pass 3 global + local, ungated (`RELION_D4_PASS3=1`, `PASS3_FROM=4`, no `PASS3_GATE`), `--continue` from it003. All three specimens: BG from `fp3/trunk/bg`; HA/RIB from the trunks rebuilt on 2026-11-28 (`fp3/trunk/{ha,rib}`) after the testbed map deletion of 2026-11-27 ([[D4]]) |
| GO | **global-only pass ladder** (`RELION_D4_LADDER_GLOBAL=1`, build `D4G` `d0c064d2`): passes 2..8 on the **order-2 grid**, never enters local search. Each native step-down adds one pass on the fixed coarse grid (S -> S+1, finest step halves) up to `RELION_D4_LADDER_MAX_STAGE` (8); fine-enough/convergence are evaluated on the finest pass and the final joined iteration keeps the current stage. `--continue` from the native trunk it003. No auto flags ([[D4]]) |
| GOF | GO **plus** `--auto_resol_angles --auto_ignore_angles` (GO's flags) |
| native-trunk3 | third native trunk realization, re-run on 2026-11-28 (`global/trunk/{ha,rib}`, build `D4P3g` `8f58e4d8`, same fixture/postproc recipe); same-session native reference and GO/GOF fork parent for HA/RIB. BG keeps `native-trunk2` (`fp3/trunk/bg`) as its same-session reference ([[D4]]) |
| R5 / R7 | PLF restart checks, `--continue` from `bg/PLF-v` it005 (stage S3) / it007 (stage S4) |
| HA PLF | first ladder build `274fc274`: fine-enough fired mid-ladder, converged wrongly at it009 (6 own updates, 2-pass order-2 final iteration) |
| HA PLF-b | the PLF arm re-run on the fixed build `087eaf39` (9 own updates); this is the HA PLF column of the tables and figure |

Builds: `274fc274` (first ladder build) and `087eaf39` (`bg/PLF-3`, `ha/PL`, `ha/PLF-b`, `rib/PL`); pass 3 campaign `8f58e4d8`; global-only ladder `d0c064d2` (`D4G`, GO/GOF); native trunks `8f58e4d8` (`D4P3g`, `global/trunk/{ha,rib}`); everything else per its report.

## Battery caveat (walls)

- The walls of `pass3c/rib/trunk` (native-trunk), `fm/rib/F`, `m2/rib/M2` and `m2/rib/MG2` **before update 5** were measured on laptop battery power: invalid as wall evidence, quality (resolution/FSC) valid.
- Runs without `runmon.csv` (empty `startup_s`/`ac`/`sm_mhz`) have unknown AC state — neither valid nor invalid as wall evidence on that basis alone.

- The rebuilt trunks `fp3/trunk/{ha,rib}` and the FP3 forks `fp3/{ha,rib}/FP3` were measured on **2026-11-28** with AC online (checked before and after; `ac_retries.log` empty). The trunks carry no `runmon.csv` (they are not forked runs), so their `ac`/`startup_s` are blank; the FP3 forks have `runmon.csv` and read `ac = yes`.
- **Session drift on 2026-11-28:** the rebuilt native trunks are slower than the same-recipe 2026-11-26 native `cont` — `wall_from_K_vs_first` +25.5% (HA) and +26.1% (RIB), +4.0% on BG. Wall deltas of the FP3 runs vs `cont` therefore mix the arm with that drift; the same-session trunk2 rows are the fair wall reference.

## BG — beta-galactosidase (FIX-BG-L3, D2, 4501 particles)

Comparison (`compare --from-iter 3`; wall relative to the specimen's reference run):

| run           | own_updates | schedule                       | wall_own_s | wall_from_K_vs_first | fsc0143_A | fsc05_A | d0143_A | d05_A   |
| ------------- | ----------- | ------------------------------ | ---------- | -------------------- | --------- | ------- | ------- | ------- |
| native-cnf1   | 17          | 22222222334455566777           | 127.3      | +0.0%                | 3.0101    | 3.4939  | +0.0000 | +0.0000 |
| native-trunk  | 20          | 22222222334455566777           | 150.8      | +2.2%                | 3.0104    | 3.4934  | +0.0003 | -0.0005 |
| native-cnf2   | 17          | 22222222334455566777           | 127.8      | +0.4%                | 3.0101    | 3.4939  | -0.0000 | +0.0000 |
| N2            | 17          | 22222222334455566777           | 128.7      | +1.1%                | 3.0102    | 3.4940  | +0.0001 | +0.0001 |
| p3g           | 14          | 22222233445566777              | 115.4      | -9.4%                | 3.0091    | 3.4877  | -0.0011 | -0.0062 |
| p3g-2         | 14          | 22222233445566777              | 115.2      | -9.5%                | 3.0083    | 3.4873  | -0.0018 | -0.0066 |
| p3f           | 14          | 22222233445566777              | 181.7      | +42.7%               | 3.0068    | 3.4901  | -0.0033 | -0.0038 |
| p3f-2         | 14          | 22222233445566777              | 182.7      | +43.5%               | 3.0065    | 3.4898  | -0.0036 | -0.0041 |
| F             | 11          | 22233444556677                 | 89.9       | -29.4%               | 3.0190    | 3.4885  | +0.0089 | -0.0054 |
| F-2           | 11          | 22233444556677                 | 94.3       | -26.0%               | 3.0168    | 3.4885  | +0.0066 | -0.0054 |
| M             | 11          | 22233444556677                 | 97.9       | -23.1%               | 3.0170    | 3.4894  | +0.0068 | -0.0045 |
| M-2           | 11          | 22233444556677                 | 98.4       | -22.7%               | 3.0168    | 3.4894  | +0.0067 | -0.0045 |
| MG            | 11          | 22233444556677                 | 99.4       | -21.9%               | 3.0169    | 3.4895  | +0.0067 | -0.0044 |
| MG-2          | 11          | 22233444556677                 | 98.8       | -22.4%               | 3.0169    | 3.4891  | +0.0068 | -0.0048 |
| M2            | 11          | 22233444556677                 | 91.8       | -27.9%               | 3.0179    | 3.4872  | +0.0078 | -0.0067 |
| M2-2          | 11          | 22233444556677                 | 91.2       | -28.4%               | 3.0181    | 3.4874  | +0.0080 | -0.0064 |
| MG2           | 11          | 22233444556677                 | 90.6       | -28.8%               | 3.0178    | 3.4872  | +0.0077 | -0.0067 |
| MG2-2         | 11          | 22233444556677                 | 91.2       | -28.3%               | 3.0180    | 3.4873  | +0.0078 | -0.0066 |
| FL            | 8           | 222222223344555677             | 71.8       | -12.0%               | 3.0098    | 3.4877  | -0.0003 | -0.0062 |
| FL-2          | 8           | 222222223344555677             | 72.2       | -11.7%               | 3.0100    | 3.4878  | -0.0001 | -0.0061 |
| PL            | 27          | 222222222222224444555556667777 | 197.4      | +55.1%               | 2.9886    | 3.4952  | -0.0215 | +0.0013 |
| PLF           | 13          | 2222222244556677               | 106.2      | -16.6%               | 3.0061    | 3.4901  | -0.0041 | -0.0038 |
| PLF-2         | 13          | 2222222244556677               | 105.3      | -17.3%               | 3.0070    | 3.4900  | -0.0032 | -0.0039 |
| PLF-3         | 13          | 2222222244556677               | 105.6      | -17.0%               | 3.0070    | 3.4902  | -0.0031 | -0.0037 |
| R5            | 11          | 2222222244556677               | 94.3       | -16.8%               | 3.0053    | 3.4896  | -0.0048 | -0.0043 |
| R7            | 9           | 2222222244556677               | 81.6       | -16.5%               | 3.0061    | 3.4898  | -0.0040 | -0.0041 |
| FP3           | 11          | 22233334455677                 | 146.1      | +14.8%               | 3.0047    | 3.4862  | -0.0054 | -0.0077 |
| FP3-2         | 11          | 22233334455677                 | 147.0      | +15.5%               | 3.0051    | 3.4863  | -0.0050 | -0.0076 |
| native-trunk2 | 20          | 22222222334455566777           | 154.4      | +4.0%                | 3.0107    | 3.4937  | +0.0006 | -0.0002 |
| GO            | 19          | 2222222222222222222222         | 155.1      | +21.8%               | 3.2879    | 3.8384  | +0.2778 | +0.3445 |
| GOF           | 11          | 22222222222222                 | 105.6      | -17.1%               | 3.2498    | 3.8371  | +0.2397 | +0.3432 |

Per-iteration resolution: cell = `res_A (hp)` = half1 `rlnCurrentResolution` and HEALPix order; `*` = local search; **bold** = that run's last global iteration; blank = no such iteration.

| column | run | what it is | last global it |
|---|---|---|---|
| native | `runs/D4/pass3b/bg2/cnf-1` | native cont repeat (cnf-1) | it010 |
| native-trunk2 | `runs/D4/fp3/trunk/bg` | native trunk rebuilt 2026-11-28 (fork parent of FP3) | it010 |
| p3g | `runs/D4/pass3b/bg2/p3g-1` | pass 3 global | it008 |
| p3f | `runs/D4/pass3b/bg2/p3f-1` | pass 3 global + local (no flags) | it008 |
| F | `runs/D4/fm/bg/F` | flags F | it005 |
| M2 | `runs/D4/m2/bg/M2` | mover M2 | it005 |
| MG2 | `runs/D4/m2/bg/MG2` | mover MG2 | it005 |
| FL | `runs/D4/fl/bg/FL` | continued from N2 it010 | it010 |
| PL | `runs/D4/ladder/bg/PL-v` | ladder only | it014 |
| PLF | `runs/D4/ladder/bg/PLF-v` | ladder + auto flags | it008 |
| FP3 | `runs/D4/fp3/bg/FP3` | flags + pass 3 global+local | it007 |
| GO | `runs/D4/global/bg/GO` | global-only pass ladder (D4G) | it022 |
| GOF | `runs/D4/global/bg/GOF` | global-only ladder + auto flags (D4G) | it014 |

| iter | native | native-trunk2 | p3g | p3f | F | M2 | MG2 | FL | PL | PLF | FP3 | GO | GOF |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 3 | 9.952 (2) | 9.952 (2) | 9.952 (2) | 9.952 (2) | 9.952 (2) | 9.952 (2) | 9.952 (2) | 9.952 (2) | 9.952 (2) | 9.952 (2) | 9.952 (2) | 9.952 (2) | 9.952 (2) |
| 4 | 9.099 (2) | 9.099 (2) | 8.381 (2) | 8.381 (2) | 7.767 (3) | 7.767 (3) | 7.767 (3) | 9.099 (2) | 9.099 (2) | 8.166 (2) | 7.582 (3) | 9.099 (2) | 8.166 (2) |
| 5 | 9.367 (2) | 9.367 (2) | 8.166 (2) | 8.166 (2) | **7.767 (3)** | **7.767 (3)** | **7.767 (3)** | 9.367 (2) | 9.367 (2) | 7.767 (2) | 7.406 (3) | 9.367 (2) | 7.767 (2) |
| 6 | 9.099 (2) | 9.099 (2) | 8.166 (2) | 8.166 (2) | 6.776 (4)* | 6.776 (4)* | 6.776 (4)* | 9.099 (2) | 9.099 (2) | 7.767 (2) | 6.923 (3) | 9.099 (2) | 7.767 (2) |
| 7 | 8.846 (2) | 8.846 (2) | 7.077 (3) | 7.077 (3) | 6.635 (4)* | 6.635 (4)* | 6.635 (4)* | 8.846 (2) | 8.846 (2) | 7.582 (2) | **7.077 (3)** | 8.846 (2) | 7.582 (2) |
| 8 | 9.099 (2) | 9.099 (2) | **7.077 (3)** | **7.077 (3)** | 6.635 (4)* | 6.635 (4)* | 6.635 (4)* | 9.099 (2) | 9.099 (2) | **7.582 (2)** | 4.825 (4)* | 9.099 (2) | 7.582 (2) |
| 9 | 7.582 (3) | 7.582 (3) | 6.635 (4)* | 4.825 (4)* | 4.825 (5)* | 4.825 (5)* | 4.825 (5)* | 7.582 (3) | 7.767 (2) | 6.635 (4)* | 4.825 (4)* | 7.767 (2) | 7.077 (2) |
| 10 | **7.582 (3)** | **7.582 (3)** | 6.635 (4)* | 4.825 (4)* | 4.825 (5)* | 4.825 (5)* | 4.825 (5)* | **7.582 (3)** | 7.767 (2) | 6.635 (4)* | 4.615 (5)* | 7.767 (2) | 7.077 (2) |
| 11 | 6.635 (4)* | 6.635 (4)* | 4.825 (5)* | 4.615 (5)* | 4.615 (6)* | 4.615 (6)* | 4.615 (6)* | 6.635 (4)* | 7.767 (2) | 4.825 (5)* | 4.615 (5)* | 7.767 (2) | 6.923 (2) |
| 12 | 6.635 (4)* | 6.635 (4)* | 4.825 (5)* | 4.615 (5)* | 4.615 (6)* | 4.615 (6)* | 4.615 (6)* | 6.635 (4)* | 7.582 (2) | 4.825 (5)* | 4.615 (6)* | 7.582 (2) | 7.077 (2) |
| 13 | 4.825 (5)* | 4.825 (5)* | 4.615 (6)* | 4.615 (6)* | 4.615 (7)* | 4.615 (7)* | 4.615 (7)* | 4.825 (5)* | 7.582 (2) | 4.615 (6)* | 4.615 (7)* | 7.582 (2) | 6.923 (2) |
| 14 | 4.615 (5)* | 4.615 (5)* | 4.615 (6)* | 4.615 (6)* | 4.615 (7)* | 4.615 (7)* | 4.615 (7)* | 4.615 (5)* | **7.582 (2)** | 4.615 (6)* | 4.615 (7)* | 7.582 (2) | **7.077 (2)** |
| 15 | 4.615 (5)* | 4.615 (5)* | 4.615 (7)* | 4.615 (7)* |  |  |  | 4.615 (5)* | 6.635 (4)* | 4.615 (7)* |  | 7.077 (2) |  |
| 16 | 4.615 (6)* | 4.615 (6)* | 4.615 (7)* | 4.615 (7)* |  |  |  | 4.615 (6)* | 6.635 (4)* | 4.615 (7)* |  | 7.582 (2) |  |
| 17 | 4.615 (6)* | 4.615 (6)* | 4.615 (7)* | 4.615 (7)* |  |  |  | 4.615 (7)* | 6.635 (4)* |  |  | 7.077 (2) |  |
| 18 | 4.615 (7)* | 4.615 (7)* |  |  |  |  |  | 4.615 (7)* | 6.635 (4)* |  |  | 7.582 (2) |  |
| 19 | 4.615 (7)* | 4.615 (7)* |  |  |  |  |  |  | 4.825 (5)* |  |  | 6.923 (2) |  |
| 20 | 4.615 (7)* | 4.615 (7)* |  |  |  |  |  |  | 4.825 (5)* |  |  | 7.077 (2) |  |
| 21 |  |  |  |  |  |  |  |  | 4.825 (5)* |  |  | 7.077 (2) |  |
| 22 |  |  |  |  |  |  |  |  | 4.825 (5)* |  |  | **7.077 (2)** |  |
| 23 |  |  |  |  |  |  |  |  | 4.825 (5)* |  |  |  |  |
| 24 |  |  |  |  |  |  |  |  | 4.615 (6)* |  |  |  |  |
| 25 |  |  |  |  |  |  |  |  | 4.615 (6)* |  |  |  |  |
| 26 |  |  |  |  |  |  |  |  | 4.615 (6)* |  |  |  |  |
| 27 |  |  |  |  |  |  |  |  | 4.615 (7)* |  |  |  |  |
| 28 |  |  |  |  |  |  |  |  | 4.615 (7)* |  |  |  |  |
| 29 |  |  |  |  |  |  |  |  | 4.615 (7)* |  |  |  |  |
| 30 |  |  |  |  |  |  |  |  | 4.615 (7)* |  |  |  |  |


## HA — hemagglutinin 50k (FIX-HA-50K, C3)

HA PLF is `ladder/ha/PLF-b` (converged PLF run excluded); both HA PLF runs are in the compare table.

Comparison (`compare --from-iter 3`; wall relative to the specimen's reference run):

| run | own_updates | schedule | wall_own_s | wall_from_K_vs_first | fsc0143_A | fsc05_A | d0143_A | d05_A |
|---|---|---|---|---|---|---|---|---|
| native-cont | 13 | 2222223333344555 | 1232.4 | +0.0% | 4.7727 | 6.2555 | +0.0000 | +0.0000 |
| native-trunk | 16 | 2222223333344555 | 1312.7 | -1.4% | 4.7674 | 6.2458 | -0.0053 | -0.0097 |
| N2 | 13 | 2222223333344555 | 1240.7 | +0.7% | 4.7775 | 6.2676 | +0.0048 | +0.0121 |
| p3g | 13 | 2222223333344555 | 1376.4 | +11.7% | 4.6889 | 6.3634 | -0.0838 | +0.1079 |
| p3f | 13 | 2222223333344555 | 1951.7 | +58.4% | 4.7924 | 6.3871 | +0.0197 | +0.1316 |
| F | 7 | 2223334455 | 831.9 | -32.5% | 4.7748 | 6.4339 | +0.0021 | +0.1784 |
| M2 | 8 | 22233344555 | 902.4 | -26.8% | 4.7300 | 6.4064 | -0.0427 | +0.1509 |
| MG2 | 8 | 22233344555 | 897.8 | -27.1% | 4.7289 | 6.4070 | -0.0438 | +0.1516 |
| FL | 5 | 2222223333344555 | 558.1 | -0.8% | 4.7772 | 6.2686 | +0.0045 | +0.0131 |
| PL | 20 | 22222222222224444455555 | 1551.3 | +25.9% | 5.0539 | 6.8575 | +0.2812 | +0.6020 |
| PLF | 6 | 222222222 | 519.8 | -57.8% | 6.2007 | 7.3303 | +1.4280 | +1.0748 |
| PLF-b | 9 | 222222224555 | 968.0 | -21.5% | 4.9502 | 6.6307 | +0.1775 | +0.3752 |
| FP3 | 7 | 2223334455 | 1577.2 | +28.0% | 4.7463 | 6.3584 | -0.0264 | +0.1029 |
| native-trunk2 | 16 | 2222223333344555 | 1680.7 | +25.5% | 4.7478 | 6.2354 | -0.0249 | -0.0201 |
| GO | 11 | 22222222222222 | 864.3 | -29.9% | 5.3643 | 6.9661 | +0.5916 | +0.7106 |
| GOF | 6 | 222222222 | 577.4 | -53.1% | 5.3831 | 7.0037 | +0.6104 | +0.7482 |
| native-trunk3 | 16 | 2222223333344555 | 1425.0 | +7.0% | 4.7888 | 6.2259 | +0.0161 | -0.0296 |

Per-iteration resolution: cell = `res_A (hp)` = half1 `rlnCurrentResolution` and HEALPix order; `*` = local search; **bold** = that run's last global iteration; blank = no such iteration.

| column        | run                       | what it is                                           | last global it |
| ------------- | ------------------------- | ---------------------------------------------------- | -------------- |
| native        | `runs/D4/pass3c/ha/cont`  | native cont repeat                                   | it011          |
| native-trunk2 | `runs/D4/fp3/trunk/ha`    | native trunk rebuilt 2026-11-28 (fork parent of FP3) | it011          |
| p3g           | `runs/D4/pass3c/ha/p3g`   | pass 3 global                                        | it011          |
| p3f           | `runs/D4/pass3c/ha/p3f`   | pass 3 global + local (no flags)                     | it011          |
| F             | `runs/D4/fm/ha/F`         | flags F                                              | it006          |
| M2            | `runs/D4/m2/ha/M2`        | mover M2                                             | it006          |
| MG2           | `runs/D4/m2/ha/MG2`       | mover MG2                                            | it006          |
| FL            | `runs/D4/fl/ha/FL`        | continued from N2                                    | it011          |
| PL            | `runs/D4/ladder/ha/PL`    | ladder only                                          | it013          |
| PLF           | `runs/D4/ladder/ha/PLF-b` | ladder + auto flags, fixed build (PLF-b)             | it008          |
| FP3           | `runs/D4/fp3/ha/FP3`      | flags + pass 3 global+local                          | it006          |
| GO            | `runs/D4/global/ha/GO`    | global-only pass ladder (D4G)                        | it014          |
| GOF           | `runs/D4/global/ha/GOF`   | global-only ladder + auto flags (D4G)                | it009          |
| native-trunk3 | `runs/D4/global/trunk/ha` | native trunk re-run 2026-11-28 (GO fork parent)      | it011          |

| iter | native | native-trunk2 | p3g | p3f | F | M2 | MG2 | FL | PL | PLF | FP3 | GO | GOF | native-trunk3 |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 3 | 9.864 (2) | 9.864 (2) | 9.864 (2) | 9.864 (2) | 9.864 (2) | 9.864 (2) | 9.864 (2) | 9.864 (2) | 9.864 (2) | 9.864 (2) | 9.864 (2) | 9.864 (2) | 9.864 (2) | 9.864 (2) |
| 4 | 9.064 (2) | 9.064 (2) | 8.825 (2) | 8.825 (2) | 8.599 (3) | 8.599 (3) | 8.599 (3) | 9.064 (2) | 9.064 (2) | 8.825 (2) | 8.180 (3) | 9.064 (2) | 8.825 (2) | 9.064 (2) |
| 5 | 8.825 (2) | 8.825 (2) | 8.599 (2) | 8.599 (2) | 8.180 (3) | 8.180 (3) | 8.180 (3) | 8.825 (2) | 8.825 (2) | 8.599 (2) | 7.799 (3) | 8.825 (2) | 8.599 (2) | 8.825 (2) |
| 6 | 8.825 (2) | 8.825 (2) | 8.599 (2) | 8.599 (2) | **8.180 (3)** | **8.180 (3)** | **8.180 (3)** | 8.825 (2) | 8.825 (2) | 8.599 (2) | **7.985 (3)** | 8.825 (2) | 8.599 (2) | 8.825 (2) |
| 7 | 8.384 (3) | 8.384 (3) | 7.985 (3) | 7.985 (3) | 7.799 (4)* | 7.799 (4)* | 7.799 (4)* | 8.384 (3) | 8.599 (2) | 8.180 (2) | 7.799 (4)* | 8.599 (2) | 8.180 (2) | 8.384 (3) |
| 8 | 8.180 (3) | 8.180 (3) | 7.985 (3) | 7.985 (3) | 7.985 (4)* | 7.985 (4)* | 7.985 (4)* | 8.180 (3) | 8.384 (2) | **8.180 (2)** | 7.799 (4)* | 8.384 (2) | 8.180 (2) | 8.180 (3) |
| 9 | 8.180 (3) | 8.180 (3) | 7.985 (3) | 7.985 (3) | 7.985 (5)* | 7.799 (5)* | 7.799 (5)* | 8.180 (3) | 8.599 (2) | 8.180 (4)* | 7.985 (5)* | 8.599 (2) | **8.384 (2)** | 8.180 (3) |
| 10 | 8.180 (3) | 8.180 (3) | 7.985 (3) | 7.985 (3) | 7.985 (5)* | 7.985 (5)* | 7.985 (5)* | 8.180 (3) | 8.180 (2) | 7.985 (5)* | 7.985 (5)* | 8.180 (2) |  | 8.180 (3) |
| 11 | **8.180 (3)** | **8.180 (3)** | **7.985 (3)** | **7.985 (3)** |  | 7.985 (5)* | 7.985 (5)* | **8.180 (3)** | 8.384 (2) | 7.985 (5)* |  | 8.384 (2) |  | **8.180 (3)** |
| 12 | 7.799 (4)* | 7.799 (4)* | 7.985 (4)* | 7.985 (4)* |  |  |  | 7.799 (4)* | 8.180 (2) | 8.180 (5)* |  | 8.180 (2) |  | 7.799 (4)* |
| 13 | 7.985 (4)* | 7.985 (4)* | 7.985 (4)* | 7.985 (4)* |  |  |  | 7.985 (4)* | **8.384 (2)** |  |  | 8.384 (2) |  | 7.985 (4)* |
| 14 | 7.799 (5)* | 7.799 (5)* | 7.985 (5)* | 7.985 (5)* |  |  |  | 7.799 (5)* | 8.384 (4)* |  |  | **8.384 (2)** |  | 7.799 (5)* |
| 15 | 7.985 (5)* | 7.985 (5)* | 7.985 (5)* | 7.985 (5)* |  |  |  | 7.985 (5)* | 8.180 (4)* |  |  |  |  | 7.985 (5)* |
| 16 | 7.985 (5)* | 7.985 (5)* | 7.985 (5)* | 7.985 (5)* |  |  |  | 7.985 (5)* | 8.180 (4)* |  |  |  |  | 7.985 (5)* |
| 17 |  |  |  |  |  |  |  |  | 8.384 (4)* |  |  |  |  |  |
| 18 |  |  |  |  |  |  |  |  | 8.384 (4)* |  |  |  |  |  |
| 19 |  |  |  |  |  |  |  |  | 8.384 (5)* |  |  |  |  |  |
| 20 |  |  |  |  |  |  |  |  | 8.384 (5)* |  |  |  |  |  |
| 21 |  |  |  |  |  |  |  |  | 8.384 (5)* |  |  |  |  |  |
| 22 |  |  |  |  |  |  |  |  | 8.384 (5)* |  |  |  |  |  |
| 23 |  |  |  |  |  |  |  |  | 8.384 (5)* |  |  |  |  |  |


## RIB — ribosome 30k (FIX-RIB-30K, C1)

Comparison (`compare --from-iter 3`; wall relative to the specimen's reference run):

| run | own_updates | schedule | wall_own_s | wall_from_K_vs_first | fsc0143_A | fsc05_A | d0143_A | d05_A |
|---|---|---|---|---|---|---|---|---|
| native-cont | 25 | 2222222222222233334445566777 | 1420.6 | +0.0% | 3.7817 | 4.8138 | +0.0000 | +0.0000 |
| native-trunk | 28 | 2222222222222233334445566777 | 1912.5 | +22.6% | 3.7893 | 4.7922 | +0.0076 | -0.0216 |
| N2 | 25 | 2222222222222233334445566777 | 1447.2 | +1.9% | 3.7849 | 4.8131 | +0.0032 | -0.0007 |
| p3g | 22 | 2222222222233334445566777 | 1481.6 | +4.3% | 3.7946 | 4.9912 | +0.0129 | +0.1774 |
| p3f | 24 | 222222222222223333445566777 | 1807.8 | +27.3% | 3.7831 | 4.8112 | +0.0014 | -0.0026 |
| F | 14 | 22233333344556677 | 1307.4 | -8.0% | 3.8352 | 5.0531 | +0.0535 | +0.2393 |
| M2 | 14 | 22233333344556677 | 1287.0 | -9.4% | 3.8365 | 5.0513 | +0.0547 | +0.2375 |
| MG2 | 14 | 22233333344556677 | 1136.0 | -20.0% | 3.8352 | 5.0458 | +0.0535 | +0.2320 |
| FL | 10 | 2222222222222233334445566777 | 685.8 | +1.4% | 3.7845 | 4.8071 | +0.0028 | -0.0067 |
| PL | 33 | 222222222222222222222444445556667777 | 2237.6 | +57.5% | 3.7873 | 4.8213 | +0.0056 | +0.0075 |
| PLF | 17 | 22222222222445556777 | 1348.7 | -5.1% | 3.8298 | 5.0369 | +0.0481 | +0.2231 |
| FP3 | 13 | 2223333444555677 | 1200.2 | -15.5% | 3.8416 | 5.1053 | +0.0598 | +0.2915 |
| native-trunk2 | 28 | 2222222222222233334445566777 | 1978.0 | +26.1% | 3.7734 | 4.8034 | -0.0083 | -0.0104 |
| GO | 29 | 22222222222222222222222222222222 | 2555.4 | +79.9% | 4.2491 | 6.2078 | +0.4673 | +1.3940 |
| GOF | 12 | 222222222222222 | 1279.7 | -9.9% | 4.2389 | 6.4257 | +0.4572 | +1.6119 |
| native-trunk3 | 28 | 2222222222222233334445566777 | 1570.7 | -1.3% | 3.7791 | 4.8015 | -0.0026 | -0.0123 |

Per-iteration resolution: cell = `res_A (hp)` = half1 `rlnCurrentResolution` and HEALPix order; `*` = local search; **bold** = that run's last global iteration; blank = no such iteration.

| column | run | what it is | last global it |
|---|---|---|---|
| native | `runs/D4/pass3c/rib/cont` | native cont repeat | it018 |
| native-trunk2 | `runs/D4/fp3/trunk/rib` | native trunk rebuilt 2026-11-28 (fork parent of FP3) | it018 |
| p3g | `runs/D4/pass3c/rib/p3g` | pass 3 global | it015 |
| p3f | `runs/D4/pass3c/rib/p3f` | pass 3 global + local (no flags) | it018 |
| F | `runs/D4/fm/rib/F` | flags F | it009 |
| M2 | `runs/D4/m2/rib/M2` | mover M2 | it009 |
| MG2 | `runs/D4/m2/rib/MG2` | mover MG2 | it009 |
| FL | `runs/D4/fl/rib/FL` | continued from N2 | it018 |
| PL | `runs/D4/ladder/rib/PL` | ladder only | it021 |
| PLF | `runs/D4/ladder/rib/PLF` | ladder + auto flags | it011 |
| FP3 | `runs/D4/fp3/rib/FP3` | flags + pass 3 global+local | it007 |
| GO | `runs/D4/global/rib/GO` | global-only pass ladder (D4G) | it032 |
| GOF | `runs/D4/global/rib/GOF` | global-only ladder + auto flags (D4G) | it015 |
| native-trunk3 | `runs/D4/global/trunk/rib` | native trunk re-run 2026-11-28 (GO fork parent) | it018 |

| iter | native | native-trunk2 | p3g | p3f | F | M2 | MG2 | FL | PL | PLF | FP3 | GO | GOF | native-trunk3 |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 3 | 17.229 (2) | 17.229 (2) | 17.229 (2) | 17.229 (2) | 17.229 (2) | 17.229 (2) | 17.229 (2) | 17.229 (2) | 17.229 (2) | 17.229 (2) | 17.229 (2) | 17.229 (2) | 17.229 (2) | 17.229 (2) |
| 4 | 15.561 (2) | 15.561 (2) | 13.400 (2) | 13.400 (2) | 12.369 (3) | 12.369 (3) | 12.369 (3) | 15.561 (2) | 15.561 (2) | 13.400 (2) | 10.720 (3) | 15.561 (2) | 13.400 (2) | 15.561 (2) |
| 5 | 14.618 (2) | 14.618 (2) | 11.486 (2) | 11.486 (2) | 10.720 (3) | 10.720 (3) | 10.720 (3) | 14.618 (2) | 14.618 (2) | 11.486 (2) | 9.845 (3) | 14.618 (2) | 11.486 (2) | 14.618 (2) |
| 6 | 14.188 (2) | 14.188 (2) | 10.964 (2) | 10.964 (2) | 10.264 (3) | 10.264 (3) | 9.459 (3) | 14.188 (2) | 14.188 (2) | 10.964 (2) | 9.277 (3) | 14.188 (2) | 9.845 (2) | 14.188 (2) |
| 7 | 13.400 (2) | 13.400 (2) | 10.720 (2) | 10.720 (2) | 9.845 (3) | 9.845 (3) | 9.277 (3) | 13.400 (2) | 13.400 (2) | 10.487 (2) | **9.277 (3)** | 13.400 (2) | 9.459 (2) | 13.400 (2) |
| 8 | 13.038 (2) | 14.188 (2) | 10.264 (2) | 10.264 (2) | 9.648 (3) | 9.648 (3) | 9.102 (3) | 13.038 (2) | 13.038 (2) | 10.264 (2) | 8.463 (4)* | 14.188 (2) | 9.459 (2) | 14.188 (2) |
| 9 | 13.038 (2) | 13.038 (2) | 10.264 (2) | 10.264 (2) | **9.648 (3)** | **9.648 (3)** | **9.102 (3)** | 13.038 (2) | 13.038 (2) | 10.264 (2) | 8.317 (4)* | 13.038 (2) | 9.102 (2) | 13.038 (2) |
| 10 | 13.400 (2) | 13.400 (2) | 10.264 (2) | 10.264 (2) | 8.463 (4)* | 8.463 (4)* | 8.463 (4)* | 13.400 (2) | 13.400 (2) | 9.277 (2) | 8.317 (4)* | 13.400 (2) | 9.102 (2) | 13.400 (2) |
| 11 | 13.038 (2) | 13.038 (2) | 10.264 (2) | 10.264 (2) | 8.463 (4)* | 8.463 (4)* | 8.463 (4)* | 13.038 (2) | 13.038 (2) | **9.277 (2)** | 8.176 (5)* | 13.038 (2) | 8.614 (2) | 13.038 (2) |
| 12 | 12.695 (2) | 12.695 (2) | 8.614 (3) | 10.264 (2) | 8.176 (5)* | 7.908 (5)* | 7.908 (5)* | 12.695 (2) | 12.695 (2) | 8.463 (4)* | 7.781 (5)* | 12.695 (2) | 8.933 (2) | 12.695 (2) |
| 13 | 12.695 (2) | 12.695 (2) | 8.614 (3) | 10.050 (2) | 8.176 (5)* | 8.176 (5)* | 7.908 (5)* | 12.695 (2) | 12.695 (2) | 8.463 (4)* | 7.781 (5)* | 12.695 (2) | 8.614 (2) | 12.695 (2) |
| 14 | 13.400 (2) | 13.400 (2) | 8.463 (3) | 10.264 (2) | 7.781 (6)* | 7.781 (6)* | 7.781 (6)* | 13.400 (2) | 13.400 (2) | 7.908 (5)* | 7.781 (6)* | 13.400 (2) | 8.614 (2) | 13.400 (2) |
| 15 | 9.459 (3) | 9.459 (3) | **8.463 (3)** | 8.614 (3) | 7.781 (6)* | 7.781 (6)* | 7.781 (6)* | 9.459 (3) | 10.050 (2) | 7.781 (5)* | 7.781 (7)* | 10.050 (2) | **8.614 (2)** | 9.459 (3) |
| 16 | 9.459 (3) | 9.459 (3) | 8.463 (4)* | 8.463 (3) | 7.781 (7)* | 7.781 (7)* | 7.781 (7)* | 9.459 (3) | 9.845 (2) | 7.781 (5)* | 7.781 (7)* | 9.845 (2) |  | 9.459 (3) |
| 17 | 9.277 (3) | 9.277 (3) | 8.317 (4)* | 8.463 (3) | 7.781 (7)* | 7.781 (7)* | 7.781 (7)* | 9.277 (3) | 10.050 (2) | 7.781 (6)* |  | 10.050 (2) |  | 9.277 (3) |
| 18 | **9.277 (3)** | **9.277 (3)** | 8.317 (4)* | **8.463 (3)** |  |  |  | **9.277 (3)** | 9.102 (2) | 7.657 (7)* |  | 9.845 (2) |  | **9.277 (3)** |
| 19 | 8.463 (4)* | 8.463 (4)* | 7.781 (5)* | 7.781 (4)* |  |  |  | 8.463 (4)* | 9.102 (2) | 7.657 (7)* |  | 9.648 (2) |  | 8.463 (4)* |
| 20 | 8.317 (4)* | 8.317 (4)* | 7.781 (5)* | 7.781 (4)* |  |  |  | 8.317 (4)* | 9.102 (2) | 7.657 (7)* |  | 10.050 (2) |  | 8.317 (4)* |
| 21 | 8.317 (4)* | 8.317 (4)* | 7.657 (6)* | 7.657 (5)* |  |  |  | 8.317 (4)* | **9.102 (2)** |  |  | 9.102 (2) |  | 8.463 (4)* |
| 22 | 7.781 (5)* | 7.781 (5)* | 7.657 (6)* | 7.657 (5)* |  |  |  | 7.781 (5)* | 8.463 (4)* |  |  | 9.102 (2) |  | 7.781 (5)* |
| 23 | 7.781 (5)* | 7.781 (5)* | 7.657 (7)* | 7.537 (6)* |  |  |  | 7.781 (5)* | 8.463 (4)* |  |  | 9.102 (2) |  | 7.781 (5)* |
| 24 | 7.657 (6)* | 7.657 (6)* | 7.657 (7)* | 7.537 (6)* |  |  |  | 7.657 (6)* | 8.317 (4)* |  |  | 8.614 (2) |  | 7.657 (6)* |
| 25 | 7.657 (6)* | 7.657 (6)* | 7.657 (7)* | 7.537 (7)* |  |  |  | 7.657 (6)* | 8.317 (4)* |  |  | 8.614 (2) |  | 7.657 (6)* |
| 26 | 7.537 (7)* | 7.537 (7)* |  | 7.537 (7)* |  |  |  | 7.537 (7)* | 8.317 (4)* |  |  | 8.614 (2) |  | 7.537 (7)* |
| 27 | 7.537 (7)* | 7.537 (7)* |  | 7.537 (7)* |  |  |  | 7.537 (7)* | 7.781 (5)* |  |  | 8.463 (2) |  | 7.537 (7)* |
| 28 | 7.537 (7)* | 7.537 (7)* |  |  |  |  |  | 7.537 (7)* | 7.781 (5)* |  |  | 8.463 (2) |  | 7.537 (7)* |
| 29 |  |  |  |  |  |  |  |  | 7.781 (5)* |  |  | 8.463 (2) |  |  |
| 30 |  |  |  |  |  |  |  |  | 7.657 (6)* |  |  | 8.463 (2) |  |  |
| 31 |  |  |  |  |  |  |  |  | 7.657 (6)* |  |  | 8.463 (2) |  |  |
| 32 |  |  |  |  |  |  |  |  | 7.657 (6)* |  |  | **8.463 (2)** |  |  |
| 33 |  |  |  |  |  |  |  |  | 7.537 (7)* |  |  |  |  |  |
| 34 |  |  |  |  |  |  |  |  | 7.537 (7)* |  |  |  |  |  |
| 35 |  |  |  |  |  |  |  |  | 7.537 (7)* |  |  |  |  |  |
| 36 |  |  |  |  |  |  |  |  | 7.537 (7)* |  |  |  |  |  |


## Global-only pass ladder GO / GOF (2026-11-28, build `D4G` `d0c064d2`)

`RELION_D4_LADDER_GLOBAL=1` keeps every update on the **order-2 grid** and adds passes instead of entering local
search: stage S searches A+S-2 levels finer than the coarse order, the finest step halves per stage
(S2 = native 7.5 deg, S4 = 1.875 deg, S6 = 0.469 deg, S8 = 0.117 deg). The native fine-enough test and the
convergence counters are applied on the finest pass; the last joined iteration keeps the stage. GO = ladder only,
GOF = GO + both auto flags. Forks from the native trunk it003 (HA/RIB: `native-trunk3`, run the same session).

| run | own updates | max stage reached | finest step (deg) | wall_own_s | vs same-session native | fsc0143_A | fsc05_A | 0.10 A gate (cont / trunk) |
|---|---|---|---|---|---|---|---|---|
| bg/GO | 19 | 6 | 0.469 | 155.1 | +17.1% | 3.288 | 3.838 | FAIL / FAIL |
| bg/GOF | 11 | 6 | 0.469 | 105.6 | -20.3% | 3.250 | 3.837 | FAIL / FAIL |
| ha/GO | 11 | 4 | 1.875 | 864.3 | -34.5% | 5.364 | 6.966 | FAIL / FAIL |
| ha/GOF | 6 | 4 | 1.875 | 577.4 | -56.2% | 5.383 | 7.004 | FAIL / FAIL |
| rib/GO | 29 | 7 | 0.234 | 2555.4 | +82.3% | 4.249 | 6.208 | FAIL / FAIL |
| rib/GOF | 12 | 7 | 0.234 | 1279.7 | -8.7% | 4.239 | 6.426 | FAIL / FAIL |
| ha/native-trunk3 | 16 | - | 1.875 | 1425.0 | +0.0% | 4.789 | 6.226 | - |
| rib/native-trunk3 | 28 | - | - | 1570.7 | +0.0% | 3.779 | 4.802 | - |

- **The global-only ladder is a null result on all three specimens.** It deepens as designed (BG and RIB reach
  stage 6/7, HA stops at stage 4 where `finest 1.875 < 0.75 x acc_rot 2.6` fires), never enters local search and
  keeps the stage to the last joined iteration, but every run lands 0.24-1.39 A worse at 0.143 and 0.34-1.61 A
  worse at 0.5 than its native reference, far outside the 0.10 A gate.
- **Finer global sampling does not substitute for local refinement.** RIB is the clearest case: `acc_rot` plateaus
  at ~0.54 deg (finest step 0.234 deg, i.e. well inside the sampling), resolution stops improving at 8.4-8.5 A from
  it027 on, and the run still spends 3 extra passes per update (stage 7: 2.5-6.0 M deep leaves, 240 s aggregate
  leaf time) to reach 6.208 A at 0.5 vs native 4.802 A. The extra passes only sharpen the *sampling*, they do not
  give the E-step the local prior that concentrates mass on the current pose.
- HA is the cheapest negative: it never leaves stage 4, finishes 34-56% sooner than the same-session native trunk,
  and still loses 0.59-0.61 A at 0.143 and 0.71-0.78 A at 0.5 (6.966 / 7.004 A, outside the 6.22-6.29 A band that native `cont` (6.2555),
  `native-trunk` (6.2458) and `native-trunk3` (6.2259) all sit in).
- Auto flags do not rescue it (GOF is uniformly worse or equal at 0.5 and always shorter, i.e. `--auto_ignore_angles`
  ends the run early at the same deep stages).
- **Restart/build evidence:** the stage>=6 crash of the first build (`runs/D4/global/l2/g_s6`: `D4L ERROR part_id= 5
  child_level= 4 parents= 20 children= 160 leaves= 528 expected 552`) is fixed at `d0c064d2` (fresh intermediate
  containers per pass for S>=5); `runs/D4/global/l2b` re-checks stages 4-8 on the G2 fixture: all arms EXIT_CODE 0,
  self-test 50 907 orientations / 0 mismatches, `pdeep_leaves` > 0 for every stage >= 5, and g_s4f is bitwise
  identical to the D4L `l_s4` poses (median/p90/max angular difference 0.0000 deg, 200/200 particles).
- Per-run stage tables (iter, stage, finest, event, p3/p4/pdeep leaves, pdeep_ms, wall per update) are in
  `runs/D4/global/{bg,ha,rib}_{GO,GOF}_stages.md`; the joined table with gates is `runs/D4/global/SUMMARY.md`.

## Key finding: map resolution at the switch does not predict final quality

RIB, last global update before the switch to local search (res = half1 `rlnCurrentResolution`; Δ0.5 vs `cont`):

| arm | last global it | res (Å) | mean angular change | Δ0.5 (Å) | 0.5 gate |
|---|---|---|---|---|---|
| native (`cont`) | it18 | 9.277 | 4.03° | +0.000 | pass |
| F | it9 | 9.648 | 5.46° | +0.239 | **FAIL** |
| p3g | it15 | 8.463 | — | +0.177 | **FAIL** |
| PLF | it11 | 9.277 | 4.90° | +0.223 | **FAIL** |
| PL | it21 | 9.102 | — | +0.008 | **PASS**, +57% wall |

- p3g's map at the switch is **better** than native's (8.463 vs 9.277 Å) and it still fails the 0.5 gate.
- PLF's map is **identical** to native's at the switch (9.277 Å) and it fails by +0.223 Å.
- Every strategy that shortened the global phase failed the 0.5 gate on HA/RIB; only PL, which ran **more** global updates than native (last global it21 vs it18), passed RIB — at +57% wall.
- No D4 default candidate.

**FP3 on HA and RIB (2026-11-28) does not change that.** Both converged early under `--auto_ignore_angles`: HA after 7 own updates (it003→it010, schedule `2223334455`, vs native 13) and RIB after 13 (it003→it016, `2223333444555677`, vs native 25). Both fail the 0.5 crossing against every reference — HA **6.358 Å** (+0.103 vs `cont`, +0.123 vs `native-trunk2`, +0.136 vs the frozen baseline; it is **outside** the historical HA 6.22–6.29 Å band), RIB **5.105 Å** (+0.292 / +0.302 / +0.294) — while the 0.143 crossing passes everywhere (HA 4.746 Å, RIB 3.842 Å). Pass 3 ran (D4P3 active through it010 HA, it016 RIB) but cannot compensate for ending 6 (HA) and 12 (RIB) updates early (HA keeps only 3 global updates, it4–it6, then 4 local, it7–it10). Wall vs `cont`: +28.0% (HA) and −15.5% (RIB); against `native-trunk2` (same session) +2.0% (HA) and −33.0% (RIB) — the HA wall is the pass-3 cost (≈1.9× the trunk2 per-update time), the RIB saving is the shorter trajectory.

## Why: the global step has no memory of the previous pose

Code anchors (baseline observations, `opt/int3`):

- In global search a particle's next pose depends only on the **shared state** — the two half-map references, `sigma2_noise`/SSNR, the dataset-wide `pdf_direction` histogram (replaced every M-step: `my_mu = 0` in auto-refine, `ml_optimiser.cpp` ~5429–5532), `sigma2_offset` and the current resolution / image size — plus the particle's own offset, which centres the translation grid (`acc_ml_optimiser_impl.h` ~159–210).
- The previous angles are **not** an input without an orientation prior (`pdf = pdf_direction[idir]`, `acc_ml_optimiser_impl.h` ~2146); the grid is re-perturbed every iteration (`resetRandomlyPerturbedSampling`, `ml_optimiser.cpp` ~4200).
- FSC measures half-to-half agreement, not pose correctness; the halves are joined below 40 Å (`joinTwoHalvesAtLowResolution`), so consistent mis-assignments are not penalised by the FSC.
- The step into local search sets sigma = 2 × step (`sigma2_rot = 2*2*step^2`) → a ~±10° window. Particles in the wrong region at the switch are frozen there.
- **Movers** are particles with an unresolved global assignment (>10° from native): native floor RIB 1.45% / HA 1.1%; F leaves 12.7% / 20.3%. The mover arms recover only part of that, so the global phase itself is the lever.
- More global rounds let every particle re-choose its region against an improved reference: native RIB it9–14 (still order 2) is flat in resolution (13.0–13.4 Å) while mean angular change keeps falling (7.9° → 6.9°). A flat FSC there does not mean the poses have settled.

## Next step (planned, lead)

Measure the fraction of particles still jumping >30° between updates at each strategy's last global update, against the native floor, **offline** from the saved STARs. Candidate criterion for leaving global search.

## Regenerating

```bash
cd /opt/relion-opt-tools/testbed
# per-run table (64 runs; ladder and GO/GOF runs add --log-kv D4L)
python3 tools/refine_report.py table runs/D4/pass3b/bg2/cnf-1 \
    --md runs/D4/reports/bg/tables/pass3b_bg2_cnf-1.md \
    --json runs/D4/reports/bg/tables/pass3b_bg2_cnf-1.json
python3 tools/refine_report.py table runs/D4/ladder/bg/PL-v --log-kv D4L \
    --md runs/D4/reports/bg/tables/ladder_bg_PL-v.md --json runs/D4/reports/bg/tables/ladder_bg_PL-v.json
#   driven by reports/_make_tables.sh (31 BG + 17 HA + 16 RIB)
# per-specimen comparison
python3 tools/refine_report.py compare native-cnf1=runs/D4/pass3b/bg2/cnf-1 ... \
    --from-iter 3 --md runs/D4/reports/bg/compare.md --json runs/D4/reports/bg/compare.json
#   driven by reports/_make_compare.sh (same form for ha and rib)
# FSC overlays
python3 tools/refine_report.py fsc --diff --title "D4 BG: refinement strategies (corrected FSC, final)" \
    native=runs/D4/pass3b/bg2/cnf-1 p3g=runs/D4/pass3b/bg2/p3g-1 ... \
    --svg runs/D4/reports/bg/fsc_strategies.svg --md runs/D4/reports/bg/fsc_strategies.md
#   driven by reports/_make_fsc.sh (15 calls: 3 x {strategies, native floor, evo native-cont/F/PL})
# resolution side-by-side tables
python3 reports/res_by_iter.py --from-iter 3
# global-only campaign: per-run stage tables and the joined gate table
python3 runs/D4/global/make_stages.py    # -> runs/D4/global/<sp>_<arm>_stages.md
python3 runs/D4/global/summarize.py      # -> runs/D4/global/SUMMARY.md
```

- `table` reports `ang_deg` as the ladder **stage's** finest angular step (`360/(6·2^(hp+A+S−2))`, S2 = native), not the nominal order-2 step; the tool was fixed for this, so ladder rows read as they actually search.
- `compare` wall columns: `wall_own_s` from the checkpoint rewrite (or it000) to the final joined model, **excluding** fork start-up (`startup_s`, launch → checkpoint rewrite); `wall_from_K_vs_first` is Δ vs the first run in the call.
- All 64 `table`, 3 `compare` and 15 `fsc` calls exited 0 (`reports/_logs/`).
