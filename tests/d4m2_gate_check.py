#!/usr/bin/env python3
"""D4 mover M2 pass-A gate check: for every 'D4M2P3 it=k passA_gate=.. req=.. fine=..' line recompute
fine_A = 360 / (6 * 2^(passA_order + rlnAdaptiveOversampleOrder)) (passA_order from the 'D4M2 iter=k ... passA_order=' line),
req from the same update's 'D4P3 it=k ... req=' line (itself checked by d4m_gate_check.py), and gate = req < fine_A.
Usage: d4m2_gate_check.py RUN.log OPTIMISER.star"""
import sys, re

log, opt = sys.argv[1], sys.argv[2]
ao = None
for l in open(opt):
    if l.startswith('_rlnAdaptiveOversampleOrder'): ao = int(l.split()[1])
d4p3, ga, order = {}, {}, {}
for l in open(log, errors='replace'):
    m = re.match(r'\s*D4P3 it=(\d+) gate=(\w+) req=([\d.e+-]+) fine=([\d.e+-]+)', l)
    if m: d4p3[int(m.group(1))] = (m.group(2), float(m.group(3)), float(m.group(4)))
    m = re.match(r'\s*D4M2P3 it=(\d+) passA_gate=(\w+) req=([\d.e+-]+) fine=([\d.e+-]+)', l)
    if m: ga[int(m.group(1))] = (m.group(2), float(m.group(3)), float(m.group(4)))
    m = re.match(r'\s*D4M2 iter=(\d+) .*passA_order=(\d+)', l)
    if m: order[int(m.group(1))] = int(m.group(2))
bad = 0
for it in sorted(ga):
    g, req, fine = ga[it]
    fexp = 360. / (6 * 2 ** (order[it] + ao))
    gexp = 'on' if d4p3[it][1] < fexp else 'off'
    ok = abs(fine - fexp) <= 1e-5 * fexp and abs(req - d4p3[it][1]) <= 1e-6 * req and g == gexp
    bad += not ok
    print(f"it{it}: passA gate={g} req={req} fine={fine} | recomputed fine={fexp:.6g} gate={gexp} | native D4P3 gate={d4p3[it][0]} fine={d4p3[it][2]} | ok={ok}")
print('passA gate lines', len(ga), 'mismatches', bad)
sys.exit(1 if bad or not ga else 0)
