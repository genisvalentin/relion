#!/usr/bin/env python3
"""Parse a D4 ladder fork dir into a per-update markdown table (measured values only)."""
import os, re, sys, datetime

def parse(d):
    run = os.path.join(d, 'run')
    log = open(os.path.join(d, 'run.log'), errors='replace').read().splitlines()
    # iteration -> local searches bool
    loc = {}
    cur = None
    for l in log:
        m = re.search(r'Auto-refine: Iteration=\s*(\d+)', l)
        if m:
            cur = int(m.group(1)); loc.setdefault(cur, None); continue
        m = re.search(r'local searches=\s*(true|false)', l)
        if m and cur is not None:
            loc[cur] = (m.group(1) == 'true')
    # iteration -> D4L fields
    d4l = {}
    anomalies = []
    for l in log:
        if ' D4L ANOMALY' in l:
            anomalies.append(l)
        m = re.search(r'^\s*D4L iter=(\d+)\s+stage=(\S+)\s+v=(\S+)\s+finest=(\S+)\s+event=(\S+)'
                      r'.*?p3_ms=([\d.]+).*?p4_ms=([\d.]+)', l)
        if m:
            d4l[int(m.group(1))] = dict(stage=m.group(2), v=m.group(3), finest=m.group(4),
                                        event=m.group(5), p3=m.group(6), p4=m.group(7))
    rows = []
    prev_mt = None
    for f in sorted(os.listdir(run)):
        m = re.match(r'run_it(\d+)_optimiser\.star$', f)
        if not m:
            continue
        it = int(m.group(1))
        p = os.path.join(run, f)
        mt = os.stat(p).st_mtime
        wall = '' if prev_mt is None else f"{mt - prev_mt:.1f}"
        prev_mt = mt
        res = hp = ''
        mp = os.path.join(run, f'run_it{it:03d}_half1_model.star')
        if os.path.exists(mp):
            for l in open(mp, errors='replace'):
                if l.startswith('_rlnCurrentResolution'):
                    res = l.split()[1]
        sp = os.path.join(run, f'run_it{it:03d}_sampling.star')
        if os.path.exists(sp):
            for l in open(sp, errors='replace'):
                t = l.split()
                if t and t[0] == '_rlnHealpixOrder':
                    hp = t[1]; break
        ls = loc.get(it)
        ls = 'n/a' if ls is None else ('yes' if ls else 'no')
        dd = d4l.get(it, {})
        rows.append(dict(it=it, res=res, hp=hp, ls=ls, wall=wall,
                         stage=dd.get('stage', ''), v=dd.get('v', ''), finest=dd.get('finest', ''),
                         event=dd.get('event', ''), p3=dd.get('p3', ''), p4=dd.get('p4', '')))
    return rows, anomalies, loc, d4l

def table(rows, title):
    out = [f"**{title}**", "",
           "| iter | rlnCurrentResolution | healpix order | local searches | wall s | stage | v | finest | event | p3_ms | p4_ms |",
           "|---|---|---|---|---|---|---|---|---|---|---|"]
    for r in rows:
        out.append(f"| {r['it']} | {r['res']} | {r['hp']} | {r['ls']} | {r['wall']} | {r['stage']} | {r['v']} | {r['finest']} | {r['event']} | {r['p3']} | {r['p4']} |")
    return "\n".join(out)

if __name__ == '__main__':
    d = sys.argv[1]; title = sys.argv[2] if len(sys.argv) > 2 else d
    rows, an, loc, d4l = parse(d)
    print(table(rows, title))
    print(f"\nupdates (optimiser files): {len(rows)}  (it{rows[0]['it']}..it{rows[-1]['it']})")
    walls = [float(r['wall']) for r in rows if r['wall']]
    print(f"sum of per-update wall diffs: {sum(walls):.1f} s over {len(walls)} intervals")
    if an:
        print("\nD4L ANOMALY lines:")
        for l in an: print(l)
