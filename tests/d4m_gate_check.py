#!/usr/bin/env python3
"""D4 pass-3 gate check: recompute the logged 'D4P3 it=k gate=.. req=.. fine=..' values from the STAR files.
req(k)  = 360 / ceil(pi * particle_diameter / rlnCurrentResolution of run_it(k-1)_half1_model.star)
          (the model STAR stores the resolution in A; RELION's mymodel.current_resolution is its inverse, 1/A)
fine(k) = 360 / (6 * 2^(rlnHealpixOrder of run_itk_sampling.star + rlnAdaptiveOversampleOrder))
gate    = on iff req < fine.
Usage: d4m_gate_check.py RUN.log RUN_DIR [PREFIX_RUN_DIR for iterations not in RUN_DIR]"""
import sys, re, math, os


def star_val(path, label):
    for l in open(path):
        if l.startswith(label + ' ') or l.startswith(label + '\t'):
            return l.split()[1]
    raise KeyError(f'{label} not in {path}')


log, run = sys.argv[1], sys.argv[2]
pre = sys.argv[3] if len(sys.argv) > 3 else None
def f(it, suffix):
    p = os.path.join(run, f'run_it{it:03d}_{suffix}')
    if not os.path.exists(p) and pre:
        p = os.path.join(pre, f'run_it{it:03d}_{suffix}')
    return p
n = bad = 0
print('| it | log gate | log req | log fine | model it-1 CurrentResolution (A) | order | adaptive | req (hand) | fine (hand) | gate (hand) | match |')
print('|---|---|---|---|---|---|---|---|---|---|---|')
for l in open(log, errors='replace'):
    m = re.search(r'D4P3 it=(\d+) gate=(on|off) req=([\d.eE+-]+) fine=([\d.eE+-]+)', l)
    if not m: continue
    k = int(m.group(1)); g = m.group(2); req = float(m.group(3)); fine = float(m.group(4))
    res = float(star_val(f(k - 1, 'half1_model.star'), '_rlnCurrentResolution'))
    diam = float(star_val(f(k, 'optimiser.star'), '_rlnParticleDiameter'))
    ad = int(star_val(f(k, 'optimiser.star'), '_rlnAdaptiveOversampleOrder'))
    order = int(star_val(f(k, 'sampling.star'), '_rlnHealpixOrder'))
    hreq = 360. / math.ceil(math.pi * diam / res)
    hfine = 360. / (6 * round(2 ** (order + ad)))
    hg = 'on' if hreq < hfine else 'off'
    ok = abs(hreq - req) <= 1e-4 * hreq and abs(hfine - fine) <= 1e-6 * hfine and hg == g
    n += 1; bad += (not ok)
    print(f'| {k} | {g} | {req} | {fine} | {res} | {order} | {ad} | {hreq:.6g} | {hfine:.6g} | {hg} | {"yes" if ok else "NO"} |')
print(f'\n{n} gate lines, {bad} mismatches')
