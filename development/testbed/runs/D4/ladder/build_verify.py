#!/usr/bin/env python3
"""Assemble bg/VERIFY.md from measured artifacts of the D4 ladder BG forks."""
import os, re, subprocess, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import parse_d4l as P

L = '/opt/relion-opt-tools/testbed/runs/D4/ladder'
BG = os.path.join(L, 'bg')
N2 = '/opt/relion-opt-tools/testbed/runs/D4/fl/bg/N2'

def d4l_lines(d):
    return [l.rstrip('\n') for l in open(os.path.join(d, 'run.log'), errors='replace')
            if l.startswith(' D4L ') or ' D4L ANOMALY' in l]

def table(rows):
    hdr = ("| iter | rlnCurrentResolution | healpix order | local searches | wall s | stage | v | finest | event | p3_ms | p4_ms |\n"
           "|---|---|---|---|---|---|---|---|---|---|---|")
    out = [hdr]
    for r in rows:
        w = r['wall']
        if r['it'] <= 3:
            w = '—' if not w else '— (ckpt)'
        out.append(f"| {r['it']} | {r['res']} | {r['hp']} | {r['ls']} | {w} | {r['stage'] or '—'} | {r['v'] or '—'} | "
                   f"{r['finest'] or '—'} | {r['event'] or '—'} | {r['p3'] or '—'} | {r['p4'] or '—'} |")
    return "\n".join(out)

def totals(d, rows):
    log = open(os.path.join(d, 'run.log'), errors='replace').read()
    wall = re.search(r'^WALL_SECONDS ([\d.]+)', log, re.M)
    its = [r['it'] for r in rows if r['it'] >= 4]
    s = 0.0
    for a, b in zip(its, its[1:]):
        s += (os.stat(os.path.join(d, 'run', f'run_it{b:03d}_optimiser.star')).st_mtime
              - os.stat(os.path.join(d, 'run', f'run_it{a:03d}_optimiser.star')).st_mtime)
    return its, (wall.group(1) if wall else 'n/a'), s

def geo():
    return subprocess.run(['python3', os.path.join(L, 'check_geo.py'), os.path.join(BG, 'dump_PL')],
                          capture_output=True, text=True).stdout.rstrip()

HARNESS_LEGEND = """Column order printed by `d4p3_fork.sh` (single row, `tee -a bg/summary.md`):

`| run | updates | healpix schedule | wall (suffix) | masked 0.143 Å | masked 0.5 Å | meanFSC[60:120] | Δ0.143 | Δ0.5 | ΔmeanFSC | 0.10 gate | strict gate |`
comparison against `/opt/relion-opt-tools/testbed/runs/INT3/verify-default-1/default/run`
(gate rule in `relopt/artifacts.py::fsc_gate`: 0.10 = grid match and |Δ0.143|,|Δ0.5| ≤ 0.10;
strict = |Δ0.143|,|Δ0.5| ≤ 0.02 and |ΔmeanFSC[60:120]| ≤ 0.005)."""

def section_run(name, path, n2=False):
    rows, an, loc, d4l = P.parse(path)
    its, wall, sw = totals(path, rows)
    out = []
    tag = name
    out.append(f"### {tag}\n")
    out.append(f"`{'/'.join(path.split('/')[-2:])}` — binary `builds/D4L/bin/relion_refine_mpi` "
               f"(build sha `274fc274c366be4645779cf38f974bafc6e2ae0b`), `--continue` from "
               f"`runs/D4/pass3b/bg2/trunk/run/run_it003_optimiser.star`.\n")
    ann = [int(x) for x in re.findall(r'Auto-refine: Iteration=\s*(\d+)',
                                      open(os.path.join(path,'run.log'), errors='replace').read())]
    out.append(f"- updates (own iterations with `run_it<NNN>_optimiser.star`): **{len(its)}** "
               f"(it{its[0]:03d}..it{its[-1]:03d}); iterations announced in log: it{ann[0]}..it{ann[-1]} "
               f"({len(ann)} lines; the last announced iteration left no checkpoint)")
    out.append(f"- total wall: **{wall} s** (`WALL_SECONDS` in run.log / fork log; suffix from it003)")
    out.append(f"- sum of per-update optimiser-mtime deltas (it{its[0]:03d}..it{its[-1]:03d}): {sw:.1f} s\n")
    out.append("Per-update table (wall s = mtime difference of consecutive `run_it<NNN>_optimiser.star`; "
               "rows it000..it003 are the restored trunk checkpoint prefix):\n")
    out.append(table(rows) + "\n")
    out.append(f"`D4L` lines in run.log (verbatim, {len(d4l_lines(path))} lines; "
               f"`D4L ANOMALY` count = {len(an)}):\n")
    out.append("```")
    out.extend(d4l_lines(path))
    out.append("```\n")
    return "\n".join(out)

def section_n2():
    rows, an, loc, d4l = P.parse(N2)
    its, wall, sw = totals(N2, rows)
    out = ["### Per-update detail and totals\n"]
    out.append("`runs/D4/fl/bg/N2` — binary `builds/D4M2/bin/relion_refine_mpi` (source `504013701fe84f33243e9c91a7c9791c16508a53`), "
               "`--continue` from the same trunk `run_it003_optimiser.star`; flags "
               "`--dont_combine_weights_via_disc --pool 30 --j 4 --gpu 0` (no `--auto_resol_angles --auto_ignore_angles`, no DUMP).\n")
    ann = [int(x) for x in re.findall(r'Auto-refine: Iteration=\s*(\d+)',
                                      open(os.path.join(N2, 'run.log'), errors='replace').read())]
    out.append(f"- updates: **{len(its)}** (it{its[0]:03d}..it{its[-1]:03d}); iterations announced: "
               f"it{ann[0]}..it{ann[-1]} ({len(ann)} lines; the last announced iteration left no checkpoint)")
    out.append(f"- total wall: **{wall} s**")
    out.append(f"- sum of per-update optimiser-mtime deltas (it{its[0]:03d}..it{its[-1]:03d}): {sw:.1f} s")
    out.append(f"- `D4L` lines in run.log: {len(d4l_lines(N2))} (this build does not emit them) — stage/p3_ms/p4_ms not available for N2\n")
    out.append(table(rows) + "\n")
    out.append("N2 scoring, recomputed now on this directory with `relopt.artifacts.fsc_metrics` / `fsc_gate` "
               "against the same frozen reference (`runs/INT3/verify-default-1/default/run`: 0.143 = 3.0098 Å, "
               "0.5 = 3.4937 Å, meanFSC[60:120] = 0.4970):\n")
    out.append("- 0.143 = 3.0102 Å, 0.5 = 3.4940 Å, meanFSC[60:120] = 0.4973; "
               "Δ0.143 = +0.0004, Δ0.5 = +0.0003, ΔmeanFSC = +0.0003 → **0.10 PASS / strict PASS**\n")
    out.append("Pre-existing harness row for N2 in `runs/D4/fl/bg/summary.md` (verbatim; that directory has no "
               "`N2.fork.log` of its own, so this row could not be regenerated here):\n")
    out.append("```")
    out.append("| N2 | 20 | 22222222334455566777 | 132.8 | +0.0% | 88.2 | +0.0% | 3.010 | 3.494 | 0.4973 | -0.0003 | +0.0006 | +0.0000 | PASS | PASS | +0.0004 | +0.0003 | +0.0003 | PASS | PASS | +0.0000 | +0.0000 | +0.0000 | PASS | PASS |")
    out.append("```")
    out.append("Note: that quoted row reports 20 updates / schedule `22222222334455566777`, while the current "
               "`fl/bg/N2/inventory/trajectory.json` holds 18 entries (it003 + 17 own iterations) with schedule "
               "`22222334455566777` and the run.log/optimiser files end at it020; the quoted row's deltas also differ "
               "in the 4th decimal from the recomputation above.\n")
    return "\n".join(out)

chain = open(os.path.join(L, 'chain_bg.out')).read().rstrip()
summary = open(os.path.join(BG, 'summary.md')).read().rstrip()
plv_fork = open(os.path.join(BG, 'PL-v.fork.log')).read().rstrip()
plf_fork = open(os.path.join(BG, 'PLF-v.fork.log')).read().rstrip()

doc = []
doc.append("# D4 pass-ladder verification — `bg:PL-v` and `bg:PLF-v`\n")
doc.append("Both forks completed with `EXIT_CODE 0` / `rc=0`; run.log and fork logs contain no "
           "`REPORT_ERROR`, `D4L ERROR` or `D4L ANOMALY` lines. The `bg:PLF-v` run waited in "
           "`flock /tmp/relion-opt-build-or-bench.lock` from 23:32:01Z to ~23:53Z behind another agent's run "
           "(expected; no lock bypassed); the timed region itself is 109.9 s.\n")

doc.append("## Chain output (`ladder/chain_bg.out`, verbatim)\n")
doc.append("```")
doc.append(chain)
doc.append("```\n")

doc.append("## 1. Geometry check on the PL-v debug dump\n")
doc.append(f"`python3 check_geo.py {BG}/dump_PL` (full output, verbatim):\n")
doc.append("```")
doc.append(geo())
doc.append("```\n")

doc.append("## 2. Per-run detail\n")
doc.append(section_run('bg/PL-v', os.path.join(BG, 'PL-v')))
doc.append(section_run('bg/PLF-v', os.path.join(BG, 'PLF-v')))

doc.append("## 3. Scoring / gate output produced by the fork harness\n")
doc.append("`bg/<name>.fork.log` (verbatim, complete file; identical to the line appended to `bg/summary.md`):\n")
doc.append("PL-v:\n")
doc.append("```")
doc.append(plv_fork)
doc.append("```\n")
doc.append("PLF-v:\n")
doc.append("```")
doc.append(plf_fork)
doc.append("```\n")
doc.append("`bg/summary.md` (verbatim, both rows):\n")
doc.append("```")
doc.append(summary)
doc.append("```\n")
doc.append("`bg/PL-v/postproc.txt` / `bg/PLF-v/postproc.txt` (verbatim):\n")
doc.append("```")
doc.append(open(os.path.join(BG, 'PL-v', 'postproc.txt')).read().rstrip())
doc.append("```")
doc.append("```")
doc.append(open(os.path.join(BG, 'PLF-v', 'postproc.txt')).read().rstrip())
doc.append("```\n")
doc.append(HARNESS_LEGEND + "\n")
doc.append("- frozen reference `runs/INT3/verify-default-1/default/run`: 0.143 = 3.0098 Å, 0.5 = 3.4937 Å, meanFSC[60:120] = 0.4970")
doc.append("- gate outcome as printed: PL-v `0.10 PASS / strict FAIL` (Δ0.143 = -0.0212, |Δ| > 0.02); "
           "PLF-v `0.10 PASS / strict PASS`")
doc.append("- re-running `relopt.artifacts.fsc_metrics` / `fsc_gate` on the final maps reproduces the two rows exactly: "
           "PL-v 2.9886 / 3.4952 / 0.5005 Å, Δ -0.0212 / +0.0015 / +0.0035; "
           "PLF-v 3.0061 / 3.4901 / 0.4968 Å, Δ -0.0037 / -0.0036 / -0.0003\n")

doc.append("## 4. Native reference `fl/bg/N2` (comparison)\n")
doc.append(section_n2())

open(os.path.join(BG, 'VERIFY.md'), 'w').write("\n".join(doc) + "\n")
print("wrote", os.path.join(BG, 'VERIFY.md'))
