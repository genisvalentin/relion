#!/usr/bin/env python3
"""D5 HA timing-drift diagnosis (no GPU): per-update E/M wall from run.log timing blocks and
per-update medians of the runmon.csv regime metrics.

Usage: drift.py RUNDIR [RUNDIR ...]
"""
import csv, os, re, statistics as st, sys

T = '/opt/relion-opt-tools/testbed'
METRICS = ['sm_mhz', 'mem_mhz', 'power_w', 'temp_c', 'util', 'cpu_mhz', 'load1',
           'res_50k', 'cg_file_GB']


def log_iters(rundir, first=4):
    """[(it, E_s, M_s)] from the per-iteration timing blocks of run.log."""
    txt = open(os.path.join(rundir, 'run.log'), errors='replace').read()
    blocks = re.split(r'Auto-refine: Iteration=\s*(\d+)', txt)
    out = []
    for k in range(1, len(blocks), 2):
        it = int(blocks[k]); body = blocks[k + 1]
        e = re.search(r'^expectation\s+: ([\d.]+) sec', body, re.M)
        m = re.search(r'^maximization\s+: ([\d.]+) sec', body, re.M)
        if e and m:
            out.append((it, float(e.group(1)), float(m.group(1))))
    return out


def boundaries(rundir):
    """{it: epoch at which iteration `it` finished} from the run_it*_data.star mtimes."""
    d = os.path.join(rundir, 'run')
    b = {}
    for f in os.listdir(d):
        m = re.match(r'run_it(\d+)_data\.star$', f)
        if m:
            p = os.path.join(d, f)
            try:
                b[int(m.group(1))] = int(os.stat(p).st_mtime)
            except OSError:
                continue
    return b


def rows(rundir):
    return list(csv.DictReader(open(os.path.join(rundir, 'runmon.csv'))))


def main():
    print('# per-update wall from run.log (E = expectation, M = maximization)\n')
    for rd in sys.argv[1:]:
        its = log_iters(rd)
        bd = boundaries(rd)
        E = sum(e for _, e, _ in its); M = sum(m for _, _, m in its)
        print('%s: %d updates, sum E %.1f s, sum M %.1f s, E+ M %.1f s'
              % (rd, len(its), E, M, E + M))
        print('| it | E_s | M_s | E s/particle*1000 | hp | res_50k med | sm med | util med |')
        print('|---|---|---|---|---|---|---|---|')
        for it, e, m in its:
            hp = ''
            sp = os.path.join(rd, 'run', 'run_it%03d_sampling.star' % it)
            if os.path.exists(sp):
                t = open(sp, errors='replace').read()
                mm = re.search(r'rlnHealpixOrder\s+(\d+)', t)
                hp = mm.group(1) if mm else ''
            lo = bd.get(it - 1, 0); hi = bd.get(it, 10 ** 12)
            sel = [r for r in rows(rd) if lo <= int(r['epoch']) < hi]
            f = lambda k: st.median(float(r[k]) for r in sel) if sel else float('nan')
            print('| %d | %.1f | %.2f | %.0f | %s | %.2f | %.0f | %.0f |'
                  % (it, e, m, 1000 * e / 50000, hp, f('res_50k'), f('sm_mhz'), f('util')))
        print()

    print('# per-run medians of the runmon regime metrics (10 s samples)\n')
    hdr = '| run | n | wall_s | ' + ' | '.join(METRICS) + ' | throttle_s | ac | reasons |'
    print(hdr); print('|' + '---|' * (len(METRICS) + 5))
    for rd in sys.argv[1:]:
        rr = rows(rd)
        ep = [int(r['epoch']) for r in rr]
        wall = ep[-1] - ep[0]
        th = (float(rr[-1]['cg_throttled_us']) - float(rr[0]['cg_throttled_us'])) / 1e6
        med = [st.median(float(r[k]) for r in rr) for k in METRICS]
        rs = sorted({r['reasons'] for r in rr})
        ac = sorted({r['ac_online'] for r in rr})
        print('| %s | %d | %d | %s | %.2f | %s | %s |'
              % (os.path.basename(rd.rstrip('/')), len(rr), wall,
                 ' | '.join('%.0f' % v if abs(v) >= 10 else '%.2f' % v for v in med),
                 th, ','.join(ac), ' '.join(rs)))
    print()

    print('# per-update medians (median over updates of the within-update median)\n')
    hdr = '| run | updates | ' + ' | '.join(METRICS) + ' | throttle_s |'
    print(hdr); print('|' + '---|' * (len(METRICS) + 2))
    for rd in sys.argv[1:]:
        its = log_iters(rd); bd = boundaries(rd)
        per = {k: [] for k in METRICS}; ths = []
        for it, e, m in its:
            lo = bd.get(it - 1, 0); hi = bd.get(it, 10 ** 12)
            sel = [r for r in rows(rd) if lo <= int(r['epoch']) < hi]
            if not sel:
                continue
            for k in METRICS:
                per[k].append(st.median(float(r[k]) for r in sel))
            ths.append((float(sel[-1]['cg_throttled_us']) - float(sel[0]['cg_throttled_us'])) / 1e6)
        vals = [st.median(per[k]) for k in METRICS]
        print('| %s | %d | %s | %.2f |'
              % (os.path.basename(rd.rstrip('/')), len(per['sm_mhz']),
                 ' | '.join('%.0f' % v if abs(v) >= 10 else '%.2f' % v for v in vals),
                 sum(ths)))
    print()


if __name__ == '__main__':
    main()
