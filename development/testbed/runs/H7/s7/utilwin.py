#!/usr/bin/env python3
"""NVML utilization.gpu readings (runmon.csv, 10 s cadence) inside iteration windows of finished L3 arms.
Window edges are the mtimes of run_itNNN_optimiser.star (end of iteration NNN).
usage: utilwin.py ARM_DIR...   (each ARM_DIR holds runmon.csv and run/)"""
import csv, os, sys

def win(d, a, b):
    ta = os.path.getmtime(f'{d}/run/run_it{a:03d}_optimiser.star')
    tb = os.path.getmtime(f'{d}/run/run_it{b:03d}_optimiser.star')
    return ta, tb

print(f'{"arm":28s} {"global it3-10 util% (n)":>26s} {"local it11-20 util% (n)":>26s}  sm_mhz(local)')
for d in sys.argv[1:]:
    rows = list(csv.DictReader(open(f'{d}/runmon.csv')))
    out = []
    for a, b in ((2, 10), (10, 20)):
        try:
            ta, tb = win(d, a, b)
        except OSError:
            out.append(('-', 0, [])); continue
        sel = [r for r in rows if ta <= float(r['epoch']) <= tb and r['util'] not in ('', None)]
        u = [float(r['util']) for r in sel]
        out.append((f'{sum(u)/len(u):.0f}' if u else '-', len(u), [r['sm_mhz'] for r in sel]))
    print(f'{os.path.basename(d.rstrip("/")):28s} {out[0][0]:>20s} ({out[0][1]})  {out[1][0]:>20s} ({out[1][1]})  {",".join(out[1][2])}')
