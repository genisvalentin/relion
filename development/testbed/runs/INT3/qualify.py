#!/usr/bin/env python3
"""INT3 qualification on beta-gal (same binary, env-selected arms).

  smoke : L2 G3 sub200 MPI n3/j4, cache-on with recompute-every-hit diagnostics (0 mismatches),
          compared with the cache-off default arm.
  L3    : FIX-BG-L3 full auto-refine, N alternating pairs control(REUSE=0) vs candidate(default),
          plus one cache-on candidate; FSC gates vs control and vs pinned runs/L3/baseline_pad1.
Run via: flock /tmp/relion-opt-build-or-bench.lock gpu_lock.sh python3 -u qualify.py CAMPAIGN N
"""
import hashlib, json, os, re, subprocess as sp, sys, time
from pathlib import Path

T = Path('/opt/relion-opt-tools/testbed'); S = T / 'src/wt/INT3'; B = T / 'builds/INT3'
BUILD = T / 'runs/INT3/build'; PINNED = T / 'runs/L3/baseline_pad1'

def out(*a): return sp.check_output(a, text=True).strip()
def require(ok, msg):
    if not ok: raise SystemExit(f'FAIL: {msg}')

def preflight(c):
    require(not c.exists(), f'{c} exists')
    require((BUILD / 'native.pass').exists(), 'no native.pass')
    sha = out('git', '-C', str(S), 'rev-parse', 'HEAD')
    require(sha == (BUILD / 'source.sha').read_text().strip(), 'build not of HEAD')
    require(out('git', '-C', str(S), 'status', '--porcelain') == '', 'dirty tree')
    sp.run(['sha256sum', '-c', str(BUILD / 'executables.sha256')], check=True, cwd='/', stdout=sp.DEVNULL)
    require(not out('nvidia-smi', '--query-compute-apps=pid', '--format=csv,noheader'), 'GPU busy')
    require(Path('/proc/self/fd/9').resolve() == T / 'gpu.lock', 'GPU lock not held')
    return sha

def base_env(c):
    env = {k: v for k, v in os.environ.items() if not k.startswith('RELION_')}
    env.update(RELION_BIN=str(B / 'bin'), TMPDIR=str(c / 'tmp'), OPENBLAS_NUM_THREADS='1',
               LD_LIBRARY_PATH='/opt/cuda/current/lib64:' + env.get('LD_LIBRARY_PATH', ''))
    return env

def run(c, name, script, extra, **kw):
    d = c / name; d.mkdir()
    env = base_env(c); env.update(OUTDIR=str(d), **extra); env.update(kw)
    (d / 'env.json').write_text(json.dumps({k: v for k, v in env.items() if k.startswith(('RELION', 'OUTDIR', 'SUBSET', 'NTHREADS', 'LAUNCH'))}, indent=1))
    t0 = time.monotonic()
    with (d / 'run.log').open('x') as log:
        print('HOST_LOADAVG ' + Path('/proc/loadavg').read_text().strip(), file=log, flush=True)
        rc = sp.call(['bash', str(script)], env=env, stdout=log, stderr=sp.STDOUT)
    wall = time.monotonic() - t0
    s = (d / 'run.log').read_text()
    require(rc == 0 and 'EXIT_CODE 0' in s, f'{name}: exit {rc}')
    require('Thread 0 on follower 1 mapped to device 0' in s and 'Thread 0 on follower 2 mapped to device 0' in s, f'{name}: CUDA mapping')
    return d, wall, s

def gate(c, fname, *runs):
    with (c / fname).open('x') as f:
        rc = sp.call([sys.executable, str(T / 'tools/fsc_metrics.py'), '--gate', *map(str, runs)], stdout=f, stderr=sp.STDOUT,
                     env={'PYTHONPATH': str(T / 'runs/A1/pydeps'), 'PATH': '/usr/bin:/bin'}, cwd=str(T))
    print((c / fname).read_text(), end='', flush=True)
    return rc

def main():
    c = Path(sys.argv[1]); n = int(sys.argv[2])
    require(c.parent == T / 'runs/INT3', 'campaign must be runs/INT3/<name>')
    sha = preflight(c); c.mkdir(); (c / 'tmp').mkdir()
    res = {'source_sha': sha, 'exe_sha256': (BUILD / 'executables.sha256').read_text(), 'started': time.strftime('%FT%TZ', time.gmtime())}
    # Smoke: cache diagnostics on the restructured cache (exclusions restored, key header moved).
    mpi = dict(SUBSET='sub200', NTHREADS='4', RELION_EXE='relion_refine_mpi', LAUNCH='mpirun --allow-run-as-root -n 3')
    G3 = T / 'fixtures/regimes/G3.sh'
    d_off, _, _ = run(c, 'smoke-off', G3, mpi)
    (c / 'smoke-diag-reports').mkdir()
    d_diag, _, _ = run(c, 'smoke-cache-diag', G3, mpi, RELION_CTF_CACHE='1', RELION_CTF_CACHE_DIAGNOSTICS_DIR=str(c / 'smoke-diag-reports'))
    d_on, _, _ = run(c, 'smoke-cache-on', G3, mpi, RELION_CTF_CACHE='1')
    diag = {}
    for r in (1, 2):
        kv = dict(l.split() for l in (c / f'smoke-diag-reports/cache-rank{r}.txt').read_text().splitlines())
        diag[r] = kv
        require(kv.get('complete') == '1' and kv['mismatches'] == '0' and int(kv['hits']) > 0 and kv['compared'] == kv['hits'], f'cache diag rank {r}: {kv}')
    res['smoke_cache_diag'] = diag
    with (c / 'smoke-cache-on-vs-off.txt').open('x') as f:
        sp.run([sys.executable, str(T / 'tools/compare_runs.py'), '--sym', 'C1', '--json', str(c / 'smoke-cache-on-vs-off.json'),
                str(d_off / 'run_it001_data.star'), str(d_on / 'run_it001_data.star')], check=True, stdout=f)
    # L3 pairs.
    L3 = T / 'fixtures/L3.sh'; pairs = []
    def l3(name, **kw):
        d, wall, s = run(c, name, L3, {}, **kw)
        require('Auto-refine: Refinement has converged' in s, f'{name}: not converged')
        for h in (1, 2): require((d / f'run_half{h}_class001_unfil.mrc').exists(), f'{name}: half {h}')
        sp.run(['bash', str(T / 'tools/postproc.sh'), str(d)], check=True, stdout=(d / 'postproc.log').open('x'), cwd=str(T))
        acc = re.findall(r'Auto-refine: Estimated accuracy angles= (\S+) degrees; offsets= (\S+)', s)
        return {'dir': str(d), 'wall': wall, 'reported_wall': float(re.search(r'WALL_SECONDS (\S+)', s).group(1)), 'accuracy': acc}
    for i in range(1, n + 1):
        arms = [('control', {'RELION_T1_ACCURACY_REUSE': '0'}), ('candidate', {})]
        if i % 2 == 0: arms.reverse()
        r = {name: l3(f'pair{i}-{name}', **kw) for name, kw in arms}
        r['first'] = arms[0][0]; pairs.append(r)
        gate(c, f'fsc-pair{i}.txt', c / f'pair{i}-control', c / f'pair{i}-candidate')
        gate(c, f'fsc-pair{i}-pinned.txt', PINNED, c / f'pair{i}-control', c / f'pair{i}-candidate')
        (c / 'pairs.json').write_text(json.dumps(pairs, indent=1) + '\n')
    cache = l3('cache-on', RELION_CTF_CACHE='1')
    rc_cache = gate(c, 'fsc-cache-on-pinned.txt', PINNED, Path(cache['dir']))
    deltas = [100 * (p['candidate']['wall'] / p['control']['wall'] - 1) for p in pairs]
    res.update(pairs=pairs, cache_on=cache, wall_delta_pct=deltas,
               accuracy_identical=[p['control']['accuracy'] == p['candidate']['accuracy'] for p in pairs])
    (c / 'result.json').write_text(json.dumps(res, indent=1) + '\n')
    print(json.dumps({'wall_delta_pct': deltas, 'accuracy_identical': res['accuracy_identical']}), flush=True)

if __name__ == '__main__':
    main()
