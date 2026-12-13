"""Prove that the live L5 launches use one exact-sized CUDA allocation per worker."""
import json
from pathlib import Path
import re
import sqlite3
import sys

root = Path(__file__).resolve().parent / 'trace'

def summarize(label):
    run = root / label
    c = sqlite3.connect(f'file:{run / "cuda.sqlite"}?mode=ro', uri=True)
    geometries = set(re.findall(r'^D2C O=\d+ T=(\d+) P=(\d+) ',
                               (run / 'profile.log').read_text(), re.M))
    ((t, p),) = [tuple(map(int, item)) for item in geometries]
    size = ((2 * t * p + 2 * p + t + 8) * 4 + 7) // 8 * 8
    allocations = list(c.execute('''SELECT m.memoryOperationType, m.address, r.globalTid
        FROM CUDA_GPU_MEMORY_USAGE_EVENTS m LEFT JOIN CUPTI_ACTIVITY_KIND_RUNTIME r USING (correlationId)
        WHERE bytes=?''', (size,)))
    workers = dict(c.execute('''SELECT r.globalTid, count(*) FROM CUPTI_ACTIVITY_KIND_KERNEL k
        JOIN StringIds s ON s.id=k.shortName JOIN CUPTI_ACTIVITY_KIND_RUNTIME r USING (correlationId)
        WHERE s.value='prep_kernel' GROUP BY r.globalTid'''))
    counts = dict(c.execute('''SELECT s.value, count(*) FROM CUPTI_ACTIVITY_KIND_RUNTIME r
        JOIN StringIds s ON s.id=r.nameId WHERE s.value LIKE 'cudaEventRecord%'
        OR s.value LIKE 'cudaStreamSynchronize%' GROUP BY s.value'''))
    return dict(bytes=size, allocations=allocations, tiled_workers=workers, runtime_counts=counts)

def assert_reuse(on):
    assert len(on['tiled_workers']) == 4 and sum(on['tiled_workers'].values()) == 1000, on
    alloc = [item for item in on['allocations'] if item[0] == 0]
    free = [item for item in on['allocations'] if item[0] == 1]
    assert len(alloc) == len(free) == 4, 'expected one retained allocation and teardown per L5 CUDA worker'
    assert {item[2] for item in alloc} == set(on['tiled_workers']), on
    assert {item[1] for item in alloc} == {item[1] for item in free}, on

if len(sys.argv) > 1:
    result = summarize(sys.argv[1]); print(json.dumps(result, indent=2), flush=True); assert_reuse(result)
else:
    off, on = (summarize(label) for label in ('off', 'on'))
    print(json.dumps(dict(off=off, on=on), indent=2), flush=True)
    assert_reuse(on)
    assert not off['allocations'], off
    assert sum(off['tiled_workers'].values()) == sum(on['tiled_workers'].values()) == 1000
    records = lambda row: sum(val for key, val in row['runtime_counts'].items() if key.startswith('cudaEventRecord'))
    assert records(off) - records(on) == 1000, (records(off), records(on))
