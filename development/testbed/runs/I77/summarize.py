#!/usr/bin/env python3
"""Per-arm wall table for interleaved census-harness campaigns (I77 H10 screen, I66 A/B).

usage: summarize.py CAMPAIGN_DIR [--md OUT.md] [--json OUT.json]
Update wall = mtime(final optimiser STAR) - mtime(rewritten start checkpoint), from the run's own files (as in
runs/I63/report.py). Process wall = exit.json wall_s (includes start-up and teardown). Pairs are grouped per point and
base arm (label before '.'); the delta column is mean(arm) - mean(first arm of the point) in seconds and percent.
"""
import argparse, json, statistics, sys
from pathlib import Path

sys.path.insert(0, '/opt/relion-opt-tools/testbed/runs/I63')
import report  # noqa: E402

ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
ap.add_argument('campaign', type=Path)
ap.add_argument('--md', type=Path)
ap.add_argument('--json', type=Path)
ns = ap.parse_args()

rows = []
for d in sorted(ns.campaign.iterdir()):
    if not d.is_dir() or '-' not in d.name or '.failed' in d.name or '.superseded' in d.name:
        continue
    point, arm = d.name.split('-', 1)
    if point not in report.POINT_ITER or not (d / 'exit.json').exists():
        continue
    ex = json.loads((d / 'exit.json').read_text())
    mm = report.memmon(d)
    rm = report.runmon_ok(d) or {}
    launch = json.loads((d / 'launch.json').read_text())
    rows.append(dict(point=point, arm=arm, base=arm.split('.')[0], valid=ex.get('valid'), problems=ex.get('problems'),
                     start=launch.get('preflight', {}).get('builds'), update_s=report.update_wall(d / 'run', point) if (d / 'run').is_dir() else report.update_wall(d, point),
                     process_s=ex.get('wall_s'), i49_fallback=ex.get('i49_fallback_lines'),
                     rank_hwm_MiB={k: round(v['hwm']) for k, v in mm.get('ranks', {}).items()},
                     dev_used_peak_MiB=mm.get('dev_used_peak'), cgroup_peak_MiB=mm.get('cgroup_peak'),
                     ac_all=rm.get('ac_all'), cpu_mhz_mean=rm.get('cpu_mhz_mean'), mtime=(d / 'exit.json').stat().st_mtime))
rows.sort(key=lambda r: r['mtime'])

out = ['| point | arm | valid | update s | process s | rank 1/2 host HWM MiB | device peak MiB | AC | CPU MHz |',
       '|---|---|---|---:|---:|---|---:|---|---:|']
for r in rows:
    u = r['update_s']
    out.append(f"| {r['point']} | {r['arm']} | {r['valid']} | {u:.1f} | {r['process_s']:.1f} | "
               f"{r['rank_hwm_MiB'].get(1, '-')}/{r['rank_hwm_MiB'].get(2, '-')} | {r['dev_used_peak_MiB'] or 0:.0f} | "
               f"{r['ac_all']} | {r['cpu_mhz_mean'] or 0:.0f} |" if u is not None else f"| {r['point']} | {r['arm']} | {r['valid']} | - | - | | | | |")
out += ['', '| point | arm | n | mean update s | runs | delta vs first arm |', '|---|---|---:|---:|---|---:|']
summary = {}
for point in report.POINT_ITER:
    by = {}
    for r in rows:
        if r['point'] == point and r['valid'] and r['update_s'] is not None:
            by.setdefault(r['base'], []).append(r['update_s'])
    if not by:
        continue
    ref = None
    for base, v in by.items():
        m = statistics.mean(v)
        ref = m if ref is None else ref
        summary.setdefault(point, {})[base] = dict(n=len(v), mean=m, runs=v)
        out.append(f"| {point} | {base} | {len(v)} | {m:.1f} | {', '.join(f'{x:.1f}' for x in v)} | "
                   f"{m - ref:+.1f} s ({(m / ref - 1) * 100:+.1f}%) |")
text = '\n'.join(out)
print(text)
if ns.md:
    ns.md.write_text(text + '\n')
if ns.json:
    ns.json.write_text(json.dumps(dict(rows=rows, summary=summary), indent=1, default=str) + '\n')
