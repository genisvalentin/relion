# D4 report bundle — per-iteration tables, run comparisons, FSC overlays

Generated with the read-only tool `/opt/relion-opt-tools/testbed/tools/refine_report.py`
(`table`, `fsc`, `compare`). Nothing was modified in any run directory; the tool was not changed.
All paths below are relative to `/opt/relion-opt-tools/testbed/runs/D4/reports/`.

## 1. What is where

```
reports/
├── README.md                      this file
├── res_by_iter.py                 builds <sp>/resolution_by_iteration.md from the tables' JSON
├── _make_tables.sh                table driver (all 64 runs)
├── _make_compare.sh               compare driver (3 specimens)
├── _make_fsc.sh                   fsc driver (strategies / native floor / evolution)
├── _logs/                         stdout+stderr of every tool call (failure evidence)
├── bg/
│   ├── tables/<flat_name>.md|.json   one per-iteration table per run (31 runs)
│   ├── compare.md / compare.json     all 31 BG runs, cnf-1 first, --from-iter 3
│   ├── fsc_strategies.svg|.md        native + p3g + p3f + F + M2 + MG2 + FL + PL + PLF (--diff)
│   ├── fsc_native_floor.svg|.md      trunk, cnf-1, cnf-2, N2
│   ├── fsc_evo_native-cont.svg|.md   cnf-1@all   (gold FSC per iteration)
│   ├── fsc_evo_F.svg|.md             fm/bg/F@all
│   ├── fsc_evo_PL.svg|.md            ladder/bg/PL-v@all
│   └── resolution_by_iteration.md    side-by-side per-iteration resolution, 9 strategies
├── ha/   (same layout, 17 runs; evo: native-cont, F, PL)
└── rib/  (same layout, 16 runs; evo: native-cont, F, PL)
```

`flat_name` = run path with `/` -> `_` (e.g. `ladder/bg/PL-v` -> `ladder_bg_PL-v.md`).
Ladder tables additionally carry `--log-kv D4L` columns (`D4L.stage/v/finest/event/p3_*/p4_*/sig*`),
plus the automatic `stage` column from `rlnD4LadderStage`.

Gaps in `compare.md` (`startup_s`, `ac`, `sm_mhz` empty) mean the run has no `runmon.csv`; `ac = ?`
means `runmon.csv` exists but `ac_online` was not recorded for those samples. `ac = yes` = AC online in
every sample.

## 2. Which run is which strategy (one line each)

All arms except `trunk` are `--continue` forks made by `d4p3_fork.sh`; prefix iterations are symlinks to the
origin and are marked `prefix:<origin>` in the tables. `AUTO` = `--auto_resol_angles --auto_ignore_angles`.

### Native
| run | what it is |
|---|---|
| `pass3b/bg2/trunk` | BG native, uninterrupted from the delivered checkpoint (20 updates, no fork) |
| `pass3b/bg2/cnf-1` | BG native `--continue` repeat from trunk it003 — **BG reference run** (FSC/compare base) |
| `pass3b/bg2/cnf-2` | BG native `--continue` repeat from trunk it003 (second repeat) |
| `pass3c/ha/trunk` | HA native, uninterrupted (16 updates) |
| `pass3c/ha/cont` | HA native `--continue` from trunk it003 — **HA reference run** |
| `pass3c/rib/trunk` | RIB native, uninterrupted (28 updates) |
| `pass3c/rib/cont` | RIB native `--continue` from trunk it003 — **RIB reference run** |
| `fl/*/N2` | native `--continue` from trunk it003, no env, native flags (FL campaign baseline, build D4M2) |
| `fp3/trunk/{bg,ha,rib}` | native trunks **re-run on 2026-11-28** with the original fixture/build recipe (BG `D4P3d`, HA/RIB `D4P3g`); they rebuild the it003 fork points lost on 2026-11-27 and are FP3's prefix. Native re-realization, not the original bytes |

### Pass 3 (`RELION_D4_PASS3=1`, from order 4)
| run | what it is |
|---|---|
| `pass3b/bg2/p3g-1`, `p3g-2` | BG pass 3 **global only** (`PASS3_LOCAL=0`), two repeats |
| `pass3b/bg2/p3f-1`, `p3f-2` | BG pass 3 **global + local**, two repeats |
| `pass3c/ha/p3g` | HA pass 3 global only |
| `pass3c/ha/p3f` | HA pass 3 global + local |
| `pass3c/rib/p3g` | RIB pass 3 global only |
| `pass3c/rib/p3f` | RIB pass 3 global + local |

### FP3 (flags + ungated pass 3)
| run | what it is |
|---|---|
| `fp3/bg/FP3`, `fp3/bg/FP3-2` | BG: `AUTO` + `RELION_D4_PASS3=1 PASS3_FROM=4` (global + local, no gate), `--continue` from `fp3/trunk/bg` it003, build `D4M2` |
| `fp3/ha/FP3` | HA, same arm, `--continue` from `fp3/trunk/ha` it003 (converged after 7 own updates) |
| `fp3/rib/FP3` | RIB, same arm, `--continue` from `fp3/trunk/rib` it003 (converged after 13 own updates) |

### Flags F and movers
| run | what it is |
|---|---|
| `fm/*/F` (+ `fm/bg/F-2`) | `AUTO` only, no mover — the "flags alone" arm |
| `fm/bg/M`, `M-2` | `AUTO` + `RELION_D4_MOVER=1` (movers get a global fine search) |
| `fm/bg/MG`, `MG-2` | `M` + `RELION_D4_PASS3=1 PASS3_FROM=4 PASS3_GATE=resol` |
| `m2/*/M2` (+ `m2/bg/M2-2`) | `AUTO` + `RELION_D4_MOVER2=1` (pass-A/pass-B mover split) |
| `m2/*/MG2` (+ `m2/bg/MG2-2`) | `M2` + pass 3 from order 4, gate resol |

### FL (flags in local search only)
| run | what it is |
|---|---|
| `fl/*/FL` (+ `fl/bg/FL-2`) | `--continue` from N2's last global update (BG it010, HA it011, RIB it018) adding `AUTO`: the global phase stays native, the flags act only in local search |

### Global-only ladder (`RELION_D4_LADDER_GLOBAL=1`, build `builds/D4G` @ `d0c064d2`) — 2026-11-28
| run | what it is |
|---|---|
| `global/{bg,ha,rib}/GO` | **GO**: every update stays on the order-2 grid; each native step-down adds a pass (stage S, finest step halves; max stage 8); never local; `--continue` from the native trunk it003 |
| `global/{bg,ha,rib}/GOF` | **GOF**: GO + `--auto_resol_angles --auto_ignore_angles` |
| `global/trunk/{ha,rib}` | **native-trunk3**: HA/RIB native trunks re-run 2026-11-28 (`builds/D4P3g` `8f58e4d8`) as the same-session reference and GO/GOF fork parent (BG keeps `fp3/trunk/bg` = `native-trunk2`) |

Per-run stage tables from the D4L lines and the joined gate table: `runs/D4/global/<sp>_<arm>_stages.md`,
`runs/D4/global/SUMMARY.md` (`make_stages.py`, `summarize.py`).

### Ladder (`RELION_D4_LADDER=1`, build `builds/D4L`)
| run | what it is |
|---|---|
| `ladder/bg/PL-v` | **PL**: ladder only, no auto flags, + `RELION_D4_LADDER_DUMP` (geometry debug dump; wall not used). 27 own updates, holds coarse order 2 until it014 |
| `ladder/bg/PLF-v` | **PLF**: ladder + `AUTO`, no dump — the BG ladder reference (13 own updates) |
| `ladder/bg/PLF-2` | PLF repeat, same build `274fc274`, same fork point (timing repeat) |
| `ladder/bg/PLF-3` | PLF repeat on the **fixed** build `087eaf39` (see the build note below) |
| `ladder/bg/R5` | **restart check**: PLF config, `--continue` from `bg/PLF-v` **it005** (stage S3) |
| `ladder/bg/R7` | **restart check**: PLF config, `--continue` from `bg/PLF-v` **it007** (stage S4) |
| `ladder/ha/PL` | **PL**: ladder only, build `087eaf39`, from HA trunk it003 (20 own updates) |
| `ladder/ha/PLF` | **PLF**: ladder + `AUTO`, build `274fc274` — hit the `has_fine_enough_angular_sampling` anomaly at it009 and converged prematurely on the order-2 grid (6 own updates) |
| `ladder/ha/PLF-b` | **PLF-b** = the same PLF arm re-run on the fixed build `087eaf39`, where fine-enough no longer ends refinement mid-ladder (9 own updates) |
| `ladder/rib/PL` | **PL**: ladder only, build `087eaf39` (33 own updates) |
| `ladder/rib/PLF` | **PLF**: ladder + `AUTO`, build `274fc274` (17 own updates) |

Build distinction: `274fc274` = first ladder build (WIP); `087eaf39` ("d4l2", 2026-11-27T01:00Z) = fix
"native fine-enough tests no longer end refinement during the global ladder". Runs on the fixed build are
`bg/PLF-3`, `ha/PL`, `ha/PLF-b`, `rib/PL`; everything else in `ladder/` is on `274fc274`.

## 3. Caveats

- **Battery-measured walls are invalid.** The walls of `pass3c/rib/trunk`, `fm/rib/F`, `m2/rib/M2` and
  `m2/rib/MG2` (before update 5) were measured on laptop battery power and must not be used as timing
  evidence. Their quality (resolution/FSC) numbers are valid.
- Runs without `runmon.csv` (`ac` empty in `compare.md`) have **unknown AC status** — neither valid nor
  invalid as wall evidence on that basis alone.
- HA `fsc_strategies.svg` and the HA `PLF` column of `resolution_by_iteration.md` use **`ladder/ha/PLF-b`**
  (the fixed-build PLF re-run): `ladder/ha/PLF` converged at it009 and has no local-search iterations.
  Both HA PLF runs appear in `ha/compare.md`.
- `compare --from-iter 3` uses it003 (the common fork point of all continued runs) as the wall start;
  BG reference is `cnf-1`, HA/RIB reference is `cont`, so all Δ columns are relative to that run.
- `resolution_by_iteration.md` cells are `res_A (hp)` taken from the tables' JSON; `*` = local search,
  bold = that run's last non-local iteration. Runs that ended early leave blank cells.

## 4. Command lines used

```bash
cd /opt/relion-opt-tools/testbed

# 1. per-run tables (64 runs; ladder + GO/GOF runs get --log-kv D4L)
python3 tools/refine_report.py table runs/D4/pass3b/bg2/cnf-1 \
    --md runs/D4/reports/bg/tables/pass3b_bg2_cnf-1.md \
    --json runs/D4/reports/bg/tables/pass3b_bg2_cnf-1.json
python3 tools/refine_report.py table runs/D4/ladder/bg/PL-v --log-kv D4L \
    --md runs/D4/reports/bg/tables/ladder_bg_PL-v.md \
    --json runs/D4/reports/bg/tables/ladder_bg_PL-v.json
#   (driven by reports/_make_tables.sh — 31 BG + 17 HA + 16 RIB runs)

# 2. per-specimen comparison
python3 tools/refine_report.py compare \
    native-cnf1=runs/D4/pass3b/bg2/cnf-1 native-trunk=runs/D4/pass3b/bg2/trunk \
    native-cnf2=runs/D4/pass3b/bg2/cnf-2 N2=runs/D4/fl/bg/N2 \
    p3g=runs/D4/pass3b/bg2/p3g-1 p3g-2=runs/D4/pass3b/bg2/p3g-2 \
    p3f=runs/D4/pass3b/bg2/p3f-1 p3f-2=runs/D4/pass3b/bg2/p3f-2 \
    F=runs/D4/fm/bg/F F-2=runs/D4/fm/bg/F-2 M=runs/D4/fm/bg/M M-2=runs/D4/fm/bg/M-2 \
    MG=runs/D4/fm/bg/MG MG-2=runs/D4/fm/bg/MG-2 M2=runs/D4/m2/bg/M2 M2-2=runs/D4/m2/bg/M2-2 \
    MG2=runs/D4/m2/bg/MG2 MG2-2=runs/D4/m2/bg/MG2-2 FL=runs/D4/fl/bg/FL FL-2=runs/D4/fl/bg/FL-2 \
    PL=runs/D4/ladder/bg/PL-v PLF=runs/D4/ladder/bg/PLF-v PLF-2=runs/D4/ladder/bg/PLF-2 \
    PLF-3=runs/D4/ladder/bg/PLF-3 R5=runs/D4/ladder/bg/R5 R7=runs/D4/ladder/bg/R7 \
    --from-iter 3 --md runs/D4/reports/bg/compare.md --json runs/D4/reports/bg/compare.json
#   (driven by reports/_make_compare.sh — same form for ha and rib)

# 3. FSC overlays
python3 tools/refine_report.py fsc --diff --title "D4 BG: refinement strategies (corrected FSC, final)" \
    native=runs/D4/pass3b/bg2/cnf-1 p3g=runs/D4/pass3b/bg2/p3g-1 p3f=runs/D4/pass3b/bg2/p3f-1 \
    F=runs/D4/fm/bg/F M2=runs/D4/m2/bg/M2 MG2=runs/D4/m2/bg/MG2 FL=runs/D4/fl/bg/FL \
    PL=runs/D4/ladder/bg/PL-v PLF=runs/D4/ladder/bg/PLF-v \
    --svg runs/D4/reports/bg/fsc_strategies.svg --md runs/D4/reports/bg/fsc_strategies.md

python3 tools/refine_report.py fsc --diff --title "D4 BG: native floor (trunk, cnf-1, cnf-2, N2)" \
    native-trunk=runs/D4/pass3b/bg2/trunk native-cnf1=runs/D4/pass3b/bg2/cnf-1 \
    native-cnf2=runs/D4/pass3b/bg2/cnf-2 N2=runs/D4/fl/bg/N2 \
    --svg runs/D4/reports/bg/fsc_native_floor.svg --md runs/D4/reports/bg/fsc_native_floor.md

python3 tools/refine_report.py fsc --title "D4 BG PL: gold-standard FSC per iteration" \
    runs/D4/ladder/bg/PL-v@all \
    --svg runs/D4/reports/bg/fsc_evo_PL.svg --md runs/D4/reports/bg/fsc_evo_PL.md
#   (driven by reports/_make_fsc.sh — 15 fsc calls: 3 x {strategies, native floor, evo native-cont/F/PL})

# 4. resolution tables
python3 reports/res_by_iter.py --from-iter 3
```

## 5. Failures

None. All 64 `table` calls, 3 `compare` calls and 15 `fsc` calls exited 0; the tool never crashed on a run
and no tracebacks were produced. Per-call stdout/stderr are in `_logs/` if that ever needs to be re-checked
(`_logs/tables.log` shows 64 OK / 0 FAIL, `_logs/compare.log` 3 OK, `_logs/fsc.log` 15 OK).

One rendering note, not a tool problem: ImageMagick's built-in SVG delegate in this container draws no
polylines (it fails on a three-point test SVG too), so `convert *.svg *.png` shows empty axes. The SVGs are
well-formed and render correctly with librsvg (verified by rendering `bg/fsc_strategies.svg` through
librsvg/cairo and by inspecting the `polyline` elements); open them in a browser/Obsidian/GitHub.
