#!/usr/bin/env python3
"""MPI rank wrapper (fixture RANK_WRAPPER): runs the rank, then records its exact CPU (getrusage of the child via wait4)
and wall to OUTDIR/rank<OMPI_COMM_WORLD_RANK>.json. Usage: i56_rankwrap.py OUTDIR cmd..."""
import json, os, subprocess, sys, time
out = sys.argv[1]; cmd = sys.argv[2:]
os.makedirs(out, exist_ok=True)
rank = os.environ.get('OMPI_COMM_WORLD_RANK', 'x')
t0 = time.time(); p = subprocess.Popen(cmd)
_, st, ru = os.wait4(p.pid, 0); p.returncode = os.waitstatus_to_exitcode(st)
wall = time.time() - t0
json.dump({'rank': rank, 'pid': p.pid, 'wall_s': wall, 'utime_s': ru.ru_utime, 'stime_s': ru.ru_stime,
           'cpu_util_cores': (ru.ru_utime + ru.ru_stime) / wall, 'maxrss_kb': ru.ru_maxrss,
           'exit': p.returncode}, open(f'{out}/rank{rank}.json', 'w'))
sys.exit(p.returncode)
