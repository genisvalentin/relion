#!/usr/bin/env python3
"""Host-cost attribution from an nsys sqlite with fp CPU sampling and CUDA API backtraces (Q5b diagnostic).

Reports, for the profiled process:
  1. CPU samples by leaf module (where host CPU time is spent: RELION code, CUDA driver/runtime, libc, ...).
  2. CPU samples whose leaf is in the CUDA runtime/driver, charged to the first RELION frame outside wrappers.
  3. Inclusive CPU samples per RELION function (each function counted once per sample).
  4. CUDA runtime API wall time by API, and by (API, first RELION frame outside wrappers).
Usage: nsys_hostcost.py prof.sqlite [--top N]
"""
import argparse, collections, re, sqlite3

WRAP = re.compile(r'AccPtr|CudaShortcuts|CudaCustomAllocator|cpyHostToDevice|cpyDeviceToHost|markReadyEvent|getAccValueAt|'
                  r'setAccValueAt|cpToDevice|cpToHost|freeDevice|freeIfSet|AccPtrBundle|doFreeWhenReady|CudaReadyEventPool|'
                  r'cub::|cuda_utils_cub|deviceInitValue|streamSync|^std::|^__gnu|^void std::|LaunchConfig|cudaLaunch|'
                  r'^cuda[A-Z]|^__cuda|_ptsz$|_ptds$')
CUDA_MOD = re.compile(r'libcuda\.so|libcudart|libnvidia|libcupti')


def main():
    ap = argparse.ArgumentParser(); ap.add_argument('db'); ap.add_argument('--top', type=int, default=25)
    a = ap.parse_args(); c = sqlite3.connect(a.db)
    S = dict(c.execute('select id, value from StringIds'))
    mod = lambda i: (S.get(i) or '?').rsplit('/', 1)[-1]
    rel = lambda i: 'relion' in mod(i)
    # ---- CPU samples
    chains = collections.defaultdict(list)
    for cid, sym, m, depth in c.execute('select id, symbol, module, stackDepth from SAMPLING_CALLCHAINS order by id, stackDepth'):
        chains[cid].append((S.get(sym, '?'), m))
    samples = [r[0] for r in c.execute('select id from COMPOSITE_EVENTS')]
    n = len(samples)
    leafmod = collections.Counter(); cudasite = collections.Counter(); incl = collections.Counter()
    for sid in samples:
        ch = chains.get(sid)
        if not ch:
            continue
        leafmod[mod(ch[0][1])] += 1
        seen = set()
        for sym, m in ch:
            if rel(m) and sym not in seen:
                seen.add(sym); incl[sym] += 1
        if CUDA_MOD.search(mod(ch[0][1])):
            site = next((s for s, m in ch if rel(m) and not WRAP.search(s)), '(no RELION frame)')
            cudasite[site] += 1
    pct = lambda k: f'{100 * k / n:.1f}%'
    print(f'# Host cost attribution — {a.db}\n\nCPU samples: {n}\n\n## 1. CPU samples by leaf module\n\n| module | samples | share |\n|---|---|---|')
    for k, v in leafmod.most_common(12): print(f'| `{k}` | {v} | {pct(v)} |')
    tot_cuda = sum(cudasite.values())
    print(f'\n## 2. Samples inside CUDA runtime/driver ({tot_cuda}, {pct(tot_cuda)}) by first RELION frame outside wrappers\n\n| RELION call site | samples | share of all |\n|---|---|---|')
    for k, v in cudasite.most_common(a.top): print(f'| `{k[:110]}` | {v} | {pct(v)} |')
    print('\n## 3. Inclusive samples per RELION function\n\n| function | samples | share |\n|---|---|---|')
    for k, v in incl.most_common(a.top): print(f'| `{k[:110]}` | {v} | {pct(v)} |')
    # ---- CUDA API wall time
    cchain = collections.defaultdict(list)
    for cid, sym, m, depth in c.execute('select id, symbol, module, stackDepth from CUDA_CALLCHAINS order by id, stackDepth'):
        cchain[cid].append((S.get(sym, '?'), m))
    byapi = collections.Counter(); bycnt = collections.Counter(); bysite = collections.Counter(); sitecnt = collections.Counter()
    for st, en, name, cid in c.execute('select start, end, nameId, callchainId from CUPTI_ACTIVITY_KIND_RUNTIME'):
        api = re.sub(r'_v\d+$|_ptsz$|_ptds$', '', S.get(name, '?')); d = en - st
        byapi[api] += d; bycnt[api] += 1
        ch = cchain.get(cid, [])
        site = next((s for s, m in ch if rel(m) and not WRAP.search(s)), '(no RELION frame)')
        bysite[(api, site)] += d; sitecnt[(api, site)] += 1
    tot = sum(byapi.values())
    print(f'\n## 4. CUDA runtime API time (total {tot / 1e9:.2f} s across threads)\n\n| API | calls | total ms | mean µs |\n|---|---|---|---|')
    for k, v in byapi.most_common(12): print(f'| `{k}` | {bycnt[k]:,} | {v / 1e6:.0f} | {v / bycnt[k] / 1e3:.1f} |')
    print('\n### By RELION call site\n\n| API | RELION call site | calls | total ms | mean µs |\n|---|---|---|---|---|')
    for (api, site), v in bysite.most_common(a.top):
        k = (api, site); print(f'| `{api}` | `{site[:90]}` | {sitecnt[k]:,} | {v / 1e6:.0f} | {v / sitecnt[k] / 1e3:.1f} |')


if __name__ == '__main__':
    main()
