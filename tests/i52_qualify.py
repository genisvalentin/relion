#!/usr/bin/env python3
"""I52 qualification: CTF cache with generation eviction and 512 MiB cap (same binary, env arms).

Usage (always via tests/i52_qualify.sh, which takes both locks):
  bg  CAMPAIGN_DIR N   beta-gal: L2 G3 MPI smoke (verify: 0 mismatches) + N alternating
                       FIX-BG-L3 pairs cache-off vs cache-on (STATS_DIR, no recompute)
  rib CAMPAIGN_DIR     FIX-RIB-30K: cache-on (STATS_DIR, timed) -> engagement gate ->
                       cache-off control only if the gate passes; FSC on/off and vs pinned
Predeclared gates: Experiments/EXP-I52.md in the vault.
"""
import hashlib, json, os, re, subprocess as sp, sys, time
from pathlib import Path

T = Path('/opt/relion-opt-tools/testbed')
S = T / 'src/wt/I52'; B = T / 'builds/I52'; BUILD = T / 'runs/I52/build'
EXE = B / 'bin/relion_refine_mpi'
BG_PINNED = T / 'runs/L3/baseline_pad1'
RIB_BASE = T / 'runs/EMPIAR-10028/baseline-30k-r1'
RIB_PLAN = T / 'runs/Q6-ctf-transfer/plan.json'
RIB_PINS = T / 'runs/Q6-ctf-transfer/input-executable-pins.sha256'
POST = Path('/opt/relion-opt-tools/relion-fixed/bin/relion_postprocess')
HIT_FRACTION_GATE = 0.90


def out(*a, **k): return sp.check_output(a, text=True, **k).strip()
def sha(p):
    with open(p, 'rb') as f: return hashlib.file_digest(f, 'sha256').hexdigest()
def require(ok, msg):
    if not ok: raise SystemExit(f'FAIL: {msg}')
def gpu_idle(): return not out('nvidia-smi', '--query-compute-apps=pid', '--format=csv,noheader')


def preflight(c):
    require(c.parent == T / 'runs/I52', 'campaign must be runs/I52/<name>')
    require(not c.exists(), f'{c} exists')
    require((BUILD / 'native.pass').exists(), 'no native.pass')
    built = (BUILD / 'source.sha').read_text().strip()
    require(out('git', '-C', str(S), 'diff', built, 'HEAD', '--', 'src') == '', 'src changed since build')
    require(out('git', '-C', str(S), 'status', '--porcelain', '--', 'src') == '', 'dirty src')
    sp.run(['sha256sum', '-c', str(BUILD / 'executables.sha256')], check=True, cwd='/', stdout=sp.DEVNULL)
    require(gpu_idle(), 'GPU busy')
    require(not re.search(r'nvidia-cuda-mps', out('ps', '-eo', 'args')), 'MPS present')
    require(Path('/proc/self/fd/9').resolve() == T / 'gpu.lock', 'GPU lock not held')
    c.mkdir(); (c / 'tmp').mkdir()
    receipt = {'source_sha': built, 'harness_sha': out('git', '-C', str(S), 'rev-parse', 'HEAD'),
               'executables': (BUILD / 'executables.sha256').read_text(), 'started': time.strftime('%FT%TZ', time.gmtime())}
    (c / 'receipt.json').write_text(json.dumps(receipt, indent=1) + '\n')
    return receipt


def read_report(d, rank):
    p = d / f'cache-rank{rank}.txt'
    require(p.exists(), f'missing {p}')
    kv = {k: int(v) for k, v in (l.split() for l in p.read_text().splitlines())}
    require(kv.get('complete') == 1 and kv.get('version') == 2, f'{p}: incomplete or old format')
    return kv


def gate(c, fname, *runs):
    with (c / fname).open('x') as f:
        rc = sp.call([sys.executable, str(T / 'tools/fsc_metrics.py'), '--gate', *map(str, runs)], stdout=f, stderr=sp.STDOUT,
                     env={'PYTHONPATH': str(T / 'runs/A1/pydeps'), 'PATH': '/usr/bin:/bin'}, cwd=str(T))
    print((c / fname).read_text(), end='', flush=True)
    return rc


# ---------------- beta-gal ----------------

def bg_env(c):
    env = {k: v for k, v in os.environ.items() if not k.startswith('RELION_')}
    env.update(RELION_BIN=str(B / 'bin'), TMPDIR=str(c / 'tmp'), OPENBLAS_NUM_THREADS='1',
               LD_LIBRARY_PATH='/opt/cuda/current/lib64:' + env.get('LD_LIBRARY_PATH', ''))
    return env


def bg_run(c, name, script, extra):
    d = c / name; d.mkdir()
    env = bg_env(c); env.update(OUTDIR=str(d), **extra)
    if env.get('RELION_CTF_CACHE_STATS_DIR') == '@': env['RELION_CTF_CACHE_STATS_DIR'] = str(d)
    if env.get('RELION_CTF_CACHE_DIAGNOSTICS_DIR') == '@': env['RELION_CTF_CACHE_DIAGNOSTICS_DIR'] = str(d)
    (d / 'env.json').write_text(json.dumps({k: v for k, v in env.items() if k.startswith(('RELION', 'OUTDIR', 'SUBSET', 'NTHREADS', 'LAUNCH'))}, indent=1))
    require(gpu_idle(), 'GPU busy before ' + name)
    t0 = time.monotonic()
    with (d / 'run.log').open('x') as log:
        print('HOST_LOADAVG ' + Path('/proc/loadavg').read_text().strip(), file=log, flush=True)
        rc = sp.call(['bash', str(script)], env=env, stdout=log, stderr=sp.STDOUT)
    wall = time.monotonic() - t0
    s = (d / 'run.log').read_text()
    require(rc == 0 and 'EXIT_CODE 0' in s, f'{name}: exit {rc}')
    require('Thread 0 on follower 1 mapped to device 0' in s and 'Thread 0 on follower 2 mapped to device 0' in s, f'{name}: CUDA mapping')
    return d, wall, s


def bg(c, n):
    res = preflight(c)
    mpi = dict(SUBSET='sub200', NTHREADS='4', RELION_EXE='relion_refine_mpi', LAUNCH='mpirun --allow-run-as-root -n 3')
    G3 = T / 'fixtures/regimes/G3.sh'
    d_off, _, _ = bg_run(c, 'smoke-off', G3, mpi)
    d_diag, _, _ = bg_run(c, 'smoke-verify', G3, dict(mpi, RELION_CTF_CACHE='1', RELION_CTF_CACHE_DIAGNOSTICS_DIR='@'))
    d_on, _, _ = bg_run(c, 'smoke-on', G3, dict(mpi, RELION_CTF_CACHE='1', RELION_CTF_CACHE_STATS_DIR='@'))
    smoke = {}
    for r in (1, 2):
        v = read_report(d_diag, r); s = read_report(d_on, r)
        require(v['mismatches'] == 0 and v['hits'] > 0 and v['compared'] == v['hits'], f'verify rank {r}: {v}')
        require(s['compared'] == 0 and s['hits'] > 0, f'stats rank {r}: {s}')
        smoke[r] = {'verify': v, 'stats': s}
    res['smoke'] = smoke
    with (c / 'smoke-on-vs-off.txt').open('x') as f:
        sp.run([sys.executable, str(T / 'tools/compare_runs.py'), '--sym', 'C1', '--json', str(c / 'smoke-on-vs-off.json'),
                str(d_off / 'run_it001_data.star'), str(d_on / 'run_it001_data.star')], check=True, stdout=f)
    L3 = T / 'fixtures/L3.sh'

    def l3(name, **kw):
        d, wall, s = bg_run(c, name, L3, kw)
        require('Auto-refine: Refinement has converged' in s, f'{name}: not converged')
        for h in (1, 2): require((d / f'run_half{h}_class001_unfil.mrc').exists(), f'{name}: half {h}')
        with (d / 'postproc.log').open('x') as log:
            sp.run(['bash', str(T / 'tools/postproc.sh'), str(d)], check=True, stdout=log, stderr=sp.STDOUT, cwd=str(T))
        r = {'dir': str(d), 'wall': wall, 'reported_wall': float(re.search(r'WALL_SECONDS (\S+)', s).group(1))}
        if kw.get('RELION_CTF_CACHE') == '1': r['cache'] = {k: read_report(d, k) for k in (1, 2)}
        return r
    pairs = []
    for i in range(1, n + 1):
        arms = [('off', {}), ('on', {'RELION_CTF_CACHE': '1', 'RELION_CTF_CACHE_STATS_DIR': '@'})]
        if i % 2 == 0: arms.reverse()
        p = {name: l3(f'pair{i}-{name}', **kw) for name, kw in arms}
        p['first'] = arms[0][0]
        p['fsc_rc'] = gate(c, f'fsc-pair{i}.txt', c / f'pair{i}-off', c / f'pair{i}-on')
        p['fsc_pinned_rc'] = gate(c, f'fsc-pair{i}-pinned.txt', BG_PINNED, c / f'pair{i}-off', c / f'pair{i}-on')
        pairs.append(p)
        (c / 'pairs.json').write_text(json.dumps(pairs, indent=1) + '\n')
    deltas = sorted(100 * (p['on']['wall'] / p['off']['wall'] - 1) for p in pairs)
    res.update(pairs=pairs, wall_delta_pct=deltas, median_wall_delta_pct=deltas[len(deltas) // 2],
               quality_pass=all(p['fsc_rc'] == 0 and p['fsc_pinned_rc'] == 0 for p in pairs))
    (c / 'result.json').write_text(json.dumps(res, indent=1) + '\n')
    print(json.dumps({k: res[k] for k in ('wall_delta_pct', 'median_wall_delta_pct', 'quality_pass')}), flush=True)


# ---------------- ribosome ----------------

def rib_preflight():
    for line in RIB_PINS.read_text().splitlines():
        digest, path = line.split('  ', 1)
        if path.endswith('relion_refine_mpi'): continue  # old Q6 candidate binary; not used
        require(sha(path) == digest, f'input pin mismatch: {path}')


def rib_arm(c, name, cache):
    plan = json.loads(RIB_PLAN.read_text()); spec = plan['arms']['on']
    d = c / name; d.mkdir(); (d / 'pp').mkdir()
    argv = list(spec['argv'])
    require(argv[4].endswith('Q6-ctf-cache/bin/relion_refine_mpi') and argv[5] == '--o', 'plan layout changed')
    argv[4], argv[6] = str(EXE), str(d / 'run')
    env = {k: v for k, v in spec['env'].items() if not k.startswith('RELION_CTF')}
    env.update(TMPDIR=str(c / 'tmp'), CUDA_MPS_PIPE_DIRECTORY=str(c / 'no-mps'))
    if cache: env.update(RELION_CTF_CACHE='1', RELION_CTF_CACHE_STATS_DIR=str(d))
    pp = list(spec['postprocess'])
    require(pp[0] == str(POST) and pp[3] == '--i' and pp[5] == '--o', 'postprocess layout changed')
    pp[4], pp[6] = str(d / 'run_half1_class001_unfil.mrc'), str(d / 'pp/postprocess')
    cwd = plan['cwd']
    (d / 'command.json').write_text(json.dumps({'cwd': cwd, 'argv': argv, 'env': env, 'postprocess': pp,
                                               'exe_sha256': sha(EXE)}, indent=1) + '\n')
    require(gpu_idle(), 'GPU busy before ' + name)
    with (d / 'refine.log').open('x', buffering=1) as log, (d / 'gpu.csv').open('x') as gpu:
        print('HOST_LOADAVG ' + Path('/proc/loadavg').read_text().strip(), file=log)
        mon = sp.Popen(['nvidia-smi', '--query-gpu=timestamp,temperature.gpu,clocks.sm,power.draw,utilization.gpu,memory.used',
                        '--format=csv', '-l', '10'], stdout=gpu, stderr=sp.STDOUT)
        try:
            t0 = time.monotonic()
            rc = sp.call(argv, cwd=cwd, env=env, stdout=log, stderr=sp.STDOUT)
            wall = time.monotonic() - t0
            print(f'WALL_SECONDS {wall:.3f}\nEXIT_CODE {rc}', file=log)
        finally:
            mon.terminate(); mon.wait(timeout=15)
    require(rc == 0, f'{name}: MPI exit {rc}')
    s = (d / 'refine.log').read_text()
    for marker in ('Number of MPI processes                 = 3', 'Number of threads per MPI process       = 4',
                   'Auto-refine: Refinement has converged, stopping now...'):
        require(marker in s, f'{name}: missing marker {marker}')
    for rank in (1, 2):
        for t in range(4):
            require(f'Thread {t} on follower {rank} mapped to device 0' in s, f'{name}: CUDA mapping')
    for h in (1, 2):
        f = f'run_half{h}_class001_unfil.mrc'
        require((d / f).stat().st_size == (RIB_BASE / f).stat().st_size, f'{name}: half-map {h}')
    with (d / 'postproc.log').open('x') as log:
        sp.run(pp, cwd=cwd, env=env, check=True, stdout=log, stderr=sp.STDOUT)
    estep = [float(x) for x in re.findall(r'^\s*expectation\s*:\s*([0-9.]+)', s, re.M)]
    r = {'arm': name, 'wall': wall, 'expectation_iterations': len(re.findall(r'Expectation iteration\s+\d+', s)),
         'estep_timer_sum': sum(estep), 'loadavg_start': s.splitlines()[0]}
    if cache: r['cache'] = {k: read_report(d, k) for k in (1, 2)}
    (d / 'summary.json').write_text(json.dumps(r, indent=1) + '\n')
    print(json.dumps(r), flush=True)
    return r


def rib(c):
    res = preflight(c); rib_preflight()
    on = rib_arm(c, 'on', True)
    eng = {}
    for k, v in on['cache'].items():
        eligible = v['eligible']
        eng[k] = {'eligible': eligible, 'hits': v['hits'], 'hit_fraction': v['hits'] / eligible if eligible else 0,
                  'key_cap': v['key_cap'], 'byte_cap': v['byte_cap'], 'allocation': v['allocation'],
                  'evicted': v['evicted'], 'evicted_bytes': v['evicted_bytes'], 'final_payload_bytes': v['payload_bytes']}
    eng_pass = all(e['key_cap'] == 0 and e['byte_cap'] == 0 and e['allocation'] == 0 and e['hit_fraction'] >= HIT_FRACTION_GATE
                   for e in eng.values())
    res.update(on=on, engagement=eng, engagement_pass=eng_pass)
    (c / 'engagement.json').write_text(json.dumps({'gate_hit_fraction': HIT_FRACTION_GATE, 'ranks': eng, 'pass': eng_pass}, indent=1) + '\n')
    print(json.dumps({'engagement_pass': eng_pass, 'ranks': eng}), flush=True)
    res['fsc_on_pinned_rc'] = gate(c, 'fsc-on-pinned.txt', RIB_BASE, c / 'on')
    if eng_pass:
        off = rib_arm(c, 'off', False)
        res.update(off=off, wall_delta_pct=100 * (on['wall'] / off['wall'] - 1),
                   fsc_rc=gate(c, 'fsc-on-vs-off.txt', c / 'off', c / 'on'),
                   fsc_off_pinned_rc=gate(c, 'fsc-off-pinned.txt', RIB_BASE, c / 'off'))
    (c / 'result.json').write_text(json.dumps(res, indent=1) + '\n')
    print(json.dumps({k: res.get(k) for k in ('engagement_pass', 'wall_delta_pct', 'fsc_rc', 'fsc_on_pinned_rc')}), flush=True)
    require(eng_pass, 'engagement gate failed; control not run')


if __name__ == '__main__':
    mode, camp = sys.argv[1], Path(sys.argv[2])
    if mode == 'bg': bg(camp, int(sys.argv[3]))
    elif mode == 'rib': rib(camp)
    else: raise SystemExit(__doc__)
