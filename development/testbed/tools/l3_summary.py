"""Summarise an L3 auto-refine run dir + log: wall, final resolution, iterations, per-iteration E-step and sampling."""
import sys, re, os, glob, json
log, d = sys.argv[1], sys.argv[2]
L = open(log).read()
res = re.findall(r'Final resolution \(without masking\) is: (\S+)', L)
wall = re.findall(r'WALL_SECONDS (\S+)', L); rc = re.findall(r'EXIT_CODE (\S+)', L)
rows = []
it = None; o = t = None
for line in L.splitlines():
    m = re.match(r'\s*Expectation iteration (\d+)', line)
    if m: it = int(m.group(1))
    m = re.match(r'\s*OrientationalSampling= (\S+) NrOrientations= (\S+)', line)
    if m: o = (float(m.group(1)), int(m.group(2)))
    m = re.match(r'\s*TranslationalSampling= (\S+) NrTranslations= (\S+)', line)
    if m: t = (float(m.group(1)), int(m.group(2)))
    m = re.match(r'expectation\s+: (\S+) sec', line)
    if m and it is not None: rows.append(dict(iter=it, ang=o[0] if o else None, ntrans=t[1] if t else None, E=float(m.group(1)))); it = None
out = dict(log=log, wall=float(wall[-1]) if wall else None, exit=rc[-1] if rc else None,
           final_res=float(res[-1]) if res else None, n_iter=len(rows), E_sum=round(sum(r['E'] for r in rows), 1), iters=rows)
print(json.dumps({k: v for k, v in out.items() if k != 'iters'}))
for r in rows: print('  it%-3d ang %-9s ntr %-4s E %.1f' % (r['iter'], r['ang'], r['ntrans'], r['E']))
json.dump(out, open(os.path.splitext(log)[0] + '_summary.json', 'w'), indent=1)
