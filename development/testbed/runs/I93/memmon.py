#!/usr/bin/env python3
"""memmon.py OUT.csv PID STACK - every 5 s while PID lives: RELION rank memory (sum VmRSS, max VmHWM), cgroup memory
(current, anon, file), cgroup + host reclaim counters (pgscan/pgsteal/refaults/major faults), memory and IO pressure
(PSI 'some' total us), and stack page-cache residency (mincore). Evidence for or against memory pressure per run."""
import os, sys, time, glob
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), '../../tools'))
from mincore import resident  # noqa: E402

out, pid, stack = sys.argv[1], int(sys.argv[2]), sys.argv[3]


def kv(path, keys):
    d = {}
    try:
        for line in open(path):
            k, *v = line.split()
            if k in keys:
                d[k] = int(v[0])
    except OSError:
        pass
    return d


def psi(path):
    try:
        for line in open(path):
            if line.startswith('some'):
                return int(line.split('total=')[1])
    except OSError:
        pass
    return -1


def ranks():
    rss = hwm = n = 0
    for st in glob.glob('/proc/[0-9]*/status'):
        try:
            txt = open(st).read()
        except OSError:
            continue
        if 'Name:\trelion_refine_m' not in txt:
            continue
        n += 1
        for line in txt.splitlines():
            if line.startswith('VmRSS:'):
                rss += int(line.split()[1])
            elif line.startswith('VmHWM:'):
                hwm = max(hwm, int(line.split()[1]))
    return n, rss / 1e6, hwm / 1e6


CG = ('anon', 'file', 'pgscan', 'pgsteal', 'workingset_refault_file', 'pgmajfault')
HV = ('pgscan_kswapd', 'pgscan_direct', 'workingset_refault_file', 'pgmajfault')
with open(out, 'w') as f:
    f.write('epoch,nranks,rss_sum_GB,hwm_max_GB,cg_current_GB,cg_anon_GB,cg_file_GB,cg_pgscan,cg_pgsteal,cg_refault,'
            'cg_majflt,host_pgscan,host_refault,host_majflt,psi_mem_cg_us,psi_io_host_us,stack_res_GB\n')
    i = 0
    while True:
        try:
            os.kill(pid, 0)
        except OSError:
            break
        c = kv('/sys/fs/cgroup/memory.stat', CG)
        h = kv('/proc/vmstat', HV)
        cur = int(open('/sys/fs/cgroup/memory.current').read()) / 1e9
        n, rss, hwm = ranks()
        res = resident(stack)[0] / 1e9 if i % 4 == 0 else float('nan')
        f.write(f"{time.time():.0f},{n},{rss:.2f},{hwm:.2f},{cur:.2f},{c.get('anon', 0)/1e9:.2f},{c.get('file', 0)/1e9:.2f},"
                f"{c.get('pgscan', 0)},{c.get('pgsteal', 0)},{c.get('workingset_refault_file', 0)},{c.get('pgmajfault', 0)},"
                f"{h.get('pgscan_kswapd', 0) + h.get('pgscan_direct', 0)},{h.get('workingset_refault_file', 0)},"
                f"{h.get('pgmajfault', 0)},{psi('/sys/fs/cgroup/memory.pressure')},{psi('/proc/pressure/io')},{res:.2f}\n")
        f.flush()
        i += 1
        time.sleep(5)
