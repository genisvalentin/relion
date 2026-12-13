"""Count the phase-sized H2D copies in uninstrumented sub200 off/on traces."""
import json
from pathlib import Path
import re
import sqlite3

root = Path(__file__).resolve().parent
result = {}
for regime in ('G3', 'L5'):
    check = (root / regime / 'check/on/stderr.txt').read_text()
    values, = {int(v) for v in re.findall(r'^Q5_TRANSLATION .*? values=(\d+)', check, re.M)}
    phase_bytes = 4 * values # single-precision accelerated CUDA build
    runs = {}
    for mode in ('off', 'on'):
        db = root / regime / 'trace' / mode / 'trace.sqlite'
        with sqlite3.connect(db.as_uri() + '?mode=ro', uri=True) as c:
            copies = dict(c.execute('''SELECT m.bytes, COUNT(*) FROM CUPTI_ACTIVITY_KIND_MEMCPY m
                JOIN ENUM_CUDA_MEMCPY_OPER kind ON m.copyKind=kind.id
                WHERE kind.name='CUDA_MEMCPY_KIND_HTOD' GROUP BY m.bytes'''))
            api = dict(c.execute('''SELECT s.value, COUNT(*) FROM CUPTI_ACTIVITY_KIND_RUNTIME r
                JOIN StringIds s ON s.id=r.nameId WHERE s.value LIKE 'cudaEventRecord%'
                OR s.value LIKE 'cudaStreamWaitEvent%' GROUP BY s.value'''))
        runs[mode] = dict(phase_h2d=copies[phase_bytes], total_h2d=sum(copies.values()), api=api)
    result[regime] = dict(phase_bytes=phase_bytes, **runs)
(root / 'trace-summary.json').write_text(json.dumps(result, indent=2) + '\n')
for regime, row in result.items():
    print(regime, row, flush=True)
    off, on = row['off'], row['on']
    assert (off['phase_h2d'], on['phase_h2d']) == (400, 200), 'expected exactly two vs one phase H2D per particle'
    assert off['total_h2d'] - on['total_h2d'] == 200, 'unexpected delta in other H2Ds'
    assert off['api']['cudaEventRecord_v3020'] - on['api']['cudaEventRecord_v3020'] == 200, 'expected one fewer allocator retirement event per particle'
    for api in ('cudaEventRecord_ptsz_v7000', 'cudaStreamWaitEvent_ptsz_v7000'):
        assert off['api'][api] == on['api'][api] == 1600, 'changed stream fork/join count'
