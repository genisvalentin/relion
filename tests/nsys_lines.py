#!/usr/bin/env python3
"""Line-level host-cost attribution for an nsys sqlite (fp CPU sampling + CUDA API backtraces) on a -g PIE RELION build.

Each CPU sample, and each CUDA runtime call weighted by its duration, is charged to the innermost source line that lies
in one of the E-step driver files (default: acc_ml_optimiser_impl.h, acc_helper_functions_impl.h), found by expanding
inlined frames with addr2line -i over the RELION frames from the leaf upward.
Usage: nsys_lines.py prof.sqlite BINARY [--files a,b] [--top N]
"""
import argparse, bisect, collections, re, sqlite3, subprocess

ap = argparse.ArgumentParser(); ap.add_argument('db'); ap.add_argument('binary')
ap.add_argument('--files', default='acc_ml_optimiser_impl.h,acc_helper_functions_impl.h'); ap.add_argument('--top', type=int, default=30)
a = ap.parse_args(); FILES = a.files.split(',')
c = sqlite3.connect(a.db); S = dict(c.execute('select id, value from StringIds'))
addr = {}
for l in subprocess.run(['nm', '-C', '--defined-only', a.binary], capture_output=True, text=True).stdout.splitlines():
    p = l.split(' ', 2)
    if len(p) == 3 and p[1] in 'tTwW': addr.setdefault(p[2], int(p[0], 16))
relmods = {i for i, v in S.items() if v and v.endswith('/' + a.binary.rsplit('/', 1)[-1])}
cnt = collections.Counter()
for sym, m, ip in c.execute('select symbol, module, originalIP from SAMPLING_CALLCHAINS where stackDepth < 4'):
    if m in relmods and S.get(sym) in addr: cnt[(ip - addr[S[sym]]) // 4096 * 4096] += 1
base = cnt.most_common(1)[0][0]


def load(table):
    ch = collections.defaultdict(list)
    for cid, m, ip in c.execute(f'select id, module, originalIP from {table} order by id, stackDepth'):
        ch[cid].append(ip - base if m in relmods else None)
    return ch


samp, cuda = load('SAMPLING_CALLCHAINS'), load('CUDA_CALLCHAINS')
ips = sorted({x for d in (samp, cuda) for v in d.values() for x in v if x is not None})
loc = {}
for i in range(0, len(ips), 4000):
    chunk = ips[i:i + 4000]
    out = subprocess.run(['addr2line', '-e', a.binary, '-a', '-i', '-f', '-C'] + [hex(x - 1) for x in chunk],
                         capture_output=True, text=True).stdout.splitlines()
    cur, buf = None, []
    for line in out + ['0xEND']:
        if line.startswith('0x'):
            if cur is not None: loc[cur + 1] = [(buf[j], buf[j + 1]) for j in range(0, len(buf) - 1, 2)]
            cur = int(line, 16) if line != '0xEND' else None; buf = []
        else: buf.append(line)


def site(chain):
    for ip in chain:
        if ip is None: continue
        for func, fl in loc.get(ip, []):
            f = fl.split(' ')[0]
            if any(f.split(':')[0].endswith(x) for x in FILES):
                return f.rsplit('/', 1)[-1], func.split('(')[0][-60:]
    return None


ns = collections.Counter(); nsfunc = {}
samples = [r[0] for r in c.execute('select id from COMPOSITE_EVENTS')]
for sid in samples:
    s = site(samp.get(sid, []))
    if s: ns[s[0]] += 1; nsfunc[s[0]] = s[1]
N = len(samples)
leafmod = {}
for cid, m in c.execute('select id, module from SAMPLING_CALLCHAINS where stackDepth = 0'):
    leafmod[cid] = (S.get(m) or '?').rsplit('/', 1)[-1]
def cat(mn):
    if 'ToolsInjection' in mn or 'cupti' in mn: return 'profiler'
    if 'libcuda' in mn or 'cudart' in mn or 'nvidia' in mn: return 'CUDA driver/runtime'
    if 'relion' in mn: return 'RELION code'
    if 'fftw' in mn: return 'FFTW'
    if mn.startswith(('libc.', 'libm.', 'libstdc', 'libgomp')) or mn == '[vdso]': return 'libc/libm/omp'
    if 'kallsyms' in mn: return 'kernel'
    return 'other'
grid = collections.Counter(); stage_tot = collections.Counter()
for sid in samples:
    s = site(samp.get(sid, []))
    st = s[1].replace('void ', '').replace('<MlOptimiserCuda>', '') if s else '(outside E-step)'
    grid[(st, cat(leafmod.get(sid, '?')))] += 1; stage_tot[st] += 1
cats = ['RELION code', 'CUDA driver/runtime', 'profiler', 'libc/libm/omp', 'FFTW', 'kernel', 'other']
print('## CPU samples by E-step stage and leaf category (% of all samples)\n')
print('| stage | total | ' + ' | '.join(cats) + ' |'); print('|---' * (len(cats) + 2) + '|')
for st, v in stage_tot.most_common(14):
    print(f'| `{st[:55]}` | {100*v/N:.1f} | ' + ' | '.join(f'{100*grid[(st, k)]/N:.1f}' for k in cats) + ' |')
print()
print(f'# Line attribution — {a.db}\n\nCPU samples {N}; charged to {",".join(FILES)}: {sum(ns.values())} ({100*sum(ns.values())/N:.1f}%). Load base {hex(base)}.\n')
print('## CPU samples by E-step source line\n\n| line | enclosing function (inlined) | samples | share |\n|---|---|---|---|')
for k, v in ns.most_common(a.top): print(f'| `{k}` | `{nsfunc[k]}` | {v} | {100*v/N:.1f}% |')
api_t = collections.Counter(); api_n = collections.Counter()
for st, en, name, cid in c.execute('select start, end, nameId, callchainId from CUPTI_ACTIVITY_KIND_RUNTIME'):
    raw = S.get(name, '?')
    if re.search(r'_(ptsz|ptds)_v\d+$', raw): continue   # inner record of a per-thread-stream call (no callchain); the _ptsz record carries it
    nm = re.sub(r'_(ptsz|ptds)$', '', re.sub(r'_v\d+$', '', raw))          # nested inside the public entry point; avoid double counting
    s = site(cuda.get(cid, [])); k = (nm, s[0] if s else '(outside E-step files)')
    api_t[k] += en - st; api_n[k] += 1
tot = sum(api_t.values())
print(f'\n## CUDA runtime time by API and E-step line (public entry points only; total {tot/1e6:.0f} ms)\n\n| API | line | calls | total ms | mean µs |\n|---|---|---|---|---|')
for k, v in api_t.most_common(a.top): print(f'| `{k[0]}` | `{k[1]}` | {api_n[k]:,} | {v/1e6:.1f} | {v/api_n[k]/1e3:.1f} |')
