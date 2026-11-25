#!/usr/bin/env python3
"""Column-wise byte comparison of the particles table of two run_it001_data.star files: prints, per column, the number
of particles whose value string differs. Usage: a2_colcmp.py A.star B.star"""
import sys
def table(p):
    lines = open(p).read().split('\n'); i = 0
    while not lines[i].startswith('data_particles'): i += 1
    cols = []; rows = []
    for l in lines[i:]:
        if l.startswith('_rln'): cols.append(l.split()[0]); continue
        if cols and l.strip() and not l.startswith('loop_'): rows.append(l.split())
    return cols, rows
ca, ra = table(sys.argv[1]); cb, rb = table(sys.argv[2])
assert ca == cb and len(ra) == len(rb)
diff = {c: sum(1 for x, y in zip(ra, rb) if x[k] != y[k]) for k, c in enumerate(ca)}
print(f"{len(ra)} particles; columns differing: " + (", ".join(f"{c}={n}" for c, n in diff.items() if n) or "none"))
