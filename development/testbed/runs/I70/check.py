#!/usr/bin/env python3
"""I70: FourierBoxSize records of the I60 build in multi-body replays (runs/I70/<campaign>).

Per run: exactly one record per expectation iteration (one optics group), never one per body; fine = the
_rlnCurrentImageSize of the iteration's output model STAR (half 1, body 1; every body STAR must agree, the window is
shared); coarse <= fine. Prints the records and writes check.json.
"""
import json, re, sys
from pathlib import Path
REC = re.compile(r'^ FourierBoxSize: iteration=(\d+) optics_group=(\d+) coarse=(\d+) fine=(\d+|n/a) Fourier_pixels$', re.M)
IT = re.compile(r'^ Expectation iteration (\d+)\b', re.M)
CUR = re.compile(r'^_rlnCurrentImageSize\s+(\d+)\s*$', re.M)
out, ok = {}, True
for d in sorted(Path(sys.argv[1]).glob('*-W70.*')):
    log = (d / 'run.log').read_text(errors='replace')
    recs = [(int(i), int(g), int(c), None if f == 'n/a' else int(f)) for i, g, c, f in REC.findall(log)]
    its = [int(x) for x in IT.findall(log)]
    res = dict(records=recs, iterations=its, problems=[])
    if [r[0] for r in recs] != its:
        res['problems'].append('records per iteration differ from the expectation iterations')
    for i, g, c, f in recs:
        stars = sorted(d.glob(f'run_it{i:03d}_half1_body*_model.star')) or sorted(d.glob('run_body*_model.star')) or \
            sorted(d.glob(f'run_it{i:03d}_half1_model.star')) or sorted(d.glob('run_model.star'))
        sizes = sorted({int(m) for s in stars for m in CUR.findall(s.read_text())})
        res.setdefault('model_current_size', {})[i] = sizes
        if f is None or len(sizes) != 1 or f != sizes[0]:
            res['problems'].append(f'iteration {i}: fine {f} vs model current size {sizes} ({[s.name for s in stars]})')
        if f is not None and c > f:
            res['problems'].append(f'iteration {i}: coarse {c} > fine {f}')
    ok &= not res['problems']
    out[d.name] = res
    print(d.name, recs, res.get('model_current_size'), res['problems'])
Path(sys.argv[1], 'check.json').write_text(json.dumps(out, indent=1) + '\n')
print('I70_CHECK', 'PASS' if ok and out else 'FAIL')
sys.exit(0 if ok and out else 1)
