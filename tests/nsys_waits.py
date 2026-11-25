#!/usr/bin/env python3
"""Per-site decomposition of blocking copy calls (Q5b): for each cudaMemcpy* runtime call matched by correlationId to its
CUPTI MEMCPY record, split the host-side API duration into
  wait  = GPU copy start - API start   (host blocked behind earlier GPU work on the stream)
  copy  = GPU copy duration
  rest  = API duration - wait - copy    (driver/staging overhead)
and aggregate by E-step source line (same addr2line attribution as nsys_lines.py).
Usage: nsys_waits.py prof.sqlite BINARY [--top N]
"""
import argparse, collections, re, sqlite3, subprocess

ap = argparse.ArgumentParser(); ap.add_argument('db'); ap.add_argument('binary'); ap.add_argument('--top', type=int, default=25)
a = ap.parse_args(); FILES = ('acc_ml_optimiser_impl.h', 'acc_helper_functions_impl.h')
c = sqlite3.connect(a.db); S = dict(c.execute('select id, value from StringIds'))
addr = {}
for l in subprocess.run(['nm', '-C', '--defined-only', a.binary], capture_output=True, text=True).stdout.splitlines():
    p = l.split(' ', 2)
    if len(p) == 3 and p[1] in 'tTwW': addr.setdefault(p[2], int(p[0], 16))
relmods = {i for i, v in S.items() if v and v.endswith('/' + a.binary.rsplit('/', 1)[-1])}
cnt = collections.Counter()
tabs = {r[0] for r in c.execute("select name from sqlite_master where type='table'")}
src_tab = 'SAMPLING_CALLCHAINS' if 'SAMPLING_CALLCHAINS' in tabs else 'CUDA_CALLCHAINS'
for sym, m, ip in c.execute(f'select symbol, module, originalIP from {src_tab} where stackDepth < 12 limit 3000000'):
    if m in relmods and S.get(sym) in addr: cnt[(ip - addr[S[sym]]) // 4096 * 4096] += 1
base = cnt.most_common(1)[0][0]
mc = {r[0]: r[1:] for r in c.execute('select correlationId, start, end, copyKind, bytes from CUPTI_ACTIVITY_KIND_MEMCPY')}
calls = []
for st, en, name, cid, corr in c.execute('select start, end, nameId, callchainId, correlationId from CUPTI_ACTIVITY_KIND_RUNTIME'):
    raw = S.get(name, '')
    if 'Memcpy' not in raw or re.search(r'_(ptsz|ptds)_v\d+$', raw) or corr not in mc: continue
    calls.append((st, en, cid, mc[corr]))
need = {x[2] for x in calls}
chain = collections.defaultdict(list)
for cid, m, ip in c.execute('select id, module, originalIP from CUDA_CALLCHAINS order by id, stackDepth'):
    if cid in need: chain[cid].append(ip - base if m in relmods else None)
ips = sorted({x for v in chain.values() for x in v if x is not None}); loc = {}
for i in range(0, len(ips), 4000):
    ch = ips[i:i + 4000]
    out = subprocess.run(['addr2line', '-e', a.binary, '-a', '-i', '-f', '-C'] + [hex(x - 1) for x in ch], capture_output=True, text=True).stdout.splitlines()
    cur, buf = None, []
    for line in out + ['0xEND']:
        if line.startswith('0x'):
            if cur is not None: loc[cur + 1] = [(buf[j], buf[j + 1]) for j in range(0, len(buf) - 1, 2)]
            cur = int(line, 16) if line != '0xEND' else None; buf = []
        else: buf.append(line)
def site(ch):
    for ip in ch:
        if ip is None: continue
        for func, fl in loc.get(ip, []):
            f = fl.split(' ')[0]
            if f.split(':')[0].endswith(FILES): return f.rsplit('/', 1)[-1]
    return '(other)'
KIND = {1: 'H2D', 2: 'D2H', 8: 'D2D'}
agg = collections.defaultdict(lambda: [0, 0, 0, 0, 0, 0])
for st, en, cid, (gs, ge, kind, nb) in calls:
    k = (site(chain.get(cid, [])), KIND.get(kind, kind)); d = en - st
    wait = max(0, min(gs, en) - st); cp = max(0, min(ge, en) - max(gs, st)); rest = max(0, d - wait - cp)
    g = agg[k]; g[0] += 1; g[1] += d; g[2] += wait; g[3] += cp; g[4] += rest; g[5] += nb
print(f'# Blocking-copy decomposition — {a.db}\n\n| line | kind | calls | total ms | wait ms | copy ms | rest ms | mean µs (wait/copy/rest) | mean bytes |\n|---|---|---|---|---|---|---|---|---|')
for k, g in sorted(agg.items(), key=lambda kv: -kv[1][1])[:a.top]:
    n = g[0]; print(f'| `{k[0]}` | {k[1]} | {n:,} | {g[1]/1e6:.1f} | {g[2]/1e6:.1f} | {g[3]/1e6:.1f} | {g[4]/1e6:.1f} | {g[2]/n/1e3:.1f}/{g[3]/n/1e3:.1f}/{g[4]/n/1e3:.1f} | {g[5]/n:.0f} |')
