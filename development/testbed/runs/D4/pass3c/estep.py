#!/usr/bin/env python3
"""Per-update E-step / pass-3 split for D4 pass-3c arms.
Usage: estep.py --from 4 NAME=ARM_DIR ...   (ARM_DIR has run.log [branch-only log for forks], inventory/, run/)
Prints a per-arm summary (suffix-update E-step sum split global/local, pass-3 thread-s and /8, shares) and a
per-update table (order, image size, E-step s, M s, D4P3 parents/children/leaves/pass3 s(/8), mean
rlnNrOfSignificantSamples from run_itNNN_data.star). Timed updates only (the final joined update prints no table).
"""
import sys, re, json, argparse, os

def sig_mean(path):
    if not os.path.exists(path):
        return None
    cols, idx, s, n, inloop = [], None, 0.0, 0, False
    with open(path) as fh:
        blk = None
        for line in fh:
            if line.startswith('data_'):
                blk = line.strip(); cols = []; inloop = False; continue
            if blk != 'data_particles':
                continue
            if line.startswith('_rln'):
                cols.append(line.split()[0]); inloop = True; continue
            if inloop and line.strip() and not line.startswith('loop_'):
                if idx is None:
                    idx = cols.index('_rlnNrOfSignificantSamples')
                s += float(line.split()[idx]); n += 1
    return s / n if n else None

def parse(d):
    log = open(f'{d}/run.log', errors='replace').read()
    it = None; rows = {}
    for line in log.splitlines():
        m = re.match(r'\s*Expectation iteration (\d+)', line)
        if m:
            it = int(m.group(1)); rows.setdefault(it, {}); continue
        if it is None:
            continue
        m = re.match(r'\s*D4P3 it=(\d+) active=(\d) parents=(\d+) children=(\d+) pass3_ms=([\d.]+)(.*)', line)
        if m:
            r = rows[it]; r['p3_active'] = int(m.group(2)); r['parents'] = int(m.group(3)); r['children'] = int(m.group(4))
            r['p3_ms'] = float(m.group(5))
            for k, v in re.findall(r'(\w+)=(\d+)', m.group(6)):
                r[k] = int(v)
            continue
        m = re.match(r'^expectation\s+:\s+([\d.]+) sec', line)
        if m and 'E' not in rows[it]:
            rows[it]['E'] = float(m.group(1))
        m = re.match(r'^maximization\s+:\s+([\d.]+) sec', line)
        if m and 'M' not in rows[it]:
            rows[it]['M'] = float(m.group(1))
    wall = re.search(r'^WALL_SECONDS (\S+)', log, re.M)
    return rows, float(wall.group(1)) if wall else None

if __name__ == '__main__':
    ap = argparse.ArgumentParser(); ap.add_argument('--from', dest='frm', type=int, default=4)
    ap.add_argument('--threads', type=int, default=8); ap.add_argument('arms', nargs='+'); a = ap.parse_args()
    arms = []
    for spec in a.arms:
        name, d = spec.split('=', 1)
        traj = {r['iter']: r for r in json.load(open(f'{d}/inventory/trajectory.json'))}
        rows, wall = parse(d)
        arms.append((name, d, traj, rows, wall))
    print('| arm | launcher wall s | timed updates >= %d | E-step sum s | E global (order<4) | E local (order>=4) | M sum s | '
          'pass-3 thread-s | pass-3 s /%d | pass-3 share of E all / global / local |' % (a.frm, a.threads))
    print('|---|---|---|---|---|---|---|---|---|---|')
    for name, d, traj, rows, wall in arms:
        its = [i for i in sorted(rows) if i >= a.frm and 'E' in rows[i]]
        E = sum(rows[i]['E'] for i in its); M = sum(rows[i].get('M', 0) for i in its)
        g = [i for i in its if traj.get(i, {}).get('healpix_order', 99) < 4]; l = [i for i in its if i not in g]
        Eg = sum(rows[i]['E'] for i in g); El = sum(rows[i]['E'] for i in l)
        P = lambda ii: sum(rows[i].get('p3_ms', 0) for i in ii) / 1000
        pa, pg, pl = P(its) / a.threads, P(g) / a.threads, P(l) / a.threads
        sh = lambda p, e: f'{100 * p / e:.1f}%' if e else '–'
        print(f'| {name} | {wall} | {len(its)} | {E:.1f} | {Eg:.1f} ({len(g)}) | {El:.1f} ({len(l)}) | {M:.1f} | {P(its):.1f} | '
              f'{pa:.1f} | {sh(pa, E)} / {sh(pg, Eg)} / {sh(pl, El)} |')
    print()
    print('| arm | update | order | img | E s | M s | D4P3 active | parents | children | leaves | sig2 | leaves/particle | pass-3 s/%d | mean NrSignificantSamples |' % a.threads)
    print('|---|---|---|---|---|---|---|---|---|---|---|---|---|---|')
    for name, d, traj, rows, wall in arms:
        for i in sorted(rows):
            if i < a.frm:
                continue
            r = rows[i]; t = traj.get(i, {})
            sm = sig_mean(f'{d}/run/run_it{i:03d}_data.star')
            lp = f"{r['leaves'] / r['particles']:.0f}" if r.get('particles') else '–'
            p3 = f"{r['p3_ms'] / 1000 / a.threads:.2f}" if 'p3_ms' in r else '–'
            print(f"| {name} | {i} | {t.get('healpix_order', '–')} | {t.get('current_image_size', '–')} | {r.get('E', '–')} | "
                  f"{r.get('M', '–')} | {r.get('p3_active', '–')} | {r.get('parents', '–')} | {r.get('children', '–')} | "
                  f"{r.get('leaves', '–')} | {r.get('sig2', '–')} | {lp} | {p3} | {sm if sm is None else f'{sm:.1f}'} |")
