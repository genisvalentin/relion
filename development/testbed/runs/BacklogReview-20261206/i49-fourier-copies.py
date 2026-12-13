#!/usr/bin/env python3
"""Attribute I49 Fourier handoff copies in one CUDA trace; never score trace wall."""
import argparse
from pathlib import Path
import sqlite3
from collections import defaultdict

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument('directory', type=Path, help='run.log and exported trace.sqlite')
parser.add_argument('--partial', action='store_true', help='allow an incomplete reproduction for diagnosis')
args = parser.parse_args()
log = (args.directory / 'run.log').read_text(errors='replace')
complete = 'EXIT_CODE 0' in log.splitlines()
if not complete and not args.partial:
    parser.error('RELION child failed; cannot report a full trace')
trace = (args.directory / 'trace.sqlite').resolve()
assert trace.is_file()
with sqlite3.connect(trace.as_uri() + '?mode=ro', uri=True) as db:
    windows = list(db.execute('''
        select r.start, r.globalTid, k.start, k.end from CUPTI_ACTIVITY_KIND_KERNEL k
        join StringIds n on n.id=k.demangledName
        join CUPTI_ACTIVITY_KIND_RUNTIME r using(correlationId)
        where n.value like '%cuda_kernel_calcPowerSpectrum<double2>%'
          and k.end-k.start between 1 and 4999999999
        order by r.start'''))
    assert windows and len({row[1] for row in windows}) == 1, windows
    (tid,) = {row[1] for row in windows}
    copies = list(db.execute('''
        select r.start, r.end, m.start, m.end, n.value, m.bytes, e.label
        from CUPTI_ACTIVITY_KIND_RUNTIME r join CUPTI_ACTIVITY_KIND_MEMCPY m using(correlationId)
        join StringIds n on n.id=r.nameId join ENUM_CUDA_MEMCPY_OPER e on e.id=m.copyKind
        where r.globalTid=? and m.end-m.start between 1 and 4999999999
          and r.end-r.start between 1 and 4999999999
          and (e.label='Device-to-Host' or (e.label='Host-to-Array' and n.value like 'cudaMemcpy3D%'))
        order by r.start''', (tid,)))
    cuts = list(db.execute("select text, start, end from NVTX_EVENTS where text glob 'iter [0-9][0-9][0-9]' order by start"))

NS = 1_000_000
stats = defaultdict(list)
print('iteration Fourier_MiB spectrum_GPU_ms D2H_GPU_ms D2H_API_ms texture_H2A_GPU_ms texture_H2A_API_ms')
for i, (begin, _, k0, k1) in enumerate(windows):
    # Fixed benchmark dispatch: one double2 D2H of PPref.data followed by three texture uploads
    # (real, imaginary, packed real/imag). Prefer cut at next iteration's signature over a time cutoff.
    end = windows[i+1][0] if i+1 < len(windows) else float('inf')
    c = [x for x in copies if begin < x[0] < end]
    up = [x for x in c if x[-1] == 'Host-to-Array']
    assert len(up) == 3 and up[0][-2] == up[1][-2] and up[2][-2] == 2*up[0][-2], (i+1, up)
    size = sum(x[-2] for x in up)
    down = [x for x in c if x[0] < up[0][0] and x[-1] == 'Device-to-Host' and x[-2] == size]
    assert len(down) == 1, (i+1, size, down, up)
    if complete:
        assert i < len(cuts) and cuts[i][0] == f'iter {i+1:03d}', (i, cuts)
        _, lo, hi = cuts[i]
        assert lo <= begin <= up[-1][1] <= hi and 0 < hi-lo < 60_000_000_000, (i, up, cuts)
    row = (size / 2**20, (k1-k0)/NS, sum((x[3]-x[2])/NS for x in down),
           sum((x[1]-x[0])/NS for x in down), sum((x[3]-x[2])/NS for x in up),
           sum((x[1]-x[0])/NS for x in up))
    for j, value in enumerate(row): stats[j].append(value)
    print(i+1, *(f'{x:.3f}' for x in row))
if complete:
    assert len(cuts) == len(windows) == 21, (len(cuts), len(windows))
print('total', *(f'{sum(stats[j]):.3f}' for j in range(6)))
print('scope:', 'full rank 1' if complete else 'partial; not valid for a full-run budget')
print('API time includes queue/sync/driver work. Do not add device time to API time or infer wall savings.')
