# D4 step 1 — posterior-mode trace analysis

trace `/opt/relion-opt-tools/testbed/runs/D4/smoke/on/trace`, run `/opt/relion-opt-tools/testbed/runs/D4/smoke/on/out`, sym C1. Script `tests/d4_modes.py` (predeclared questions in its docstring).

## Join checks (trace final pose vs run_itNNN_data.star)

| it | n trace | n star | cc | nr_dir × nr_psi × nr_trans | pose match (<0.01°) | max Δ (°) | nsig match | A2 path frac |
|---|---|---|---|---|---|---|---|---|
| 1 | 1000 | 1000 | 0 | 768×48×21 | 1.0000 | 7.54e-05 | 1.0000 | 0.00 |

## Q1 — competing-mode mass at u vs jump (>30°) at u+1

| u→u+1 | n | jumps | jump rate | AUROC comp_dir_mass | AUROC 1−top | AUROC eff_dirs | AUROC far_dir_mass | AUROC comp_or_mass | jumpers near comp dir (<15°) | shuffled null | median dist to comp (°) |
|---|---|---|---|---|---|---|---|---|---|---|---|

### Jump rate by decile of comp_dir_mass(u) (equal-count groups; range of comp mass in brackets)

| u→u+1 | D1 | D2 | D3 | D4 | D5 | D6 | D7 | D8 | D9 | D10 |
|---|---|---|---|---|---|---|---|---|---|---|

## Q2 — population summaries per update

| u | n | cc | mean comp | median comp | frac comp>0.1 | frac comp>0.3 | mean far mass | median top dir mass | median eff dirs | median nsig |
|---|---|---|---|---|---|---|---|---|---|---|
| 1 | 1000 | 0 | 0.0561 | 0.0007 | 0.1850 | 0.0670 | 0.0605 | 0.9987 | 1.01 | 2 |

## Q3 — pass-2 share of per-particle E-step (host wall, trace overhead excluded)

| u | n timed | pass2 / (pass1+pass2) | mean pass1 (ms) | mean pass2 (ms) | mean FT/CTF (ms) | mean storeWS (ms) | mean trace overhead (ms) |
|---|---|---|---|---|---|---|---|
| 1 | 1000 | 0.383 | 6.871 | 4.271 | 2.656 | 1.154 | 2.900 |

## Gate

Qualifying pairs (jump rate ≥ 2%): none; AUROC(comp_dir_mass): . Pooled AUROC over qualifying pairs: .

**Verdict (predeclared rule: AUROC ≥ 0.7 on every qualifying pair): grid noise**
