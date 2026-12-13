#!/usr/bin/env python3
"""Per update: fine step in force (deg), resolution-required step 360/ceil(pi*D*res) [auto_resol_angles],
0.75*acc_rot [has_fine_enough_angular_sampling], from native run_itNNN_{sampling,model}.star."""
import math, re, glob, os
def sv(p, lab):
    m = re.search(r'^_%s\s+(\S+)' % lab, open(p).read(), re.M); return float(m.group(1)) if m else None
def accrot(p):  # first class row of model_classes: find column of rlnAccuracyRotations
    s = open(p).read(); blk = s.split('data_model_classes')[1]
    labs = re.findall(r'^_(rln\w+)', blk, re.M); i = labs.index('rlnAccuracyRotations')
    rows = [l for l in blk.splitlines() if l.strip() and not l.startswith(('_', 'loop_', 'data_', '#'))]
    return float(rows[0].split()[i])
T = '/opt/relion-opt-tools/testbed'
for name, run, fx in [('BG', 'runs/D0/traj-bg-head-1/run', 'L3.sh'), ('HA', 'runs/D0/traj-ha50k-head-1/run', 'HA50K.sh'),
                      ('RIB', 'runs/EMPIAR-10028/baseline-30k-r1', 'RIB30K.sh')]:
    D = float(re.search(r'--particle_diameter (\d+)', open(f'{T}/fixtures/{fx}').read()).group(1))
    print(f'\n## {name} (D = {D:g} Å)\n\n| update | order | fine step ° | resolution Å | resol-required step ° | 0.75·acc_rot ° | pass-3 gate (req < fine) | has_fine (fine < 0.75·acc) |\n|---|---|---|---|---|---|---|---|')
    its = sorted(int(re.search(r'_it(\d{3})_', f).group(1)) for f in glob.glob(f'{T}/{run}/run_it[0-9][0-9][0-9]_half1_model.star'))
    for t in its:
        if t < 2: continue
        smp = f'{T}/{run}/run_it{t:03d}_sampling.star'; mdl = f'{T}/{run}/run_it{t-1:03d}_half1_model.star'
        if not os.path.exists(smp): continue
        o = int(sv(smp, 'rlnHealpixOrder')); fine = 360. / (6 * 2 ** (o + 1))
        res = sv(mdl, 'rlnCurrentResolution'); req = 360. / math.ceil(math.pi * D / res); a = 0.75 * accrot(mdl)
        print(f'| {t} | {o}{" L" if o >= 4 else ""} | {fine:.3g} | {res:.2f} | {req:.2f} | {a:.2f} | {"ON" if req < fine else "off"} | {"yes" if fine < a else "no"} |')
