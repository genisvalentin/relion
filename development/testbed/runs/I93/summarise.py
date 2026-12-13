#!/usr/bin/env python3
"""I93 arm summary: summarise.py RUN_DIR T_START T_END BUILD 'ENV...' -> RUN_DIR/summary.json (+ mstep.txt).
Start-up = launch -> run_it000_optimiser.star mtime; teardown = last run_* file mtime -> exit of fixtures/L3.sh."""
import sys, os, re, json, glob

d, t0, t1, build, env = sys.argv[1], float(sys.argv[2]), float(sys.argv[3]), sys.argv[4], sys.argv[5]
log = open(os.path.join(d, 'run.log'), errors='replace').read()
its = sorted(glob.glob(os.path.join(d, 'run_it[0-9][0-9][0-9]_optimiser.star')))
mt = [os.path.getmtime(p) for p in its]
per = {os.path.basename(b)[6:9].lstrip('0') or '0': round(t_1 - t_0, 2) for b, t_0, t_1 in zip(its[1:], mt, mt[1:])}
fin = os.path.join(d, 'run_model.star')
if os.path.exists(fin) and mt:
    per['final'] = round(os.path.getmtime(fin) - mt[-1], 2)
last = max([os.path.getmtime(p) for p in glob.glob(os.path.join(d, 'run_*'))] or [t1])
g = lambda pat: re.findall(pat, log)
r = dict(build=build, env=env,
         wall=float((g(r'WALL_SECONDS (\S+)') or ['nan'])[-1]), exit=(g(r'EXIT_CODE (\S+)') or ['?'])[-1],
         startup=round(mt[0] - t0, 2) if mt else None, teardown=round(t1 - last, 2),
         final_res=(g(r'Final resolution \(without masking\) is: (\S+)') or [None])[-1],
         masked=(g(r'MASKED_RES (\S+)') or [None])[-1], per_iter=per,
         i93=[l.strip() for l in log.splitlines() if l.strip().startswith('I93:')],
         i86_tab=g(r'I86_TAB images (\d+) skipped (\d+)'),
         i86_tab_check=[l.strip() for l in log.splitlines() if 'I86_TAB_CHECK' in l or 'I86_WGRP_CHECK' in l][:8],
         i82_used=len(g(r'I82_FINE_JOBS_USED')), i82_checks=g(r'I82_FINE_JOBS rank=\d+ iter=\d+ checks=(\d+)'),
         errors=[l.strip() for l in log.splitlines() if 'ERROR' in l or 'MISMATCH' in l][:5],
         host=(g(r'HOST_LOADAVG ([^\n]*)') or [None])[0])
ms = [l for l in log.splitlines() if l.startswith('MSTEP ')]
if ms:
    open(os.path.join(d, 'mstep.txt'), 'w').write('\n'.join(ms) + '\n')
    r['mstep_lines'] = len(ms)
json.dump(r, open(os.path.join(d, 'summary.json'), 'w'), indent=1)
short = {k: r[k] for k in ('wall', 'exit', 'startup', 'teardown', 'masked', 'i82_used', 'i86_tab', 'errors')}
short['it'] = {k: per.get(k) for k in ('1', '2', 'final')}
print('I93_ARM', os.path.basename(d), json.dumps(short))
