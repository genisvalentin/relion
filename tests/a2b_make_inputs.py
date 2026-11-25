#!/usr/bin/env python3
"""A2b test inputs (written to runs/A2b/inputs):
  sub<N>.star   first N particles of fixtures/sub1000.star (optics table kept) -> short final MPI/serial assignments
  refs_K<k>.star  model_classes table with k references (copies of the L2 reference) -> every class active in the
                  coarse pass of iteration 1 (a STAR --ref disables random seed classes, unlike --K k)"""
import os, shutil, sys
T = '/opt/relion-opt-tools/testbed'
OUT = f'{T}/runs/A2b/inputs'
REF = '/workspace/projects/RELION-opt/benchmark-dataset/PrecalculatedResults/Refine3D/job019/run_class001.mrc'
os.makedirs(OUT, exist_ok=True)
lines = open(f'{T}/fixtures/sub1000.star').read().split('\n')
i = next(k for k, l in enumerate(lines) if l.startswith('data_particles'))
head, body = lines[:i], lines[i:]
hdr, rows = [], []
for l in body:
    if rows or (l.strip() and not l.startswith(('data_', 'loop_', '_rln', '#'))):
        if l.strip(): rows.append(l)
    else:
        hdr.append(l)
assert len(rows) == 1000, len(rows)
for n in map(int, sys.argv[1:] or [961, 967, 968, 969, 991, 997, 998, 999]):
    open(f'{OUT}/sub{n}.star', 'w').write('\n'.join(head + hdr + rows[:n]) + '\n')
for k in (2, 3):
    refs = []
    for j in range(k):
        p = f'{OUT}/ref{j + 1}.mrc'
        if not os.path.lexists(p): os.symlink(REF, p)
        refs.append(p)
    open(f'{OUT}/refs_K{k}.star', 'w').write('\ndata_model_classes\n\nloop_\n_rlnReferenceImage #1\n' + '\n'.join(refs) + '\n')
print('inputs in', OUT)
