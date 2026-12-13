"""Aggregate nsys sqlite exports without loading them into memory.

Lessons encoded here: exports are multi-GB, so never copy them to the 512 MiB /tmp tmpfs
and point SQLite's temp store at disk (SQLITE_TMPDIR) for GROUP BY; trace with ``-t cuda``
for timing-sensitive questions (``osrt`` doubled L3 wall time and inflates API durations)."""
import os, sqlite3, tempfile
from pathlib import Path

MEM_KIND = {0: 'pageable', 1: 'pinned', 2: 'device', 3: 'array', 4: 'managed', 5: 'device_static', 6: 'managed_static', 7: 'unknown'}
COPY_KIND = {1: 'HtoD', 2: 'DtoH', 3: 'HtoA', 4: 'AtoH', 8: 'DtoD', 10: 'PtoP'}


def _connect(path, tmpdir=None):
    tmp = tmpdir or Path(path).resolve().parent / '.sqltmp'
    Path(tmp).mkdir(exist_ok=True)
    os.environ['SQLITE_TMPDIR'] = str(tmp)
    c = sqlite3.connect(f'file:{Path(path).resolve()}?mode=ro', uri=True)
    # SQLite caches its temp directory at first use, so the env var alone is not enough once the
    # module has created any temp file in this process; the (deprecated but supported) pragma is.
    c.execute(f"pragma temp_store_directory = '{Path(tmp).resolve()}'")
    c.execute('pragma temp_store = 1')
    return c, Path(tmp)


def _tables(c):
    return {r[0] for r in c.execute("select name from sqlite_master where type='table'")}


def union_seconds(rows):
    busy = 0; cs = ce = None
    for s, e in rows:
        if cs is None or s > ce:
            if cs is not None: busy += ce - cs
            cs, ce = s, e
        elif e > ce:
            ce = e
    return (busy + (ce - cs if cs is not None else 0)) / 1e9


def summarize(path, top=15, tmpdir=None):
    c, tmp = _connect(path, tmpdir)
    try:
        t = _tables(c)
        out = {'file': str(path)}
        if 'CUPTI_ACTIVITY_KIND_KERNEL' not in t:
            out['kernels'] = None
            return out
        s0, s1, n, ksum = c.execute('select min(start), max(end), count(*), sum(end-start) from CUPTI_ACTIVITY_KIND_KERNEL').fetchone()
        span = (s1 - s0) / 1e9
        out.update(span_s=span, kernel_launches=n, kernel_sum_s=ksum / 1e9)
        out['top_kernels'] = [{'name': name, 'seconds': sec, 'share': sec * 1e9 / ksum, 'count': cnt, 'avg_us': avg}
                              for name, sec, cnt, avg in c.execute(
            'select s.value, sum(k.end-k.start)/1e9, count(*), avg(k.end-k.start)/1e3 from CUPTI_ACTIVITY_KIND_KERNEL k '
            'join StringIds s on s.id=k.shortName group by k.shortName order by 2 desc limit ?', (top,))]
        out['gpu_busy_kernels_s'] = union_seconds(c.execute('select start, end from CUPTI_ACTIVITY_KIND_KERNEL order by start'))
        out['gpu_busy_kernels_fraction'] = out['gpu_busy_kernels_s'] / span if span else None
        if 'CUPTI_ACTIVITY_KIND_MEMCPY' in t:
            out['memcpy'] = [{'copy': COPY_KIND.get(ck, ck), 'src': MEM_KIND.get(sk, sk), 'dst': MEM_KIND.get(dk, dk),
                              'count': cnt, 'GB': b / 1e9, 'gpu_s': g / 1e9, 'avg_bytes': b / cnt}
                             for ck, sk, dk, cnt, b, g in c.execute(
                'select copyKind, srcKind, dstKind, count(*), sum(bytes), sum(end-start) from CUPTI_ACTIVITY_KIND_MEMCPY '
                'group by copyKind, srcKind, dstKind order by 4 desc')]
        if 'CUPTI_ACTIVITY_KIND_RUNTIME' in t:
            out['api'] = [{'name': name, 'seconds': sec, 'count': cnt, 'avg_us': sec * 1e6 / cnt}
                          for name, sec, cnt in c.execute(
                'select s.value, sum(r.end-r.start)/1e9, count(*) from CUPTI_ACTIVITY_KIND_RUNTIME r '
                'join StringIds s on s.id=r.nameId group by r.nameId order by 2 desc limit ?', (top,))]
            # API time of copies split by host memory kind (correlation join)
            if 'CUPTI_ACTIVITY_KIND_MEMCPY' in t:
                out['memcpy_api_by_kind'] = [{'copy': COPY_KIND.get(ck, ck), 'host_kind': MEM_KIND.get(hk, hk), 'count': cnt, 'api_s': a / 1e9,
                                              'api_avg_us': a / 1e3 / cnt}
                                             for ck, hk, cnt, a in c.execute(
                    'select m.copyKind, case when m.copyKind=1 then m.srcKind else m.dstKind end, count(*), sum(r.end-r.start) '
                    'from CUPTI_ACTIVITY_KIND_MEMCPY m join CUPTI_ACTIVITY_KIND_RUNTIME r on r.correlationId=m.correlationId '
                    'where m.copyKind in (1,2) group by 1,2 order by 4 desc')]
        return out
    finally:
        c.close()
        for f in tmp.glob('*'):
            f.unlink()
        tmp.rmdir()
