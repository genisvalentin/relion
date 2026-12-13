#!/usr/bin/env python3
"""I63 per-rank memory sampler: memmon.py OUT.csv MPIRUN_PID [interval_s]

Every interval (default 2 s) while MPIRUN_PID lives: for every relion_refine* process on the host (the GPU lock
guarantees one run at a time), its MPI rank
(OMPI_COMM_WORLD_RANK from /proc/PID/environ), VmRSS and VmHWM (MiB); the device memory nvidia-smi reports for the
process (MiB; matched by PID, else by process count/order and flagged), the device-wide used memory and the
container cgroup memory.current. Non-intrusive: reads /proc and nvidia-smi only.
"""
import csv, os, subprocess, sys, time

out, root = sys.argv[1], int(sys.argv[2])
dt = float(sys.argv[3]) if len(sys.argv) > 3 else 2.0


def children(pid):
    kids, todo = [], [pid]
    while todo:
        p = todo.pop()
        try:
            with open(f'/proc/{p}/task/{p}/children') as f:
                c = [int(x) for x in f.read().split()]
        except OSError:
            c = []
        kids += c
        todo += c
    return kids


def status(pid):
    d = {}
    try:
        with open(f'/proc/{pid}/status') as f:
            for line in f:
                k, _, v = line.partition(':')
                if k in ('Name', 'VmRSS', 'VmHWM'):
                    d[k] = v.strip()
    except OSError:
        return None
    return d


ranks = {}


def rank(pid):
    if pid not in ranks:
        try:
            env = open(f'/proc/{pid}/environ', 'rb').read().split(b'\0')
            r = [e.split(b'=', 1)[1].decode() for e in env if e.startswith(b'OMPI_COMM_WORLD_RANK=')]
            ranks[pid] = int(r[0]) if r else -1
        except OSError:
            ranks[pid] = -1
    return ranks[pid]


def kib(s):
    return int(s.split()[0]) / 1024.0 if s else -1.0


with open(out, 'w', newline='') as fh:
    w = csv.writer(fh)
    w.writerow(['epoch', 'rank', 'pid', 'rss_MiB', 'hwm_MiB', 'gpu_MiB', 'gpu_match', 'dev_used_MiB', 'cg_current_MiB'])
    while os.path.exists(f'/proc/{root}'):
        now = time.time()
        procs = []
        # all relion_refine* processes (nsys re-parents the traced followers outside mpirun's tree; one run at a time)
        for p in [int(x) for x in os.listdir('/proc') if x.isdigit()]:
            st = status(p)
            if st and st.get('Name', '').startswith('relion_refine'):
                procs.append((rank(p), p, st))
        try:
            q = subprocess.run(['nvidia-smi', '--query-compute-apps=pid,used_memory', '--format=csv,noheader,nounits'],
                               capture_output=True, text=True, timeout=10).stdout
            apps = [tuple(int(x) for x in l.split(',')) for l in q.strip().splitlines() if l.strip()]
            g = subprocess.run(['nvidia-smi', '--query-gpu=memory.used', '--format=csv,noheader,nounits'],
                               capture_output=True, text=True, timeout=10).stdout.strip()
            dev_used = float(g.splitlines()[0]) if g else -1.0
        except Exception:
            apps, dev_used = [], -1.0
        try:
            cg = int(open('/sys/fs/cgroup/memory.current').read()) / 1048576.0
        except OSError:
            cg = -1.0
        bypid = dict(apps)
        followers = sorted([x for x in procs if x[0] > 0])
        for r, p, st in sorted(procs):
            gm, how = -1.0, 'none'
            if p in bypid:
                gm, how = float(bypid[p]), 'pid'
            elif r > 0 and len(apps) == len(followers):
                # container PID namespace: nvidia-smi lists host PIDs; assume ascending host PID = ascending rank start
                gm, how = float(sorted(apps)[followers.index((r, p, st))][1]), 'order'
            w.writerow([f'{now:.1f}', r, p, f'{kib(st.get("VmRSS")):.0f}', f'{kib(st.get("VmHWM")):.0f}', f'{gm:.0f}', how,
                        f'{dev_used:.0f}', f'{cg:.0f}'])
        fh.flush()
        time.sleep(dt)
