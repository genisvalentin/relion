# D4 Arm FL Campaign Report: Native Global Phase + `--auto_resol_angles --auto_ignore_angles` in Local Search Only

## 1. Provenance & Protocol

- **Build**: `builds/D4M2` (`source.sha` `504013701fe84f33243e9c91a7c9791c16508a53`; `sha256sum -c executables.sha256` verified `OK` in every arm's `exe_check.txt`). With no `RELION_D4_*` environment variables set (`env.txt` empty in all 7 runs), `builds/D4M2` executes unmodified native head behaviour.
- **Harness**: `src/wt/D4M2/tests/d4p3_fork.sh` on `wp/D4-mover2`:
  - `3f0fc1d4` (committed before launching): generalized `d4p3_fork.sh` prefix symlinking and `run_combined.log` slicing to multi-digit `CKPT_IT >= 10` (`g = 10, 11, 18`) and chained `--continue` forks (`N2 -> FL`).
  - `dbd45fca` (landed from lead after `bg/FL` and during `bg/FL-2` attempt 1): added `ac_online` column to `tools/runmon.sh` and battery refusal (`exit 3` when `/sys/class/power_supply/AC/online != 1`). `bg/FL-2` was cleanly re-run on `dbd45fca` (see §7 Anomalies).
- **Locks & Offline Discipline**: Every timed run held `/tmp/relion-opt-build-or-bench.lock` + `gpu_lock.sh` (`GPU_LOCK_ALLOW_BUSY` unset; `ALLOW_BATTERY` unset); scoring held `/tmp/relion-opt-build-or-bench.lock` (`SCORE_LOCK=1`); all offline `d4_trace.py`/NumPy analyses ran under `/tmp/relion-opt-build-or-bench.lock` at `nice -n 19`.
- **Arms**:
  - **N2**: `--continue` from trunk `it003` (`runs/D4/pass3b/bg2/trunk`, `runs/D4/pass3c/ha/trunk`, `runs/D4/pass3c/rib/trunk`), no `RELION_*` env, native `CONT_FLAGS` (`n3/j4`, `--preread_images` on BG only).
  - **FL** (`FL`, `FL-2`): `--continue` from `N2`'s last global update `g` (`run_it010` on BG, `run_it011` on HA, `run_it018` on RIB; verified `order(g) < 4` and `order(g+1) == 4`), adding `--auto_resol_angles --auto_ignore_angles` to `CONT_FLAGS`, no `RELION_*` env.

---

## 2. Schedule, Wall & Quality Summary

- **Last global update `g` in N2 (`order < 4`)**:
  - **BG**: `g = 10` (`N2` total from `it003` = `132.8 s`; prefix `it004..it010` = `44.0 s`; **N2 suffix from `it010` = `88.2 s`** by both `model.star` and `optimiser.star` mtimes).
  - **HA**: `g = 11` (`N2` total from `it003` = `1243.5 s`; prefix `it004..it011` = `667.0 s`; **N2 suffix from `it011` = `576.1 s`** by both `model.star` and `optimiser.star` mtimes).
  - **RIB**: `g = 18` (`N2` total from `it003` = `1450.5 s`; prefix `it004..it018` = `758.5 s`; **N2 suffix from `it018` = `691.5 s`** by `model.star` mtimes, `691.4 s` by `optimiser.star` mtimes).

| specimen | run | fork from | updates (from it01) | last ckpt | schedule | wall from it003 s | vs N2 total | suffix from it`g` s | vs N2 suffix(`g`) | 0.143 Å | 0.5 Å | meanFSC | vs trunk Δ0.143 / Δ0.5 / ΔmFSC | 0.10 / strict vs trunk | vs ref Δ0.143 / Δ0.5 / ΔmFSC | 0.10 / strict vs ref | HA 0.5 in 6.22–6.29 |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| BG | trunk | it000 | 20 | it020 | 22222222334455566777 | 130.0 | −2.1% | – | – | 3.010 | 3.493 | 0.4973 | +0.0000 / +0.0000 / +0.0000 | PASS / PASS | +0.0007 / −0.0003 / +0.0002 | PASS / PASS | – |
| BG | native cnf-1/2 | trunk:it003 | 20 | it020 | 22222222334455566777 | 130.1 / 130.6 | −2.0% / −1.7% | – | – | 3.010 | 3.494 | 0.4973 | −0.0003 / +0.0005 / +0.0001 | PASS / PASS | +0.0004 / +0.0003 / +0.0003 | PASS / PASS | – |
| BG | F / F-2 | trunk:it003 | 14 | it014 | 22233444556677 | 92.6 / 97.6 | −30.3% / −26.5% | – | – | 3.019 / 3.017 | 3.489 / 3.488 | 0.5004 / 0.5006 | +0.0086 / −0.0049 / +0.0032 | PASS / PASS | +0.0092 / −0.0051 / +0.0034 | PASS / PASS | – |
| **BG** | **N2** | trunk:it003 | **20** | it020 | `22222222334455566777` | **132.8** | +0.0% | **88.2** | +0.0% | **3.010** | **3.494** | **0.4973** | −0.0003 / +0.0006 / +0.0000 | **PASS / PASS** | +0.0004 / +0.0003 / +0.0003 | **PASS / PASS** | – |
| **BG** | **FL** | N2:it010 | **18** | it018 | `222222223344555677` | **119.9** (44.0+75.9) | **−9.7%** | **75.9** | **−14.0%** | **3.010** | **3.488** | **0.5027** | −0.0006 / −0.0057 / +0.0054 | **PASS / FAIL\*** | +0.0001 / −0.0059 / +0.0057 | **PASS / FAIL\*** | – |
| **BG** | **FL-2** | N2:it010 | **18** | it018 | `222222223344555677` | **118.8** (44.0+74.8) | **−10.5%** | **74.8** | **−15.2%** | **3.010** | **3.488** | **0.5027** | −0.0004 / −0.0056 / +0.0054 | **PASS / FAIL\*** | +0.0003 / −0.0058 / +0.0056 | **PASS / FAIL\*** | – |
| HA | trunk | it000 | 16 | it016 | 2222223333344555 | 1215.7 | −2.2% | – | – | 4.767 | 6.246 | 0.0631 | +0.0000 / +0.0000 / +0.0000 | PASS / PASS | +0.0086 / +0.0231 / +0.0027 | PASS / FAIL | yes |
| HA | native cont | trunk:it003 | 16 | it016 | 2222223333344555 | 1235.4 | −0.7% | – | – | 4.773 | 6.255 | 0.0620 | +0.0053 / +0.0097 / −0.0011 | PASS / PASS | +0.0139 / +0.0328 / +0.0016 | PASS / FAIL | yes |
| HA | F | trunk:it003 | 10 | it010 | 2223334455 | 835.8 | −32.8% | – | – | 4.775 | 6.434 | 0.0592 | +0.0074 / +0.1881 / −0.0038 | FAIL / FAIL | +0.0160 / +0.2112 / −0.0011 | FAIL / FAIL | no |
| **HA** | **N2** | trunk:it003 | **16** | it016 | `2222223333344555` | **1243.5** | +0.0% | **576.1** | +0.0% | **4.777** | **6.268** | **0.0600** | +0.0101 / +0.0218 / −0.0031 | **PASS / FAIL** | +0.0187 / +0.0449 / −0.0003 | **PASS / FAIL** | **yes** |
| **HA** | **FL** | N2:it011 | **16** | it016 | `2222223333344555` | **1227.9** (667.0+560.9) | **−1.3%** | **560.9** | **−2.6%** | **4.777** | **6.269** | **0.0600** | +0.0098 / +0.0228 / −0.0031 | **PASS / FAIL** | +0.0184 / +0.0459 / −0.0004 | **PASS / FAIL** | **yes** |
| RIB | trunk | it000 | 28 | it028 | 2222222222222233334445566777 | 1740.8 | +20.0% | – | – | 3.789 | 4.792 | 0.5564 | +0.0000 / +0.0000 / +0.0000 | PASS / PASS | +0.0094 / −0.0196 / +0.0001 | PASS / PASS | – |
| RIB | native cont | trunk:it003 | 28 | it028 | 2222222222222233334445566777 | 1423.8 | −1.8% | – | – | 3.782 | 4.814 | 0.5556 | −0.0076 / +0.0216 / −0.0008 | PASS / FAIL | +0.0018 / +0.0020 / −0.0008 | PASS / PASS | – |
| RIB | F | trunk:it003 | 17 | it017 | 22233333344556677 | 1311.1 | −9.6% | – | – | 3.835 | 5.053 | 0.5272 | +0.0459 / +0.2609 / −0.0293 | FAIL / FAIL | +0.0553 / +0.2413 / −0.0292 | FAIL / FAIL | – |
| **RIB** | **N2** | trunk:it003 | **28** | it028 | `2222222222222233334445566777` | **1450.5** | +0.0% | **691.5** | +0.0% | **3.785** | **4.813** | **0.5566** | −0.0044 / +0.0208 / +0.0002 | **PASS / FAIL** | +0.0050 / +0.0013 / +0.0002 | **PASS / PASS** | – |
| **RIB** | **FL** | N2:it018 | **28** | it028 | `2222222222222233334445566777` | **1448.5** (758.5+690.0) | **−0.1%** | **690.0** | **−0.2%** | **3.785** | **4.807** | **0.5567** | −0.0048 / +0.0149 / +0.0003 | **PASS / PASS** | +0.0046 / −0.0047 / +0.0003 | **PASS / PASS** | – |

\* **Note on BG FL / FL-2 `strict` flag**: Both crossings improve or match to sub-millangstrom (`Δ0.143 = −0.0006 / −0.0004 Å` vs trunk, `+0.0001 / +0.0003 Å` vs ref; `Δ0.5 = −0.0057 / −0.0056 Å` vs trunk, `−0.0059 / −0.0058 Å` vs ref, i.e. 0.006 Å better), and `mean_fsc_60_120` **increases** from `0.4973` (`0.4970` ref) to `0.5027` (`ΔmeanFSC = +0.0054` vs trunk, `+0.0057 / +0.0056` vs ref). `relopt.artifacts.fsc_gate` evaluates two-sided `abs(delta_mean_fsc) <= 0.005`, so the positive `+0.0054..+0.0057` gain in high-shell FSC trips the upper side of `abs() <= 0.005`.

### Mechanism & Predeclared Second-Run Gate Audit

1. **Why FL saves 2 updates on BG (`18` vs `20`, local `44555677` vs `4455566777`) and 0 updates on HA (`16` vs `16`, local `44555`) and RIB (`28` vs `28`, local `4445566777`)**:
   - In `MlOptimiser::updateAngularSampling` (`src/ml_optimiser.cpp:10382-10385`), `--auto_resol_angles` requires `360 / ceil(pi * D * current_resolution) < old_rottilt_step`. Across all local orders (`order >= 4`, `old_rottilt_step <= 1.875°`), the geometric step (`2.47°–4.93°` on BG/HA/RIB) exceeds `old_rottilt_step` by 1.3–20×, so `--auto_resol_angles` is **never open in local search**.
   - Consequently, in local search FL acts solely through `--auto_ignore_angles`, which bypasses `nr_iter_wo_large_hidden_variable_changes >= 1` while keeping `nr_iter_wo_resol_gain >= 1`.
   - On **BG**, `rlnCurrentResolution` hits the current-image-size Nyquist ceiling (`4.615 Å` at `current_image_size = 202`) at `it014` (order 5). Therefore the first update at order 6 (`it016`) already has `no_resol_gain = 1` and steps down immediately (`6` instead of `66`), and order 7 (`it017, it018`) converges in 2 updates instead of 3 (`77` instead of `777`), saving 14.7 s of local E-step (`49.0 / 49.2 s` vs `63.8 s`, `−23.1%`) and `−14.0% / −15.2%` suffix wall from `it010` (net of ~2.3–3.9 s `--continue` startup).
   - On **HA** and **RIB**, `rlnCurrentResolution` gains at least one shell on the first update of every local order (`HA`: `it012` at order 4, `it014` at order 5; `RIB`: `it019` & `it020` at order 4, `it022` at order 5, `it024` at order 6, `it026` at order 7). Every local update is already held by `nr_iter_wo_resol_gain == 0` (plus `has_fine_enough_angular_sampling` at the finest order), so `--auto_ignore_angles` changes **zero** step-down or convergence decisions.
2. **Predeclared HA/RIB second-run gate**:
   - Neither `HA FL` (`16` updates = `N2`) nor `RIB FL` (`28` updates = `N2`) shortened the schedule. Because `--auto_resol_angles` and `--auto_ignore_angles` only affect step-down/convergence booleans, an unchanged schedule executes identical E/M work. `RIB FL` suffix was `690.0 s` vs `691.5 s` (`−0.2%`, noise); `HA FL` suffix was `560.9 s` vs `576.1 s` (`−2.6%`, fully accounted for by `subset.mrcs` page-cache residency in `runmon.csv`: `13.11 GB` = 100% in `FL` vs `10.83–12.86 GB` after cgroup page-cache eviction in `N2`). Neither saved algorithmic wall, so `HA FL-2` and `RIB FL-2` were not run.

---

## 3. E-Step Split

### A. From `it004` (`estep.py --from 4`; note FL has own log only from `it(g+1)`)

| specimen | arm | launcher wall s | timed updates ≥ 4 | E-step sum s | E global (order < 4) | E local (order ≥ 4) | M sum s |
|---|---|---|---|---|---|---|---|
| BG | N2 | 132.8 | 17 | 97.5 | 33.7 (7) | 63.8 (10) | 11.1 |
| BG | native cnf-1 / cnf-2 | 130.1 / 130.6 | 17 | 96.7 / 97.0 | 32.9 (7) | 63.9 / 64.2 (10) | 11.0 |
| BG | F / F-2 | 92.6 / 97.6 | 11 | 64.4 / 66.9 | 10.1 / 10.3 (2) | 54.3 / 56.6 (9) | 7.1 / 7.6 |
| HA | N2 | 1243.5 | 13 | 1028.8 | 656.6 (8) | 372.2 (5) | 9.0 |
| HA | native cont | 1235.4 | 13 | 1022.4 | 649.9 (8) | 372.5 (5) | 10.0 |
| HA | F | 835.8 | 7 | 602.6 | 296.7 (3) | 305.9 (4) | 5.2 |
| RIB | N2 | 1450.5 | 25 | 1249.7 | 717.0 (15) | 532.7 (10) | 44.0 |
| RIB | native cont | 1423.8 | 25 | 1216.2 | 685.9 (15) | 530.3 (10) | 45.4 |
| RIB | F | 1311.1 | 14 | 1114.3 | 579.2 (6) | 535.0 (8) | 25.8 |

### B. Local phase only (`estep.py --from $((g+1))`: apples-to-apples N2 local suffix vs FL)

| specimen | start `it(g+1)` | arm | suffix wall from `g` s | timed local updates | E local s | vs N2 E local | M local s |
|---|---|---|---|---|---|---|---|
| BG | it011 | N2 | 88.2 | 10 | 63.8 | +0.0% | 6.8 |
| BG | it011 | FL | 75.9 | 8 | 49.0 | **−23.2%** | 5.4 |
| BG | it011 | FL-2 | 74.8 | 8 | 49.2 | **−22.9%** | 5.4 |
| HA | it012 | N2 | 576.1 | 5 | 372.2 | +0.0% | 3.6 |
| HA | it012 | FL | 560.9 | 5 | 356.9 | −4.1% (cache residency) | 3.7 |
| RIB | it019 | N2 | 691.5 | 10 | 532.7 | +0.0% | 17.9 |
| RIB | it019 | FL | 690.0 | 10 | 527.5 | −1.0% (restart `it19` +10.9 s, warm `it20..25` −16.1 s) | 18.0 |

---

## 4. Final-Pose Disagreement (`d4_trace.py` + `fm_diag` convention, last refinement update, symmetry-aware)

| specimen (sym, N) | comparison | median dθ | >2° (% / count) | >10° (% / count) | >30° (% / count) |
|---|---|---|---|---|---|
| **BG** (D2, 4,501) | prior native floor: `trunk vs cnf` | 0.008° | 0.00% (0) | 0.00% (0) | 0.00% (0) |
| **BG** (D2, 4,501) | **new native floor: `N2 vs cnf`** | **0.007°** | **0.00% (0)** | **0.00% (0)** | **0.00% (0)** |
| **BG** (D2, 4,501) | native floor: `N2 vs trunk` | 0.008° | 0.00% (0) | 0.00% (0) | 0.00% (0) |
| **BG** (D2, 4,501) | `Arm F vs cnf` | 0.174° | 1.31% (59) | 0.36% (16) | 0.22% (10) |
| **BG** (D2, 4,501) | **`FL vs N2` (shared global prefix)** | **0.136°** | **0.02% (1)** | **0.00% (0)** | **0.00% (0)** |
| **BG** (D2, 4,501) | **`FL-2 vs N2` (shared global prefix)** | **0.136°** | **0.02% (1)** | **0.00% (0)** | **0.00% (0)** |
| **BG** (D2, 4,501) | `FL vs FL-2` (FL repeat floor) | 0.007° | 0.00% (0) | 0.00% (0) | 0.00% (0) |
| **HA** (C3, 50,000) | prior native floor: `trunk vs cont` | 0.013° | 4.09% (2047) | 1.54% (770) | 0.95% (475) |
| **HA** (C3, 50,000) | **new native floor: `N2 vs cont`** | **0.011°** | **3.13% (1564)** | **1.10% (552)** | **0.68% (342)** |
| **HA** (C3, 50,000) | native floor: `N2 vs trunk` | 0.012° | 4.03% (2015) | 1.52% (762) | 0.95% (473) |
| **HA** (C3, 50,000) | `Arm F vs cont` | 1.689° | 44.32% (22162) | 20.25% (10127) | 13.30% (6652) |
| **HA** (C3, 50,000) | **`FL vs N2` (shared global prefix)** | **0.007°** | **0.02% (8)** | **0.00% (0)** | **0.00% (0)** |
| **HA** (C3, 50,000) | `FL vs cont` | 0.011° | 3.13% (1565) | 1.10% (552) | 0.68% (342) |
| **RIB** (C1, 30,000) | prior native floor: `trunk vs cont` | 0.156° | 2.73% (818) | 1.70% (511) | 1.29% (387) |
| **RIB** (C1, 30,000) | **new native floor: `N2 vs cont`** | **0.026°** | **2.34% (703)** | **1.45% (435)** | **1.12% (336)** |
| **RIB** (C1, 30,000) | native floor: `N2 vs trunk` | 0.156° | 2.71% (812) | 1.69% (506) | 1.27% (381) |
| **RIB** (C1, 30,000) | `Arm F vs cont` | 0.632° | 23.21% (6963) | 12.67% (3800) | 9.00% (2699) |
| **RIB** (C1, 30,000) | **`FL vs N2` (shared global prefix)** | **0.008°** | **0.01% (3)** | **0.00% (0)** | **0.00% (0)** |
| **RIB** (C1, 30,000) | `FL vs cont` | 0.027° | 2.35% (705) | 1.45% (435) | 1.12% (336) |

Cross-check on final joined `run_data.star` (`FL vs N2`): BG `0.02% (1)` >2°, `0` >10°; HA `0.01% (7)` >2°, `0` >10°; RIB `0.01% (2)` >2°, `0` >10°. Confirming the earlier diagnosis, 100% of Arm F's >10°/30° pose losses (`20.25%` on HA, `12.67%` on RIB, `0.36%` on BG) came from shortening the global phase (`0.00%` >10° in `FL vs N2` on all three specimens). Notice also that `N2 vs cont` (two same-checkpoint `--continue` forks from `it003`) has a slightly tighter native repeat floor than `trunk vs cont` (`HA`: `1.10%` vs `1.54%` >10°; `RIB`: `1.45%` vs `1.70%` >10°, median `0.026°` vs `0.156°`).

---

## 5. RUNMON Summary & Regime Attribution

| run | samples (active) | `ac_online` | `sm_mhz` med (min–max) [active min] | `power_w` med (min–max) [active med] | `temp_c` med (min–max) | `reasons` seen (`value:count`) | `cpu_mhz` med (min–max) | `cg_throttled` Δus | `cg_max_events` Δ | stack residency GB med (min–max) |
|---|---|---|---|---|---|---|---|---|---|---|
| BG N2 | 14 (13) | pre-`dbd45fca` (AC: up to 29.9 W / 2160 MHz) | 2160 (210–2160) [1710] | 22.79 (1.41–29.88) [25.41] | 57 (44–58) | `0x00`:8; `0x01`:1; `0x04`:4; `0x24`:1 | 1886 (1515–2215) | 0 | 0 | N/A (`--preread_images`) |
| BG FL | 8 (7) | pre-`dbd45fca` (AC: up to 29.9 W / 2160 MHz) | 2160 (210–2160) [1980] | 17.18 (1.39–29.85) [17.90] | 54 (50–58) | `0x00`:3; `0x01`:1; `0x04`:1; `0x24`:3 | 1728 (1554–2157) | 0 | 0 | N/A (`--preread_images`) |
| BG FL-2 | 8 (7) | **1** (8/8) | 2160 (210–2160) [1980] | 12.17 (1.41–29.92) [12.32] | 55 (44–59) | `0x00`:3; `0x01`:1; `0x04`:1; `0x24`:3 | 2030 (1608–2889) | 0 | 0 | N/A (`--preread_images`) |
| HA N2 | 120 (119) | **1** (120/120) | 2085 (210–2160) [1320] | 31.12 (1.39–46.70) [31.40] | 60 (45–63) | `0x00`:49; `0x01`:1; `0x04`:67; `0x24`:3 | 1806 (1399–3197) | 0 | 0 | 12.66 (0.00–13.11) [97% of 13.11 GB] |
| HA FL | 54 (53) | **1** (54/54) | 2145 (210–2160) [1680] | 33.70 (1.41–41.68) [33.71] | 60 (51–62) | `0x00`:26; `0x01`:1; `0x04`:26; `0x24`:1 | 1907 (1274–2608) | 0 | 0 | 13.11 (9.64–13.11) [100% of 13.11 GB] |
| RIB N2 | 139 (138) | **1** (139/139) | 2160 (210–2160) [1380] | 25.17 (1.42–35.74) [25.18] | 59 (51–62) | `0x00`:86; `0x01`:1; `0x04`:41; `0x24`:11 | 2041 (748–3309) | 0 | 0 | 14.59 (0.00–15.55) [94% of 15.55 GB] |
| RIB FL | 67 (66) | **1** (67/67) | 2160 (210–2160) [1455] | 24.40 (1.38–30.92) [24.41] | 58 (51–59) | `0x00`:50; `0x01`:1; `0x04`:11; `0x24`:5 | 2053 (1427–3119) | 0 | 0 | 15.55 (0.02–15.55) [100% of 15.55 GB] |

### Regime Findings

1. **AC Power Confirmed Across All 7 Runs (Zero Battery Slowdowns, Zero `exit 3` Refusals)**:
   - Every post-`dbd45fca` run (`BG FL-2`, `HA N2`, `HA FL`, `RIB N2`, `RIB FL`) logged `ac_online = 1` on **100% of samples** (`388 / 388`), and both pre-`dbd45fca` runs (`BG N2`, `BG FL`) drew up to `29.88 / 29.85 W` at `2160 MHz` SM clock — identical to `BG FL-2` (`29.92 W`, `2160 MHz`), confirming uninterrupted AC power. No run ever refused with `exit 3`.
   - Zero cgroup CPU throttling (`cg_throttled Δus = 0`) and zero cgroup memory-max events (`cg_max_events Δ = 0`) occurred in any run.
   - Clock-event reason bitmasks seen: `0x01` (`GpuIdle`, exactly 1 sample per run at `t=0` before MPI followers allocate GPU), `0x00` (unthrottled `2160 MHz`), `0x04` (`SwPowerCap` at the ~30–35 W AC TGP limit of the RTX 2000 Ada Laptop GPU during dense coarse SGEMM in order 3 / final iteration, keeping SM clocks `1665–2145 MHz`), and occasional `0x24` (`SwPowerCap | SwThermalSlowdown` brief boost-table step).
2. **RIB & HA Fast-Regime Verification + Cold-First-Update Page-Cache Effect**:
   - **RIB N2** stayed strictly in the **fast (AC) regime** throughout:
     - Order-2 per-update walls (`it005..it014`, after `it004` restart): **`43.6, 43.6, 44.6, 44.6, 44.0, 43.0, 42.0, 41.4, 40.6, 39.4 s`** (E-step `41.0 -> 36.9 s`), matching the fast ~39–44 s AC regime and ~22% faster than `pass3c/rib/trunk`'s battery-capped slow regime (`50.8–55.3 s` on order 2).
     - Order-3 per-update walls (`it015..it018`): **`65.4, 70.9, 67.9, 67.4 s`** (E-step `62.9, 68.3, 65.3, 64.9 s`), matching the fast ~65–68 s AC regime vs `trunk`'s battery-capped `71.8–84.9 s`.
   - **Secondary within-AC effect isolated by `runmon.csv` (`subset.mrcs` page-cache residency)**:
     - Without `--preread_images`, the first continued update after scoring/postprocessing evicts part or all of `subset.mrcs` (`13.11 GB` on HA, `15.55 GB` on RIB):
       - `HA N2` started at `0.00 GB` resident (`it004 = 64.2 s` vs `47.1 s` at `it005` once `13.11 GB` resident; vs `48.2 s` in `native_cont`), and mild eviction to `10.83–12.71 GB` in `it013..final` made `HA N2`'s local suffix `15.2 s` slower than `HA FL` (`13.11 GB` = 100% resident).
       - `RIB N2` started at `0.00 GB` resident (`it004 = 60.0 s`, E-step `54.2 s` vs `41.0 s` at `it005` once `15.33 GB` resident). Likewise, `RIB N2`'s postprocessing (`10`-job `d0_inventory.py`) evicted `subset.mrcs` down to `0.02 GB` right before `RIB FL` started, inflating `RIB FL`'s first update `it019` to `56.6 s` (E-step `49.8 s`, median `7.85 GB` resident) vs `41.5 s` (E-step `38.9 s`, `14.48 GB` resident) in `RIB N2`, before `RIB FL` warmed to `15.55 GB` (100%) from `it020` onward (`39.3 s`).

---

## 6. Per-Iteration Tables (All Runs)

Full per-iteration tables (including `trunk`) are in `runs/D4/fl/iteration_tables.md` and `runs/D4/fl/{bg,ha,rib}/iteration_tables.md`. `FSC resolution` is `_rlnCurrentResolution` from `run_itNNN_half1_model.star` (`run_model.star` on `final`), which saturates at the active alignment box size and differs from final masked `relion_postprocess` resolution.

### 6.1 Beta-Galactosidase (`g = 10`)

#### BG N2 (`WALL_SECONDS = 132.8 s`; suffix from `it010` = `88.2 s`)

| iteration | FSC resolution (rlnCurrentResolution, half1 model) | healpix order | wall s | source |
|---|---|---|---|---|
| 0 | inf | 2 | 4.6 | trunk |
| 1 | 53.077 | 2 | 7.1 | trunk |
| 2 | 12.739 | 2 | 16.3 | trunk |
| 3 | 9.952 | 2 | 4.4 | trunk |
| 4 | 9.099 | 2 | 8.8 | own (includes restart start-up) |
| 5 | 9.367 | 2 | 5.0 | own |
| 6 | 9.099 | 2 | 4.9 | own |
| 7 | 8.846 | 2 | 4.9 | own |
| 8 | 9.099 | 2 | 5.0 | own |
| 9 | 7.582 | 3 | 7.1 | own |
| 10 | 7.582 | 3 | 8.5 | own |
| 11 | 6.635 | 4 | 5.1 | own |
| 12 | 6.635 | 4 | 5.3 | own |
| 13 | 4.825 | 5 | 6.6 | own |
| 14 | 4.615 | 5 | 6.4 | own |
| 15 | 4.615 | 5 | 6.6 | own |
| 16 | 4.615 | 6 | 7.1 | own |
| 17 | 4.615 | 6 | 7.0 | own |
| 18 | 4.615 | 7 | 9.8 | own |
| 19 | 4.615 | 7 | 9.8 | own |
| 20 | 4.615 | 7 | 9.7 | own |
| final | 3.747 | 7 | 14.8 | own (final joined iteration 21) |

#### BG FL (`WALL_SECONDS = 75.9 s` from `it010`) & BG FL-2 (`WALL_SECONDS = 74.8 s` from `it010`)

(Prefix rows `0–3` from `trunk` and `4–10` from `N2 prefix` are identical to BG N2 above; shown in full in `runs/D4/fl/bg/iteration_tables.md` and below.)

| iteration | FL FSC res Å | FL order | FL wall s | FL-2 FSC res Å | FL-2 order | FL-2 wall s | source |
|---|---|---|---|---|---|---|---|
| 0 | inf | 2 | 4.6 | inf | 2 | 4.6 | trunk |
| 1 | 53.077 | 2 | 7.1 | 53.077 | 2 | 7.1 | trunk |
| 2 | 12.739 | 2 | 16.3 | 12.739 | 2 | 16.3 | trunk |
| 3 | 9.952 | 2 | 4.4 | 9.952 | 2 | 4.4 | trunk |
| 4 | 9.099 | 2 | 8.8 | 9.099 | 2 | 8.8 | N2 prefix |
| 5 | 9.367 | 2 | 5.0 | 9.367 | 2 | 5.0 | N2 prefix |
| 6 | 9.099 | 2 | 4.9 | 9.099 | 2 | 4.9 | N2 prefix |
| 7 | 8.846 | 2 | 4.9 | 8.846 | 2 | 4.9 | N2 prefix |
| 8 | 9.099 | 2 | 5.0 | 9.099 | 2 | 5.0 | N2 prefix |
| 9 | 7.582 | 3 | 7.1 | 7.582 | 3 | 7.1 | N2 prefix |
| 10 | 7.582 | 3 | 8.5 | 7.582 | 3 | 8.5 | N2 prefix |
| 11 | 6.635 | 4 | 9.0 | 6.635 | 4 | 7.4 | own (includes restart start-up) |
| 12 | 6.635 | 4 | 5.3 | 6.635 | 4 | 5.3 | own |
| 13 | 4.825 | 5 | 6.6 | 4.825 | 5 | 6.7 | own |
| 14 | 4.615 | 5 | 6.4 | 4.615 | 5 | 6.4 | own |
| 15 | 4.615 | 5 | 6.6 | 4.615 | 5 | 6.7 | own |
| 16 | 4.615 | 6 | 7.0 | 4.615 | 6 | 7.1 | own |
| 17 | 4.615 | 7 | 9.9 | 4.615 | 7 | 9.9 | own |
| 18 | 4.615 | 7 | 9.8 | 4.615 | 7 | 9.8 | own |
| final | 3.703 | 7 | 15.0 | 3.703 | 7 | 15.1 | own (final joined iteration 19) |

### 6.2 Hemagglutinin HA-50K (`g = 11`)

#### HA N2 (`WALL_SECONDS = 1243.5 s`; suffix from `it011` = `576.1 s`) & HA FL (`WALL_SECONDS = 560.9 s` from `it011`)

| iteration | N2 FSC res Å | N2 order | N2 wall s | N2 source | FL FSC res Å | FL order | FL wall s | FL source |
|---|---|---|---|---|---|---|---|---|
| 0 | inf | 2 | 4.6 | trunk | inf | 2 | 4.6 | trunk |
| 1 | 30.487 | 2 | 99.4 | trunk | 30.487 | 2 | 99.4 | trunk |
| 2 | 16.768 | 2 | 43.5 | trunk | 16.768 | 2 | 43.5 | trunk |
| 3 | 9.864 | 2 | 53.6 | trunk | 9.864 | 2 | 53.6 | trunk |
| 4 | 9.064 | 2 | 64.2 | own (restart) | 9.064 | 2 | 64.2 | N2 prefix |
| 5 | 8.825 | 2 | 47.1 | own | 8.825 | 2 | 47.1 | N2 prefix |
| 6 | 8.825 | 2 | 46.9 | own | 8.825 | 2 | 46.9 | N2 prefix |
| 7 | 8.384 | 3 | 83.8 | own | 8.384 | 3 | 83.8 | N2 prefix |
| 8 | 8.180 | 3 | 108.0 | own | 8.180 | 3 | 108.0 | N2 prefix |
| 9 | 8.180 | 3 | 106.2 | own | 8.180 | 3 | 106.2 | N2 prefix |
| 10 | 8.180 | 3 | 105.6 | own | 8.180 | 3 | 105.6 | N2 prefix |
| 11 | 8.180 | 3 | 105.1 | own | 8.180 | 3 | 105.1 | N2 prefix |
| 12 | 7.799 | 4 | 52.5 | own | 7.799 | 4 | 57.0 | own (restart) |
| 13 | 7.985 | 4 | 57.5 | own | 7.985 | 4 | 52.9 | own |
| 14 | 7.799 | 5 | 90.1 | own | 7.799 | 5 | 88.4 | own |
| 15 | 7.985 | 5 | 90.2 | own | 7.985 | 5 | 85.2 | own |
| 16 | 7.985 | 5 | 87.1 | own | 7.985 | 5 | 81.5 | own |
| final | 6.210 | 5 | 198.8 | own (final 17) | 6.210 | 5 | 195.6 | own (final 17) |

### 6.3 Ribosome RIB-30K (`g = 18`)

#### RIB N2 (`WALL_SECONDS = 1450.5 s`; suffix from `it018` = `691.5 s`) & RIB FL (`WALL_SECONDS = 690.0 s` from `it018`)

| iteration | N2 FSC res Å | N2 order | N2 wall s | N2 source | FL FSC res Å | FL order | FL wall s | FL source |
|---|---|---|---|---|---|---|---|---|
| 0 | inf | 2 | 7.2 | trunk | inf | 2 | 7.2 | trunk |
| 1 | 60.300 | 2 | 102.8 | trunk | 60.300 | 2 | 102.8 | trunk |
| 2 | 21.927 | 2 | 121.4 | trunk | 21.927 | 2 | 121.4 | trunk |
| 3 | 17.229 | 2 | 49.9 | trunk | 17.229 | 2 | 49.9 | trunk |
| 4 | 15.561 | 2 | 60.0 | own (restart) | 15.561 | 2 | 60.0 | N2 prefix |
| 5 | 14.618 | 2 | 43.6 | own | 14.618 | 2 | 43.6 | N2 prefix |
| 6 | 14.188 | 2 | 43.6 | own | 14.188 | 2 | 43.6 | N2 prefix |
| 7 | 13.400 | 2 | 44.6 | own | 13.400 | 2 | 44.6 | N2 prefix |
| 8 | 13.038 | 2 | 44.6 | own | 13.038 | 2 | 44.6 | N2 prefix |
| 9 | 13.038 | 2 | 44.0 | own | 13.038 | 2 | 44.0 | N2 prefix |
| 10 | 13.400 | 2 | 43.0 | own | 13.400 | 2 | 43.0 | N2 prefix |
| 11 | 13.038 | 2 | 42.0 | own | 13.038 | 2 | 42.0 | N2 prefix |
| 12 | 12.695 | 2 | 41.4 | own | 12.695 | 2 | 41.4 | N2 prefix |
| 13 | 12.695 | 2 | 40.6 | own | 12.695 | 2 | 40.6 | N2 prefix |
| 14 | 13.400 | 2 | 39.4 | own | 13.400 | 2 | 39.4 | N2 prefix |
| 15 | 9.459 | 3 | 65.4 | own | 9.459 | 3 | 65.4 | N2 prefix |
| 16 | 9.459 | 3 | 70.9 | own | 9.459 | 3 | 70.9 | N2 prefix |
| 17 | 9.277 | 3 | 67.9 | own | 9.277 | 3 | 67.9 | N2 prefix |
| 18 | 9.277 | 3 | 67.4 | own | 9.277 | 3 | 67.4 | N2 prefix |
| 19 | 8.463 | 4 | 41.5 | own | 8.463 | 4 | 56.6 | own (restart + cold stack) |
| 20 | 8.317 | 4 | 42.8 | own | 8.317 | 4 | 39.3 | own |
| 21 | 8.317 | 4 | 42.4 | own | 8.317 | 4 | 40.0 | own |
| 22 | 7.781 | 5 | 43.4 | own | 7.781 | 5 | 40.8 | own |
| 23 | 7.781 | 5 | 47.5 | own | 7.781 | 5 | 45.6 | own |
| 24 | 7.657 | 6 | 52.9 | own | 7.657 | 6 | 50.5 | own |
| 25 | 7.657 | 6 | 52.5 | own | 7.657 | 6 | 50.4 | own |
| 26 | 7.537 | 7 | 79.4 | own | 7.537 | 7 | 78.8 | own |
| 27 | 7.537 | 7 | 78.9 | own | 7.537 | 7 | 78.8 | own |
| 28 | 7.537 | 7 | 78.4 | own | 7.537 | 7 | 77.6 | own |
| final | 4.467 | 7 | 131.8 | own (final 29) | 4.467 | 7 | 131.3 | own (final 29) |

---

## 7. Anomalies & Cleanup Manifest

- **Harness mid-flight edit during first `bg/FL-2` attempt**: At `2026-11-26T22:43:56Z`, the first `bg/FL-2` attempt finished its MPI refinement cleanly (`WALL_SECONDS 76.2`, `EXIT_CODE 0`, on AC: up to `29.86 W`, `2160 MHz`), then hit a bash open-file-offset syntax error (`d4p3_fork.sh: line 32: syntax error near unexpected token ')'`) because commit `dbd45fca` modified `d4p3_fork.sh` and `tools/runmon.sh` on disk while `bg/FL-2` was running. `bg/FL-2` was removed and cleanly re-run on `dbd45fca` (`WALL_SECONDS 74.8`, `ac_online = 1` on 8/8 samples; `76.2 s` and `74.8 s` agree to 1.4 s).
- **Host load at run start (`HOST_LOADAVG` / `TOP_CPU` from `gpu_lock.sh`)**: All runs executed with exclusive bench + GPU locks (`TOP_CPU` showed only idle `0.1% nsys` daemon + `0.0%` init; elevated 1-min loadavg at start of sequential runs reflects the just-completed `d0_inventory.py --jobs 10` scoring of the preceding run): `bg/N2` `0.72`, `bg/FL` `5.88`, `bg/FL-2` `1.60`, `ha/N2` `0.48`, `ha/FL` `6.66`, `rib/N2` `1.29`, `rib/FL` `6.62`.
- **Per-iteration `.mrc` cleanup**: After FL scoring and trace verification for each specimen, `runs/D4/fl/cleanup.sh` removed **520** per-iteration `.mrc` files/symlinks and `inventory/*/pp/*.mrc` files (manifest in `runs/D4/fl/deleted_files.txt`). All `*.star` files, final maps (`run_class001.mrc`, `run_half{1,2}_class001_unfil.mrc`), `run/pp/`, `inventory/trajectory.{json,md}`, and `runmon.csv` are preserved.

## 8. Artifact Paths

- **Campaign root**: `/opt/relion-opt-tools/testbed/runs/D4/fl/`
  - `REPORT.md`, `summary.md`, `iteration_tables.md`, `deleted_files.txt`
  - Scripts: `run_fl.sh`, `fl_summary.py`, `fl_iter_table.py`, `fl_runmon.py`, `fl_diag.py`, `fl_analyze.sh`, `cleanup.sh`
  - Specimen dirs: `bg/{N2,FL,FL-2}`, `ha/{N2,FL}`, `rib/{N2,FL}`, each with `summary.md`, `iteration_tables.md`, `estep.md`, `runmon_summary.md`, `d4_lines.txt`, `harness_rows.md`, and per-arm `runmon.csv`, `run.log`, `run_combined.log`, `exe_check.txt`, `inventory/`, `run/pp/`
  - Pose traces & floor diagnostics: `trace/{bg,ha,rib}_{N2,FL}*.{npz,json,log}` and `trace/{bg,ha,rib}_diag.md`
- **Harness commit (`wp/D4-mover2`)**: `3f0fc1d4` (followed by lead commit `dbd45fca`) in `/opt/relion-opt-tools/testbed/src/wt/D4M2/tests/d4p3_fork.sh`
