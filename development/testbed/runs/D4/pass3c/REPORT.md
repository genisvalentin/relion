# D4 pass 3c — delayed-onset pass-3 campaign on HA-50K and RIB-30K

Build `builds/D4P3g` (source.sha `8f58e4d8`, `sha256sum -c executables.sha256` OK). Harness: `src/wt/D4P3` @ `1723f9f6`
(only change vs 8f58e4d8: `tests/d4p3_fork.sh` fixture selection by env — MASK/ANGPIX/PROJ/POSTPROC/CONT_FLAGS; BG
defaults unchanged; src untouched). Chain `run_c.sh` (trunk via `HARNESS/tests/d0_fork.sh`, forks via `d4p3_fork.sh`,
each taking `/tmp/relion-opt-build-or-bench.lock` + `gpu_lock.sh` itself), sequential, n3/j4, uninstrumented (no trace,
no dump). Forks `--continue` from trunk `run_it003_optimiser.star` with the fixture's run-time flags
(`--dont_combine_weights_via_disc --pool 30 --j 4 --gpu 0`, no `--preread_images`, cwd = dataset dir, as the fixture).
Arms: `cont` = no env; `p3g` = `RELION_D4_PASS3=1 RELION_D4_PASS3_FROM=4 RELION_D4_PASS3_LOCAL=0` (global only);
`p3f` = `RELION_D4_PASS3=1 RELION_D4_PASS3_FROM=4` (global+local). Updates counted from it01 (final joined iteration
extra). Gates = `relopt.fsc_gate` (0.10 Å at both masked crossings; strict = 0.02 Å / 0.005 mean FSC).
Run window 14:16–17:56 UTC; gpu_lock HOST_LOADAVG 7–8.5 at every start except HA trunk (0.6).

## HA-50K (C3; frozen reference `runs/EMPIAR-10097/baseline-50k-r1`: 4.7588 / 6.2227 / 0.0603)

| arm | updates | schedule | wall s (suffix from it003) | 0.143 Å | 0.5 Å | mean FSC 60–120 | vs trunk Δ0.143/Δ0.5/ΔmeanFSC, 0.10/strict | vs frozen ref Δ0.143/Δ0.5/ΔmeanFSC, 0.10/strict |
|---|---|---|---|---|---|---|---|---|
| trunk | 16 | 2222223333344555 | 1417.1 full (1215.7 by mtime) | 4.7674 | 6.2458 | 0.0631 | – | +0.0086/+0.0231/+0.0027, PASS/FAIL |
| cont | 16 | 2222223333344555 | 1235.4 | 4.7727 | 6.2555 | 0.0620 | +0.0053/+0.0097/−0.0011, PASS/PASS | +0.0139/+0.0328/+0.0016, PASS/FAIL |
| p3g | 16 | 2222223333344555 | 1379.6 (+144.2 s, +11.7 % vs cont) | 4.6889 | 6.3634 | 0.0564 | −0.0785/+0.1176/−0.0066, FAIL/FAIL | −0.0699/+0.1407/−0.0039, FAIL/FAIL |
| p3f | 16 | 2222223333344555 | 1954.6 (+719.2 s, +58.2 % vs cont) | 4.7924 | 6.3871 | 0.0518 | +0.0250/+0.1413/−0.0113, FAIL/FAIL | +0.0336/+0.1644/−0.0086, FAIL/FAIL |

Native HA comparators (other builds, for spread only): `D0/ha-head-repeat/head2` 4.7523/6.2848/0.0588,
`D0/traj-ha50k-head-1` 4.7729/6.2550/0.0603. Native 0.5 crossings (ref, 2 repeats, trunk, cont) span 6.223–6.285 Å;
p3g 6.363 and p3f 6.387 are outside, p3g's 0.143 (4.689) is better than all natives (4.752–4.773).

**Parity (HA): schedule identical (PASS)**; per-update rlnCurrentResolution identical to the trunk at all 13 updates
(4–16); final masked crossings within 0.01 Å of the trunk (strict PASS). Final joined rlnCurrentResolution 6.210 vs
6.097. `d4p3_parity.py` against the two older-build native repeats flags 16/93 values (offset step u12–16, a few
FSC/d_angles values); native spread from 2 repeats of other builds is not a valid envelope (informational,
`ha/parity.md`).

**Pass 3 does not change the HA schedule.** Per-update model resolution is better (u4 8.825 vs 9.064 Å, 7.985 from u7
vs 8.180–8.384) but the step-downs happen at the same updates (order 3 at u7, local at u12, order 5 at u14).

E-step (timed updates 4–16, `ha/estep.md`; pass-3 = D4P3 counter thread-ms / 8 threads):

| arm | E-step s | E global (order<4, 8 upd) | E local (order≥4, 5 upd) | pass-3 s | pass-3 share E all / global / local | final joined iteration s |
|---|---|---|---|---|---|---|
| cont | 1022.4 | 649.9 | 372.5 | – | – | 195.1 |
| p3g | 1182.5 | 841.5 | 341.0 | 130.5 | 11.0 % / 15.5 % / 0 % | 179.0 |
| p3f | 1758.2 | 824.8 | 933.4 | 289.3 | 16.5 % / 15.4 % / 17.4 % | 179.9 |

Where the time goes: global pass 3 costs +175–192 s E-step at order 2/3 (counter 130 s; order-3 updates 134–140 s vs
106–107 s). Local pass 3 (p3f vs cont): +561 s E-step over 5 local updates; the D4P3 counter covers ~162 s, the rest
(~400 s) is outside it (native storeWeightedSums over the leaves): at order 5, 1652–1747 leaves/particle vs mean
16.6–17.5 significant samples per particle; order-5 E-step 213–317 s vs 84–91 s native.

Anomaly: p3f image size dropped 148 → 122 at u15–16 (half-map FSC0.143 5.30 → 5.52/5.55 Å); no other arm did.

## RIB-30K (C1; frozen reference `runs/EMPIAR-10028/baseline-30k-r1`: 3.7799 / 4.8118 / 0.5564)

| arm | updates | schedule | wall s (suffix from it003) | 0.143 Å | 0.5 Å | mean FSC 60–120 | vs trunk Δ0.143/Δ0.5/ΔmeanFSC, 0.10/strict | vs frozen ref Δ0.143/Δ0.5/ΔmeanFSC, 0.10/strict |
|---|---|---|---|---|---|---|---|---|
| trunk | 28 | 2222222222222233334445566777 | 2022.6 full (1740.8 by mtime) | 3.7893 | 4.7922 | 0.5564 | – | +0.0094/−0.0196/+0.0001, PASS/PASS |
| cont | 28 | 2222222222222233334445566777 | 1423.8 | 3.7817 | 4.8138 | 0.5556 | −0.0076/+0.0216/−0.0008, PASS/FAIL | +0.0018/+0.0020/−0.0008, PASS/PASS |
| p3g | 25 | 2222222222233334445566777 | 1486.0 (+62.2 s, +4.4 % vs cont) | 3.7946 | 4.9912 | 0.5467 | +0.0053/+0.1990/−0.0098, FAIL/FAIL | +0.0147/+0.1794/−0.0097, FAIL/FAIL |
| p3f | 27 | 222222222222223333445566777 | 1812.2 (+388.4 s, +27.3 % vs cont) | 3.7831 | 4.8112 | 0.5537 | −0.0062/+0.0190/−0.0027, PASS/PASS | +0.0032/−0.0006/−0.0027, PASS/PASS |

**Parity (RIB): schedule identical (PASS)**; per-update rlnCurrentResolution equal to the trunk except u8 (13.038 vs
14.188 Å) and u13 (12.695 vs 12.369 Å); final joined 4.467 both. Final masked: 0.10 Å PASS, strict FAIL only on
Δ0.5 = +0.0216 (> 0.02); vs the frozen reference the continuation is strict PASS. No RIB native repeat with
inventory exists, so per-update spread is not testable.

**p3g vs p3f diverge in the global phase** although the code path is identical there (LOCAL only matters in local
updates): u10 angle change p3g 6.313° vs p3f 6.389° (GPU noise); at u11 p3g 1.03 × 6.1405 = 6.3245 ≥ smallest 6.3134
→ `nr_iter_wo_large_hidden_variable_changes` 1 (with 3 updates without resolution gain → order 3 at u12), p3f
1.03 × 6.1411 = 6.3253 < 6.3889 → reset → order 3 only at u15 (`ml_optimiser.cpp` 3 % rule,
`updateOverallChangesInHiddenVariables`). So the p3g/p3f quality difference on RIB is confounded with a knife-edge
schedule decision, not attributable to local pass 3 alone. Pass 3 lowers order-2 model resolution strongly
(u4 13.40 vs 15.56 Å; 10.26 Å from u8 vs 13.0–13.4 native).

E-step (timed updates ≥ 4, `rib/estep.md`):

| arm | E-step s | E global (order<4) | E local (order≥4) | pass-3 s | pass-3 share E all / global / local | final joined iteration s |
|---|---|---|---|---|---|---|
| cont | 1216.2 | 685.9 (15) | 530.3 (10) | – | – | 138.2 |
| p3g | 1285.3 | 756.9 (12) | 528.4 (10) | 109.5 | 8.5 % / 14.5 % / 0 % | 136.1 |
| p3f | 1603.5 | 921.3 (15) | 682.2 (9) | 209.8 | 13.1 % / 14.3 % / 11.4 % | 136.2 |

Where the time goes: global pass 3 adds ~6–8 s iteration wall per order-2 update (≈47–53 vs 39–41 s) and ~30 s per
order-3 update (iteration wall ≈96–101 vs 66–68 s; E-step 93–99 vs 63–66 s); p3g saves 3 order-2 updates but pays more per update (net +62 s). Local pass 3: order-7 updates
121–125 s E-step vs 76–77 s native; counter ~12.5 s/update, the rest (~32 s/update) outside it; 224–237
leaves/particle vs mean 3.7–4.9 significant samples.

## Anomalies / caveats

- RIB trunk ran ~35 % slower per iteration than every fork (order-2 updates 50–55 s vs 39–41 s cont) at similar
  HOST_LOADAVG; cause not identified (host/GPU state). Wall is therefore compared against `cont`, not the trunk.
  HA trunk vs cont is consistent (1215.7 vs 1235.4 s suffix).
- My light HA analysis (Python parsing, nice) ran during the first ~3 min of the RIB trunk.
- HA strict column fails for native runs too (trunk vs ref Δ0.5 +0.023); HA judged on 0.10 Å + native comparators.
- One run per arm; no repeats.

## Files

`{ha,rib}/`: `summary.md` (harness rows vs frozen ref), `gates_vs_trunk.md`, `compare.md` (d4p3_compare per-update
trajectory), `iteration_tables.md` (per-iteration resolution/order/wall for all four runs), `estep.md`,
`d4p3_lines.txt` (all D4P3 log lines), `parity_schedule.txt`, `ha/parity.md`; arm dirs `trunk, cont, p3g, p3f`
(env.txt, exe_check.txt, run.log, inventory, run/ star files, final maps, run/pp). Scripts: `run_c.sh`, `estep.py`,
`iter_table.py`, `cleanup.sh` (`deleted_files.txt`: 676 per-iteration maps removed). Kept: trunk it003 checkpoint maps
(`{ha,rib}/trunk/run/run_it003_half{1,2}_class001.mrc` + all it003 star files), final maps and pp/ of every arm.
