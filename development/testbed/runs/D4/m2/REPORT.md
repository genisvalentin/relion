# D4 M2 / MG2 Campaign: `--auto_resol_angles --auto_ignore_angles` + Mover Design M2 (+ Gated Pass 3)

## 1. Setup & Verification

- **Build**: `/opt/relion-opt-tools/testbed/builds/D4M2` (`source.sha` = `504013701fe84f33243e9c91a7c9791c16508a53`; `sha256sum -c executables.sha256` OK before campaign and in every arm's `exe_check.txt`).
- **Harness**: `/opt/relion-opt-tools/testbed/src/wt/D4M2/tests/d4p3_fork.sh` on branch `wp/D4-mover2` @ `be2e1380` (`git diff 50401370 HEAD -- src` empty; source untouched). Launcher: `runs/D4/m2/run_m2.sh`.
- **Locks & CPU etiquette**: Every timed `--continue` fork acquired `/tmp/relion-opt-build-or-bench.lock` and `/opt/relion-opt-tools/testbed/gpu_lock.sh` with `GPU_LOCK_ALLOW_BUSY` unset. Postprocessing/inventory scoring held `/tmp/relion-opt-build-or-bench.lock` via `SCORE_LOCK=1`. All offline Python/NumPy analyses (`d4_trace.py`, `m2_diag.py`, `m2_mover_breakdown.py`, `d4m2_check.py`, gate checks) and `.mrc` cleanup ran at `nice -n 19` under `/tmp/relion-opt-build-or-bench.lock` strictly between timed chains.
- **Arms** (`--continue` from trunk `run_it003_optimiser.star`, n3/j4, `--auto_resol_angles --auto_ignore_angles` on continue command, timed, uninstrumented):
  - **M2**: `RELION_D4_MOVER2=1` (defaults: `FACTOR=6`, mixed updates `k, k+1` at first local order `L=4`, pass A at frozen order `L-1=3` NOPRIOR).
  - **MG2**: `RELION_D4_MOVER2=1,RELION_D4_PASS3=1,RELION_D4_PASS3_FROM=4,RELION_D4_PASS3_GATE=resol`.
- **Execution order**: `bg:M2`, `bg:MG2`, `bg:M2-2`, `bg:MG2-2` → `ha:M2`, `ha:MG2` → `rib:M2`, `rib:MG2`.
- **Second HA/RIB runs**: **Not run** (predeclared rule: run second repeat only for arms that pass quality AND save wall vs native `cont`; all four HA and RIB arms failed the 0.10 Å FSC 0.5 gate).

---

## 2. Summary of Schedule, Suffix Wall & Final-Map Quality

Suffix wall = launcher `WALL_SECONDS` from restart at `it003` through the final joined iteration. Updates = regular map updates from `it001` (`last ckpt`). Native comparators: BG mean of `cnf-1` (130.1 s) and `cnf-2` (130.6 s) = **130.3 s**; HA `pass3c/ha/cont` = **1235.4 s**; RIB `pass3c/rib/cont` = **1423.8 s**. Arm F comparators (`runs/D4/fm/`): BG mean of `F` (92.6 s) and `F-2` (97.6 s) = **95.1 s**; HA `F` = **835.8 s**; RIB `F` = **1311.1 s**.

| specimen | run | updates (from it01) | last ckpt | schedule | suffix wall s | vs native cont | vs F | 0.143 Å | 0.5 Å | meanFSC | vs trunk Δ0.143 / Δ0.5 / ΔmFSC | 0.10 / strict vs trunk | vs ref Δ0.143 / Δ0.5 / ΔmFSC | 0.10 / strict vs ref | HA 0.5 in 6.22–6.29 |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| BG | trunk | 20 | run_it020 | `22222222334455566777` | 130.0 | −0.3% | +36.7% | 3.010 | 3.493 | 0.4973 | +0.0000 / +0.0000 / +0.0000 | PASS / PASS | +0.0007 / −0.0003 / +0.0002 | PASS / PASS | — |
| BG | native cnf-1/2 | 20 | run_it020 | `22222222334455566777` | 130.1 / 130.6 (130.3) | 0.0% | +37.1% | 3.010 | 3.494 | 0.4973 | −0.0003 / +0.0005 / +0.0001 | PASS / PASS | +0.0004 / +0.0002 / +0.0003 | PASS / PASS | — |
| BG | F / F-2 | 14 | run_it014 | `22233444556677` | 92.6 / 97.6 (95.1) | −29.0% / −25.1% | −2.6% / +2.6% | 3.019 / 3.017 | 3.489 / 3.488 | 0.5004 / 0.5006 | +0.0086 / −0.0049 / +0.0032 (F) | PASS / PASS | +0.0092 / −0.0051 / +0.0034 (F) | PASS / PASS | — |
| **BG** | **M2** | **14** | `run_it014` | `22233444556677` | **94.6** | **−27.4%** | **−0.5%** | **3.018** | **3.487** | **0.5005** | +0.0075 / −0.0062 / +0.0033 | **PASS / PASS** | +0.0081 / −0.0065 / +0.0035 | **PASS / PASS** | — |
| **BG** | **MG2** | **14** | `run_it014` | `22233444556677` | **93.4** | **−28.3%** | **−1.8%** | **3.018** | **3.487** | **0.5005** | +0.0074 / −0.0062 / +0.0033 | **PASS / PASS** | +0.0081 / −0.0064 / +0.0035 | **PASS / PASS** | — |
| **BG** | **M2-2** | **14** | `run_it014` | `22233444556677` | **94.0** | **−27.9%** | **−1.2%** | **3.018** | **3.487** | **0.5005** | +0.0076 / −0.0059 / +0.0033 | **PASS / PASS** | +0.0083 / −0.0062 / +0.0035 | **PASS / PASS** | — |
| **BG** | **MG2-2** | **14** | `run_it014` | `22233444556677` | **94.1** | **−27.8%** | **−1.1%** | **3.018** | **3.487** | **0.5005** | +0.0075 / −0.0061 / +0.0032 | **PASS / PASS** | +0.0082 / −0.0063 / +0.0034 | **PASS / PASS** | — |
| HA | trunk | 16 | run_it016 | `2222223333344555` | 1215.7 | −1.6% | +45.5% | 4.767 | 6.246 | 0.0631 | +0.0000 / +0.0000 / +0.0000 | PASS / PASS | +0.0086 / +0.0231 / +0.0027 | PASS / FAIL | yes |
| HA | native cont | 16 | run_it016 | `2222223333344555` | 1235.4 | 0.0% | +47.8% | 4.773 | 6.255 | 0.0620 | +0.0053 / +0.0097 / −0.0011 | PASS / PASS | +0.0139 / +0.0328 / +0.0016 | PASS / FAIL | yes |
| HA | F | 10 | run_it010 | `2223334455` | 835.8 | −32.3% | 0.0% | 4.775 | **6.434** | 0.0592 | +0.0074 / **+0.1881** / −0.0038 | **FAIL / FAIL** | +0.0160 / **+0.2112** / −0.0011 | **FAIL / FAIL** | **no** |
| **HA** | **M2** | **11** | `run_it011` | `22233344555` | **905.2** | **−26.7%** | **+8.3%** | **4.730** | **6.406** | **0.0554** | −0.0375 / **+0.1606** / −0.0076 | **FAIL / FAIL** | −0.0288 / **+0.1837** / −0.0049 | **FAIL / FAIL** | **no** |
| **HA** | **MG2** | **11** | `run_it011` | `22233344555` | **900.7** | **−27.1%** | **+7.8%** | **4.729** | **6.407** | **0.0564** | −0.0386 / **+0.1613** / −0.0066 | **FAIL / FAIL** | −0.0299 / **+0.1844** / −0.0039 | **FAIL / FAIL** | **no** |
| RIB | trunk | 28 | run_it028 | `2222222222222233334445566777` | 1740.8 | +22.3% | +32.8% | 3.789 | 4.792 | 0.5564 | +0.0000 / +0.0000 / +0.0000 | PASS / PASS | +0.0094 / −0.0196 / +0.0001 | PASS / PASS | — |
| RIB | native cont | 28 | run_it028 | `2222222222222233334445566777` | 1423.8 | 0.0% | +8.6% | 3.782 | 4.814 | 0.5556 | −0.0076 / +0.0216 / −0.0008 | PASS / FAIL | +0.0018 / +0.0020 / −0.0008 | PASS / PASS | — |
| RIB | F | 17 | run_it017 | `22233333344556677` | 1311.1 | −7.9% | 0.0% | 3.835 | **5.053** | 0.5272 | +0.0459 / **+0.2609** / −0.0293 | **FAIL / FAIL** | +0.0553 / **+0.2413** / −0.0292 | **FAIL / FAIL** | — |
| **RIB** | **M2** | **17** | `run_it017` | `22233333344556677` | **1290.2** | **−9.4%** | **−1.6%** | **3.836** | **5.051** | **0.5283** | +0.0471 / **+0.2591** / −0.0282 | **FAIL / FAIL** | +0.0565 / **+0.2395** / −0.0281 | **FAIL / FAIL** | — |
| **RIB** | **MG2** | **17** | `run_it017` | `22233333344556677` | **1139.2** | **−20.0%** | **−13.1%** | **3.835** | **5.046** | **0.5287** | +0.0459 / **+0.2535** / −0.0278 | **FAIL / FAIL** | +0.0553 / **+0.2340** / −0.0277 | **FAIL / FAIL** | — |

Frozen references:
- BG (`/opt/relion-opt-tools/testbed/runs/INT3/verify-default-1/default/run`): 0.143 = `3.0098 Å`, 0.5 = `3.4937 Å`, meanFSC = `0.4970`.
- HA (`/opt/relion-opt-tools/testbed/runs/EMPIAR-10097/baseline-50k-r1`): 0.143 = `4.7588 Å`, 0.5 = `6.2227 Å`, meanFSC = `0.0603`.
- RIB (`/opt/relion-opt-tools/testbed/runs/EMPIAR-10028/baseline-30k-r1`): 0.143 = `3.7799 Å`, 0.5 = `4.8118 Å`, meanFSC = `0.5564`.

**Key findings on schedule, wall & quality:**
- **BG**: M2 (mean `94.3 s`, `−27.7%` vs native) and MG2 (mean `93.8 s`, `−28.1%` vs native) remove the ~+6 s local E-step overhead seen in the superseded order-L mover design (`M`/`MG` were `100.7–102.6 s`) and match arm `F` (`92.6 s` idle / `95.1 s` mean) within noise, passing strict and 0.10 Å gates on all four runs.
- **HA**: Both M2 (`905.2 s`) and MG2 (`900.7 s`) run one extra order-5 update vs `F` (`it009` half1 resolution `7.799 Å` vs `7.985 Å` in `F`, resetting the no-gain counter for one iteration → 11 updates `22233344555` vs `F`'s 10 `2223334455`). Final 0.143 improves slightly (`4.730 / 4.729 Å`), but the 0.5 crossing stays degraded at **`6.406 / 6.407 Å`** (`+0.161 Å` vs trunk, `+0.184 Å` vs ref, outside the `6.22–6.29 Å` native span → **FAIL**).
- **RIB**: Both M2 (`1290.2 s`) and MG2 (`1139.2 s`) run the exact 17-update schedule of `F` (`22233333344556677`). In MG2, `PASS3_GATE=resol` turns **on** at global order-3 updates `it006–it009` and in pass A (`passA_gate=on`) of mixed updates `it010–it011` while staying **off** in native local searches (`it010–it017`). Even with pass 3 active at order 3 and in pass A, RIB's 0.5 crossing remains **`5.051 Å` (M2) / `5.046 Å` (MG2)** vs `4.814 Å` native (`+0.259 / +0.254 Å` vs trunk, `+0.240 / +0.234 Å` vs ref → **FAIL**).

---

## 3. Predeclared Final-Pose Prediction Test

**Predeclared prediction (lead):** *On HA and RIB, M2 recovers at most ~25% of the particles that F leaves >10° from their native final pose.*

Traces generated via `src/wt/HARNESS/tests/d4_trace.py` (`runs/D4/m2/trace/{bg,ha,rib}_{M2,MG2}[-2].{npz,json,md}`) and compared against `runs/D4/fm/trace/{bg,ha,rib}_{F,trunk,cnf|cont}.npz` using `m2_diag.py` and `m2_mover_breakdown.py` (symmetry-aware angular distance at the last regular update, matching `fm_diag.py`).

### 3.1 Final-pose disagreement summary

| specimen (sym) | comparison | N | median dθ | >2° (% / count) | >10° (% / count) | >30° (% / count) |
|---|---|---|---|---|---|---|
| **BG (D2)** | native floor (`trunk` vs `cnf`) | 4,501 | 0.008° | 0.00% (0) | **0.00%** (0) | 0.00% (0) |
| BG (D2) | `F` vs `cnf` | 4,501 | 0.174° | 1.31% (59) | **0.36%** (16) | 0.22% (10) |
| BG (D2) | `M2` vs `cnf` | 4,501 | 0.175° | 1.33% (60) | **0.33%** (15) | 0.22% (10) |
| BG (D2) | `MG2` vs `cnf` | 4,501 | 0.175° | 1.31% (59) | **0.33%** (15) | 0.22% (10) |
| BG (D2) | `M2-2` vs `cnf` | 4,501 | 0.175° | 1.33% (60) | **0.33%** (15) | 0.22% (10) |
| BG (D2) | `MG2-2` vs `cnf` | 4,501 | 0.175° | 1.31% (59) | **0.33%** (15) | 0.22% (10) |
| BG (D2) | `M2` / `MG2` / `-2` vs `F` | 4,501 | 0.012° | 0.11% (5) | **0.02%** (1) | 0.00% (0) |
| **HA (C3)** | native floor (`trunk` vs `cont`) | 50,000 | 0.013° | 4.09% (2,047) | **1.54%** (770) | 0.95% (475) |
| HA (C3) | `F` vs `cont` | 50,000 | 1.689° | 44.32% (22,162) | **20.25%** (10,127) | 13.30% (6,652) |
| HA (C3) | `M2` vs `cont` | 50,000 | 1.643° | 43.44% (21,721) | **19.78%** (9,892) | 12.95% (6,474) |
| HA (C3) | `MG2` vs `cont` | 50,000 | 1.643° | 43.44% (21,718) | **19.79%** (9,894) | 12.94% (6,469) |
| HA (C3) | `M2` vs `F` | 50,000 | 0.570° | 6.07% (3,033) | **2.82%** (1,411) | 1.90% (950) |
| HA (C3) | `MG2` vs `F` | 50,000 | 0.570° | 6.02% (3,009) | **2.82%** (1,411) | 1.90% (952) |
| **RIB (C1)** | native floor (`trunk` vs `cont`) | 30,000 | 0.156° | 2.73% (818) | **1.70%** (511) | 1.29% (387) |
| RIB (C1) | `F` vs `cont` | 30,000 | 0.632° | 23.21% (6,963) | **12.67%** (3,800) | 9.00% (2,699) |
| RIB (C1) | `M2` vs `cont` | 30,000 | 0.631° | 23.04% (6,911) | **12.40%** (3,721) | 8.79% (2,636) |
| RIB (C1) | `MG2` vs `cont` | 30,000 | 0.586° | 23.19% (6,956) | **12.69%** (3,808) | 9.14% (2,742) |
| RIB (C1) | `M2` vs `F` | 30,000 | 0.156° | 2.86% (858) | **1.47%** (440) | 1.25% (374) |
| RIB (C1) | `MG2` vs `F` | 30,000 | 0.203° | 7.20% (2,160) | **4.50%** (1,351) | 3.69% (1,106) |

### 3.2 Recovery of F's `>10°` cohort vs Predeclared Prediction

| specimen | arm | F `>10°` cohort | F `>10°` flagged as M2 mover (`k ∪ k+1`) | F `>10°` brought `≤10°` in arm (gross recovery) | from M2 movers / non-movers | F `≤10°` that became `>10°` in arm | arm total `>10°` vs native | net reduction of F `>10°` | vs `≤ ~25%` prediction |
|---|---|---|---|---|---|---|---|---|---|
| BG | M2 / MG2 / `-2` | 16 (0.36%) | 4 / 16 (25.00%) | **1 / 16 (6.25%)** | 1 / 0 | 0 | 15 (0.33%) | +1 (**+6.25%**) | consistent |
| **HA** | **M2** | **10,127** (20.25%) | 2,591 / 10,127 (25.59%) | **655 / 10,127 (6.47%)** | 578 (22.31% of movers) / 77 | 420 | 9,892 (19.78%) | +235 (**+2.32%**) | **CONFIRMED (`6.47% ≤ 25%`)** |
| **HA** | **MG2** | **10,127** (20.25%) | 2,590 / 10,127 (25.58%) | **651 / 10,127 (6.43%)** | 578 (22.32% of movers) / 73 | 418 | 9,894 (19.79%) | +233 (**+2.30%**) | **CONFIRMED (`6.43% ≤ 25%`)** |
| **RIB** | **M2** | **3,800** (12.67%) | 1,003 / 3,800 (26.39%) | **103 / 3,800 (2.71%)** | 93 (9.27% of movers) / 10 | 24 | 3,721 (12.40%) | +79 (**+2.08%**) | **CONFIRMED (`2.71% ≤ 25%`)** |
| **RIB** | **MG2** | **3,800** (12.67%) | 1,058 / 3,800 (27.84%) | **245 / 3,800 (6.45%)** | 133 (12.57% of movers) / 112 | 253 | 3,808 (12.69%) | −8 (**−0.21%**) | **CONFIRMED (`6.45% ≤ 25%`)** |

**Why recovery is ~3–6.5% (well below the ~25% ceiling):**
1. **Coverage bound (~26%)**: ~73–74% of F's `>10°` particles had already settled into a wrong mode before `k-1`, so only `25.6%` (HA) and `26.4–27.8%` (RIB) are ever flagged as movers at `k` or `k+1` (`k+1` movers are almost entirely a subset of `k`'s movers: `1,665/1,682` on HA M2, `587/590` on RIB M2, `662/662` on RIB MG2).
2. **Conditional recovery among movers (~9–22%)**: even among the flagged movers re-searched globally at order 3 in `k, k+1`, only `22.3%` on HA and `9.3%` (M2) / `12.6%` (MG2) on RIB land within `10°` of native `cont` at the end, while `418–420` (HA) and `24–253` (RIB) previously `≤10°` particles drift `>10°`, leaving net `>10°` reductions of `+2.3%` (HA) and `+2.1% / −0.2%` (RIB).

---

## 4. E-Step Global / Local Split (`estep.py --from 4`)

Global = `healpix_order < 4`, local = `healpix_order >= 4`; sums over timed updates `≥ it004` (excludes untimed final joined iteration). `pass-3 s /8` divides summed follower thread `pass3_ms` by 8 worker threads (`2 followers × j4`).

| specimen | arm | launcher wall s | timed updates ≥ 4 | E-step sum s | E global s (n) | E local s (n) | M sum s | pass-3 thread-s | pass-3 s /8 | pass-3 share of E (all / global / local) |
|---|---|---|---|---|---|---|---|---|---|---|
| BG | M2 | 94.6 | 11 | 66.2 | 11.7 (2) | 54.5 (9) | 7.3 | 0.0 | 0.0 | 0.0% / 0.0% / 0.0% |
| BG | MG2 | 93.4 | 11 | 65.4 | 11.4 (2) | 54.0 (9) | 7.1 | 0.0 | 0.0 | 0.0% / 0.0% / 0.0% |
| BG | M2-2 | 94.0 | 11 | 65.9 | 11.8 (2) | 54.0 (9) | 7.1 | 0.0 | 0.0 | 0.0% / 0.0% / 0.0% |
| BG | MG2-2 | 94.1 | 11 | 65.7 | 11.7 (2) | 53.9 (9) | 7.2 | 0.0 | 0.0 | 0.0% / 0.0% / 0.0% |
| BG | F / F-2 | 92.6 / 97.6 | 11 | 64.4 / 66.9 | 10.1 / 10.3 (2) | 54.3 / 56.6 (9) | 7.1 / 7.6 | 0.0 | 0.0 | 0.0% / 0.0% / 0.0% |
| BG | native cnf-1/2 | 130.1 / 130.6 | 17 | 96.7 / 97.0 | 32.9 / 32.9 (7) | 63.9 / 64.2 (10) | 11.0 / 11.0 | 0.0 | 0.0 | 0.0% / 0.0% / 0.0% |
| HA | M2 | 905.2 | 8 | 672.6 | 271.4 (3) | 401.2 (5) | 4.9 | 0.0 | 0.0 | 0.0% / 0.0% / 0.0% |
| HA | MG2 | 900.7 | 8 | 667.0 | 264.7 (3) | 402.3 (5) | 5.0 | 0.0 | 0.0 | 0.0% / 0.0% / 0.0% |
| HA | F | 835.8 | 7 | 602.6 | 296.7 (3) | 305.9 (4) | 5.2 | 0.0 | 0.0 | 0.0% / 0.0% / 0.0% |
| HA | native cont | 1235.4 | 13 | 1022.4 | 649.9 (8) | 372.5 (5) | 10.0 | 0.0 | 0.0 | 0.0% / 0.0% / 0.0% |
| RIB | M2 | 1290.2 | 14 | 1104.4 | 580.2 (6) | 524.2 (8) | 24.6 | 0.0 | 0.0 | 0.0% / 0.0% / 0.0% |
| RIB | MG2 | 1139.2 | 14 | 965.1 | 542.1 (6) | 423.0 (8) | 25.2 | 409.4 | 51.2 | 5.3% / 9.3% / 0.1% |
| RIB | F | 1311.1 | 14 | 1114.3 | 579.2 (6) | 535.0 (8) | 25.8 | 0.0 | 0.0 | 0.0% / 0.0% / 0.0% |
| RIB | native cont | 1423.8 | 25 | 1216.2 | 685.9 (15) | 530.3 (10) | 45.4 | 0.0 | 0.0 | 0.0% / 0.0% / 0.0% |

---

## 5. Mover M2 Stats, Frozen Checksums & D4P3 Gate Lines

`d4m2_check.py` passed (`fails=0`, `rebuild check equal=1`, `unknown_history=0`, STAR mover sets equal to recomputed sets and log counts) on all 8 runs. `d4m2_gate_check.py` passed (`0` mismatches) on all 4 `MG2` runs, and `d4m_gate_check.py` matched every regular update (`yes`; on the final joined iteration `run_sampling.star` is written without `_itNNN_`, so the script's fallback to the trunk's `run_itNNN_sampling.star` shows the expected final-row mismatch noted in `runs/D4/mover2/REPORT.md`, while the logged final `fine=0.234375` / `0.9375` and `gate=off` are exact). Full raw lines are in `runs/D4/m2/{bg,ha,rib}/d4_lines.txt`.

### 5.1 D4M2 Mixed-Update Summary Table

| specimen | run | `k` (switch) | update (`mixed`) | thr (°) | movers (`%`) | `passA_s` (thread-s) | `passB_s` (thread-s) | `pdfdir_dropped` / `dropped_w` | coarse px `native/passA` | half1 `pdf_fnv` | half2 `pdf_fnv` | `grid_fnv` (both halves) | `perturb` |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| BG | M2 | 6 | 6 (1) | 11.25 | 18 (0.40%) | 0.08 | 26.55 | 18 / 17.9969 | 60 / 60 | `101d278df8e61fd5` | `3c9254d6a1b0abe1` | `d2656f939177c761` | `-0.27097731828689575` |
| BG | M2 | 6 | 7 (2) | 11.25 | 4 (0.09%) | 0.02 | 30.50 | 4 / 3.9989 | 118 / 60 | `101d278df8e61fd5` | `3c9254d6a1b0abe1` | `d2656f939177c761` | `0.067212879657745361` |
| BG | MG2 | 6 | 6 (1) | 11.25 | 18 (0.40%) | 0.07 | 26.47 | 18 / 17.9969 | 60 / 60 | `ca6b38457e7c8a21` | `d2513db1f75a986b` | `d2656f939177c761` | `-0.27097731828689575` |
| BG | MG2 | 6 | 7 (2) | 11.25 | 4 (0.09%) | 0.02 | 30.16 | 4 / 3.9989 | 118 / 60 | `ca6b38457e7c8a21` | `d2513db1f75a986b` | `d2656f939177c761` | `0.067212879657745361` |
| BG | M2-2 | 6 | 6 (1) | 11.25 | 18 (0.40%) | 0.07 | 26.59 | 18 / 17.9969 | 60 / 60 | `3be9c99506fbaedb` | `0c9606512adce57b` | `d2656f939177c761` | `-0.27097731828689575` |
| BG | M2-2 | 6 | 7 (2) | 11.25 | 4 (0.09%) | 0.02 | 30.11 | 4 / 3.9989 | 118 / 60 | `3be9c99506fbaedb` | `0c9606512adce57b` | `d2656f939177c761` | `0.067212879657745361` |
| BG | MG2-2 | 6 | 6 (1) | 11.25 | 18 (0.40%) | 0.08 | 26.42 | 18 / 17.9969 | 60 / 60 | `74f34ad96893fb81` | `0e0c9a756ac5524a` | `d2656f939177c761` | `-0.27097731828689575` |
| BG | MG2-2 | 6 | 7 (2) | 11.25 | 4 (0.09%) | 0.02 | 30.05 | 4 / 3.9989 | 118 / 60 | `74f34ad96893fb81` | `0e0c9a756ac5524a` | `d2656f939177c761` | `0.067212879657745361` |
| HA | M2 | 7 | 7 (1) | 11.25 | 6,006 (12.01%) | 72.01 | 361.47 | 6006 / 6001.5641 | 70 / 70 | `42cdedd66a7ed240` | `4c8334e277217791` | `1ff98a15dc98dee7` | `0.067212879657745361` |
| HA | M2 | 7 | 8 (2) | 11.25 | 1,682 (3.36%) | 18.22 | 400.02 | 1682 / 1680.8856 | 138 / 70 | `42cdedd66a7ed240` | `4c8334e277217791` | `1ff98a15dc98dee7` | `0.36895424127578735` |
| HA | MG2 | 7 | 7 (1) | 11.25 | 6,007 (12.01%) | 72.85 | 361.41 | 6007 / 6002.5663 | 70 / 70 | `932de6832e655ecb` | `afb8df0d5f324038` | `1ff98a15dc98dee7` | `0.067212879657745361` |
| HA | MG2 | 7 | 8 (2) | 11.25 | 1,689 (3.38%) | 18.07 | 399.11 | 1689 / 1687.8755 | 138 / 70 | `932de6832e655ecb` | `afb8df0d5f324038` | `1ff98a15dc98dee7` | `0.36895424127578735` |
| RIB | M2 | 10 | 10 (1) | 11.25 | 1,186 (3.95%) | 17.66 | 239.98 | 1186 / 1185.4200 | 50 / 50 | `b13a5dd759a1e9e6` | `e350d4afd8beb19e` | `7df771d0aca386d4` | `0.241993248462677` |
| RIB | M2 | 10 | 11 (2) | 11.25 | 590 (1.97%) | 7.66 | 252.18 | 590 / 589.7635 | 100 / 50 | `b13a5dd759a1e9e6` | `e350d4afd8beb19e` | `7df771d0aca386d4` | `-0.31160667538642883` |
| RIB | MG2 | 10 | 10 (1) | 11.25 | 1,297 (4.32%) | 22.41 | 253.35 | 1297 / 1296.4688 | 50 / 50 | `159f7ed3b39e2a79` | `9c7acd1f2585f511` | `7df771d0aca386d4` | `0.241993248462677` |
| RIB | MG2 | 10 | 11 (2) | 11.25 | 662 (2.21%) | 9.39 | 258.24 | 662 / 661.7518 | 100 / 50 | `159f7ed3b39e2a79` | `9c7acd1f2585f511` | `7df771d0aca386d4` | `-0.31160667538642883` |

In every run, `pdf_fnv` and `grid_fnv` are identical between `mixed=1` and `mixed=2` within each half, confirming that the frozen order-3 `pdf_direction` and grid parameters are preserved unchanged across both mixed updates. Pass-A geometry:
- BG (`D2`, `pdf_n=192`): `order=3 psi_step=7.5 offset_step=1.8257269769999982 offset_range=4.043` (`passA_dirs=192 passA_psi=48 passA_trans=13`).
- HA (`C3`, `pdf_n=248`): `order=3 psi_step=7.5 offset_step=2.62 offset_range=6.55` (`passA_dirs=248 passA_psi=48 passA_trans=21`).
- RIB (`C1`, `pdf_n=768`): `order=3 psi_step=7.5 offset_step=2.68 offset_range=6.7` (`passA_dirs=768 passA_psi=48 passA_trans=21`).

### 5.2 D4P3 & D4M2P3 Gate Lines (`MG2` arms)

- **BG `MG2` & `MG2-2`**:
  - Native `D4P3` **off** at every update `it4..15`: `req = 5.625, 4.44444, 4.44444, 3.87097, 3.78947, 3.78947, 2.74809, 2.74809, 2.62774 (×4)` vs `fine = 3.75 (it4–5), 1.875 (it6–8), 0.9375 (it9–10), 0.46875 (it11–12), 0.234375 (it13–15)` (`active=0` throughout).
  - Pass-A `D4M2P3` **off** at both mixed updates: `it6 req=4.44444 fine=3.75`, `it7 req=3.87097 fine=3.75`.
- **HA `MG2`**:
  - Native `D4P3` **off** at every update `it4..12`: `req = 6.2069 (it4), 5.45455 (it5), 5.14286 (it6–7), 4.93151 (it8), 5.07042 (it9), 4.93151 (it10), 5.07042 (it11–12)` vs `fine = 3.75 (it4–6), 1.875 (it7–8), 0.9375 (it9–12)` (`active=0` throughout).
  - Pass-A `D4M2P3` **off** at both mixed updates: `it7 req=5.14286 fine=3.75`, `it8 req=4.93151 fine=3.75`.
- **RIB `MG2`** (pass 3 engages at order 3 from `it006` and in pass A of mixed updates `it010–011`):
  - `it4` (order 3): `gate=off req=5.45455 fine=3.75` (`active=0`)
  - `it5` (order 3): `gate=off req=3.91304 fine=3.75` (`active=0`)
  - `it6` (order 3): `gate=on req=3.39623 fine=3.75` → `active=1 parents=41957 children=335656 pass3_ms=102817.6 particles=30000 leaves=862400 sig2=107800`
  - `it7` (order 3): `gate=on req=3 fine=3.75` → `active=1 parents=37375 children=299000 pass3_ms=101884.5 particles=30000 leaves=628336 sig2=78542`
  - `it8` (order 3): `gate=on req=2.95082 fine=3.75` → `active=1 parents=36432 children=291456 pass3_ms=100836.4 particles=30000 leaves=538232 sig2=67279`
  - `it9` (order 3): `gate=on req=2.88 fine=3.75` → `active=1 parents=36076 children=288608 pass3_ms=99496.1 particles=30000 leaves=530504 sig2=66313`
  - `it10` (mixed=1, native order 4 / pass A order 3): native `D4P3 gate=off req=2.88 fine=1.875`; **`D4M2P3 passA_gate=on req=2.88 fine=3.75`** → `active=1 parents=2454 children=19632 pass3_ms=3123.1 particles=1297 leaves=53736 sig2=6717` (only the 1,297 pass-A movers run pass 3)
  - `it11` (mixed=2, native order 4 / pass A order 3): native `D4P3 gate=off req=2.68657 fine=1.875`; **`D4M2P3 passA_gate=on req=2.68657 fine=3.75`** → `active=1 parents=1207 children=9656 pass3_ms=1193.4 particles=662 leaves=23328 sig2=2916` (only the 662 pass-A movers run pass 3)
  - `it12..18` (orders 5–7 + final): `gate=off` (`req = 2.68657, 2.5, 2.5, 2.46575 ×4` vs `fine = 0.9375, 0.46875, 0.234375`; `active=0`).

---

## 6. Per-Iteration Tables

Full standalone tables (including `trunk` and `F`) are in `runs/D4/m2/iteration_tables.md` and `runs/D4/m2/{bg,ha,rib}/iteration_tables.md`. Columns: `iteration | FSC resolution (rlnCurrentResolution, half1 model star) | healpix order | wall s | source` (rows 0–3 from trunk; final row `rlnCurrentResolution` from `run_model.star`; first continued row `it4` includes MPI/data restart start-up).

### 6.1 Beta-Galactosidase (`bg/M2`, `bg/MG2`, `bg/M2-2`, `bg/MG2-2`)

#### `bg/M2` (`WALL_SECONDS 94.6`, sum of own rows `94.3 s`)

| iteration | FSC resolution (rlnCurrentResolution, half1 model star) | healpix order | wall s | source |
|---|---|---|---|---|
| 0 | inf | 2 | 4.6 | trunk |
| 1 | 53.077 | 2 | 7.1 | trunk |
| 2 | 12.739 | 2 | 16.3 | trunk |
| 3 | 9.952 | 2 | 4.4 | trunk |
| 4 | 7.767 | 3 | 8.7 | own |
| 5 | 7.767 | 3 | 7.4 | own |
| 6 | 6.776 | 4 | 5.2 | own |
| 7 | 6.635 | 4 | 5.6 | own |
| 8 | 6.635 | 4 | 5.5 | own |
| 9 | 4.825 | 5 | 6.7 | own |
| 10 | 4.825 | 5 | 6.4 | own |
| 11 | 4.615 | 6 | 6.9 | own |
| 12 | 4.615 | 6 | 7.1 | own |
| 13 | 4.615 | 7 | 9.8 | own |
| 14 | 4.615 | 7 | 9.7 | own |
| final | 3.747 | 7 | 15.1 | own (final joined iteration 15) |

#### `bg/MG2` (`WALL_SECONDS 93.4`, sum of own rows `93.1 s`)

| iteration | FSC resolution (rlnCurrentResolution, half1 model star) | healpix order | wall s | source |
|---|---|---|---|---|
| 0 | inf | 2 | 4.6 | trunk |
| 1 | 53.077 | 2 | 7.1 | trunk |
| 2 | 12.739 | 2 | 16.3 | trunk |
| 3 | 9.952 | 2 | 4.4 | trunk |
| 4 | 7.767 | 3 | 8.7 | own |
| 5 | 7.767 | 3 | 7.1 | own |
| 6 | 6.776 | 4 | 5.1 | own |
| 7 | 6.635 | 4 | 5.5 | own |
| 8 | 6.635 | 4 | 5.5 | own |
| 9 | 4.825 | 5 | 6.5 | own |
| 10 | 4.825 | 5 | 6.4 | own |
| 11 | 4.615 | 6 | 6.8 | own |
| 12 | 4.615 | 6 | 7.0 | own |
| 13 | 4.615 | 7 | 9.8 | own |
| 14 | 4.615 | 7 | 9.7 | own |
| final | 3.747 | 7 | 14.9 | own (final joined iteration 15) |

#### `bg/M2-2` (`WALL_SECONDS 94.0`, sum of own rows `93.7 s`)

| iteration | FSC resolution (rlnCurrentResolution, half1 model star) | healpix order | wall s | source |
|---|---|---|---|---|
| 0 | inf | 2 | 4.6 | trunk |
| 1 | 53.077 | 2 | 7.1 | trunk |
| 2 | 12.739 | 2 | 16.3 | trunk |
| 3 | 9.952 | 2 | 4.4 | trunk |
| 4 | 7.767 | 3 | 8.6 | own |
| 5 | 7.767 | 3 | 7.6 | own |
| 6 | 6.776 | 4 | 5.2 | own |
| 7 | 6.635 | 4 | 5.5 | own |
| 8 | 6.635 | 4 | 5.5 | own |
| 9 | 4.825 | 5 | 6.5 | own |
| 10 | 4.825 | 5 | 6.4 | own |
| 11 | 4.615 | 6 | 6.9 | own |
| 12 | 4.615 | 6 | 7.1 | own |
| 13 | 4.615 | 7 | 9.7 | own |
| 14 | 4.615 | 7 | 9.8 | own |
| final | 3.747 | 7 | 15.0 | own (final joined iteration 15) |

#### `bg/MG2-2` (`WALL_SECONDS 94.1`, sum of own rows `93.8 s`)

| iteration | FSC resolution (rlnCurrentResolution, half1 model star) | healpix order | wall s | source |
|---|---|---|---|---|
| 0 | inf | 2 | 4.6 | trunk |
| 1 | 53.077 | 2 | 7.1 | trunk |
| 2 | 12.739 | 2 | 16.3 | trunk |
| 3 | 9.952 | 2 | 4.4 | trunk |
| 4 | 7.767 | 3 | 8.9 | own |
| 5 | 7.767 | 3 | 7.4 | own |
| 6 | 6.776 | 4 | 5.2 | own |
| 7 | 6.635 | 4 | 5.6 | own |
| 8 | 6.635 | 4 | 5.5 | own |
| 9 | 4.825 | 5 | 6.5 | own |
| 10 | 4.825 | 5 | 6.4 | own |
| 11 | 4.615 | 6 | 6.9 | own |
| 12 | 4.615 | 6 | 7.0 | own |
| 13 | 4.615 | 7 | 9.8 | own |
| 14 | 4.615 | 7 | 9.8 | own |
| final | 3.747 | 7 | 15.0 | own (final joined iteration 15) |

### 6.2 Influenza Hemagglutinin (`ha/M2`, `ha/MG2`)

#### `ha/M2` (`WALL_SECONDS 905.2`, sum of own rows `904.9 s`)

| iteration | FSC resolution (rlnCurrentResolution, half1 model star) | healpix order | wall s | source |
|---|---|---|---|---|
| 0 | inf | 2 | 4.6 | trunk |
| 1 | 30.487 | 2 | 99.4 | trunk |
| 2 | 16.768 | 2 | 43.5 | trunk |
| 3 | 9.864 | 2 | 53.6 | trunk |
| 4 | 8.599 | 3 | 95.7 | own |
| 5 | 8.180 | 3 | 92.3 | own |
| 6 | 8.180 | 3 | 88.6 | own |
| 7 | 7.799 | 4 | 60.6 | own |
| 8 | 7.985 | 4 | 58.1 | own |
| 9 | 7.799 | 5 | 101.3 | own |
| 10 | 7.985 | 5 | 95.7 | own |
| 11 | 7.985 | 5 | 90.0 | own |
| final | 6.097 | 5 | 222.6 | own (final joined iteration 12) |

#### `ha/MG2` (`WALL_SECONDS 900.7`, sum of own rows `900.3 s`)

| iteration | FSC resolution (rlnCurrentResolution, half1 model star) | healpix order | wall s | source |
|---|---|---|---|---|
| 0 | inf | 2 | 4.6 | trunk |
| 1 | 30.487 | 2 | 99.4 | trunk |
| 2 | 16.768 | 2 | 43.5 | trunk |
| 3 | 9.864 | 2 | 53.6 | trunk |
| 4 | 8.599 | 3 | 89.6 | own |
| 5 | 8.180 | 3 | 92.5 | own |
| 6 | 8.180 | 3 | 88.3 | own |
| 7 | 7.799 | 4 | 60.7 | own |
| 8 | 7.985 | 4 | 58.0 | own |
| 9 | 7.799 | 5 | 101.9 | own |
| 10 | 7.985 | 5 | 95.9 | own |
| 11 | 7.985 | 5 | 90.5 | own |
| final | 6.097 | 5 | 223.0 | own (final joined iteration 12) |

### 6.3 Plasmodium 80S Ribosome (`rib/M2`, `rib/MG2`)

#### `rib/M2` (`WALL_SECONDS 1290.2`, sum of own rows `1289.6 s`)

| iteration | FSC resolution (rlnCurrentResolution, half1 model star) | healpix order | wall s | source |
|---|---|---|---|---|
| 0 | inf | 2 | 7.2 | trunk |
| 1 | 60.300 | 2 | 102.8 | trunk |
| 2 | 21.927 | 2 | 121.4 | trunk |
| 3 | 17.229 | 2 | 49.9 | trunk |
| 4 | 12.369 | 3 | 142.2 | own |
| 5 | 10.720 | 3 | 92.4 | own |
| 6 | 10.264 | 3 | 91.6 | own |
| 7 | 9.845 | 3 | 91.8 | own |
| 8 | 9.648 | 3 | 90.4 | own |
| 9 | 9.648 | 3 | 90.3 | own |
| 10 | 8.463 | 4 | 57.3 | own |
| 11 | 8.463 | 4 | 56.9 | own |
| 12 | 7.908 | 5 | 56.9 | own |
| 13 | 8.176 | 5 | 68.6 | own |
| 14 | 7.781 | 6 | 64.1 | own |
| 15 | 7.781 | 6 | 63.6 | own |
| 16 | 7.781 | 7 | 89.0 | own |
| 17 | 7.781 | 7 | 89.0 | own |
| final | 4.551 | 7 | 145.6 | own (final joined iteration 18) |

#### `rib/MG2` (`WALL_SECONDS 1139.2`, sum of own rows `1138.7 s`)

| iteration | FSC resolution (rlnCurrentResolution, half1 model star) | healpix order | wall s | source |
|---|---|---|---|---|
| 0 | inf | 2 | 7.2 | trunk |
| 1 | 60.300 | 2 | 102.8 | trunk |
| 2 | 21.927 | 2 | 121.4 | trunk |
| 3 | 17.229 | 2 | 49.9 | trunk |
| 4 | 12.369 | 3 | 139.6 | own |
| 5 | 10.720 | 3 | 76.9 | own |
| 6 | 9.459 | 3 | 87.1 | own |
| 7 | 9.277 | 3 | 86.2 | own |
| 8 | 9.102 | 3 | 85.8 | own |
| 9 | 9.102 | 3 | 85.1 | own |
| 10 | 8.463 | 4 | 43.9 | own |
| 11 | 8.463 | 4 | 42.5 | own |
| 12 | 7.908 | 5 | 43.5 | own |
| 13 | 7.908 | 5 | 55.6 | own |
| 14 | 7.781 | 6 | 51.4 | own |
| 15 | 7.781 | 6 | 50.0 | own |
| 16 | 7.781 | 7 | 79.0 | own |
| 17 | 7.781 | 7 | 78.3 | own |
| final | 4.551 | 7 | 133.8 | own (final joined iteration 18) |

---

## 7. Anomalies & Operational Notes

1. **Zero external CPU contention across all 8 timed runs**: `TOP_CPU` inside `gpu_lock.sh` recorded no competing user processes on any run (`0.1 nsys; 0.0 podman-init; 0.0 sleep`). `HOST_LOADAVG` 1-min values at start were `0.53` (`bg/M2`), `1.19` (`ha/M2`), and `2.83` (`rib/M2`); the higher 1-min values (`5.29–7.39`) on immediate back-to-back follow-on arms (`MG2`, `M2-2`, `MG2-2`) reflect exponential decay of the preceding arm's 10-process `d0_inventory.py` postprocessing job that had just finished under `SCORE_LOCK=1`.
2. **RIB `M2` vs `MG2` per-iteration wall shift (~12–15 s/update)**: Although `rib/MG2` ran pass 3 at `it006–it011` (`409.4` thread-s, `/8 = 51.2 s`), its suffix wall (`1139.2 s`) was `151.0 s` faster than `rib/M2` (`1290.2 s`). Inspecting per-update E-step times shows that `rib/M2` (like `rib/F` at `1311.1 s` and `pass3c/rib/trunk` at `1740.8 s`) ran in the ~12–15 s/update slower RIB regime (`it5 = 89.8 s`, local order 4 `54.7/54.3 s`, order 7 `86.3/86.2 s`), whereas `rib/MG2` shifted starting at `it005` (`74.4 s`, before pass 3 engaged at `it006`) into the faster per-update regime matching `pass3c/rib/cont` (local order 4 `41.4/39.9 s` vs `cont` `38.7/38.9 s`, order 7 `76.3/75.5 s` vs `cont` `76.4/76.7 s`). Do not credit that `−151 s` shift to pass 3; both `rib/M2` and `rib/MG2` fail the 0.5 FSC gate by `+0.24–0.26 Å`.
3. **HA order-5 extra update in M2/MG2**: In `ha/M2` and `ha/MG2`, `it009` (`order=5`) reached `rlnCurrentResolution = 7.799 Å` (one shell better than `7.985 Å` at `it008`), resetting `nr_iter_wo_resol_gain` to 0 and adding one order-5 update (`11` updates vs `10` in `ha/F`), accounting for ~+90 s over `ha/F` (partially offset by `ha/F` having run under external load in the `fm` campaign).
4. **Cleanup & disk**: 384 per-iteration `.mrc` files/symlinks (`run_it*.mrc` and `inventory/*/pp/*.mrc`) were deleted under the bench lock and recorded in `runs/D4/m2/deleted_files.txt` (`0` remain). All `.star` files, final maps (`run_class001.mrc`, `run_half{1,2}_class001_unfil.mrc`), `run/pp/*`, and all 32 frozen-state sidecar files (`run_it*_half{1,2}_d4m2.txt`) are preserved. `/opt` has `69 GB` free (`97%` used).

---

## 8. Artifact Paths (`/opt/relion-opt-tools/testbed/runs/D4/m2/`)

- Top-level: `REPORT.md`, `summary.md`, `iteration_tables.md`, `deleted_files.txt`, `run_m2.sh`, `m2_summary.py`, `m2_iter_table.py`, `m2_analyze.sh`, `m2_diag.py`, `m2_mover_breakdown.py`, `cleanup.sh`, `chain_{bg,ha,rib}.out`.
- Specimen dirs:
  - `bg/{M2,MG2,M2-2,MG2-2}` + `bg/{summary.md,iteration_tables.md,estep.md,d4_lines.txt,d4_checks.md,harness_rows.md}`
  - `ha/{M2,MG2}` + `ha/{summary.md,iteration_tables.md,estep.md,d4_lines.txt,d4_checks.md,harness_rows.md}`
  - `rib/{M2,MG2}` + `rib/{summary.md,iteration_tables.md,estep.md,d4_lines.txt,d4_checks.md,harness_rows.md}`
- Traces & pose-prediction diagnostics:
  - `trace/{bg_M2,bg_MG2,bg_M2-2,bg_MG2-2,ha_M2,ha_MG2,rib_M2,rib_MG2}.{npz,json,md,log}`
  - `trace/{bg,ha,rib}_diag.md`, `trace/mover_breakdown.txt`
