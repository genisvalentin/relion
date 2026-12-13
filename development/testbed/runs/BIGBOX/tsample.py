#!/usr/bin/env python3
"""Sample thread states of relion_refine_mpi processes: python3 tsample.py SECONDS [PERIOD]."""
import os, sys, time, collections
dur = float(sys.argv[1]); per = float(sys.argv[2]) if len(sys.argv) > 2 else 0.05
def pids():
    out = []
    for p in os.listdir('/proc'):
        if p.isdigit():
            try:
                if 'relion_refine_mpi' in open(f'/proc/{p}/cmdline').read(): out.append(p)
            except OSError: pass
    return out
hz = os.sysconf('SC_CLK_TCK')
st = collections.defaultdict(collections.Counter); cpu0 = {}; cpu1 = {}
t0 = time.time(); n = 0
while time.time() - t0 < dur:
    for p in pids():
        try: tids = os.listdir(f'/proc/{p}/task')
        except OSError: continue
        for t in tids:
            try:
                s = open(f'/proc/{p}/task/{t}/stat').read()
                f = s[s.rfind(')') + 2:].split()
                state = f[0]; c = int(f[11]) + int(f[12])
                w = open(f'/proc/{p}/task/{t}/wchan').read().strip() if state != 'R' else 'R'
                k = (p, t); st[k][state if state == 'R' else w] += 1
                cpu0.setdefault(k, c); cpu1[k] = c
            except OSError: pass
    n += 1; time.sleep(per)
el = time.time() - t0
rows = []
for k, c in st.items():
    tot = sum(c.values()); used = (cpu1[k] - cpu0[k]) / hz / el
    rows.append((used, k, tot, c))
rows.sort(reverse=True)
print(f'samples {n} over {el:.1f}s')
for used, k, tot, c in rows[:16]:
    print(f'pid {k[0]} tid {k[1]} cpu {used*100:5.1f}%  ' + '  '.join(f'{w}={100*v/tot:.0f}%' for w, v in c.most_common(4)))
