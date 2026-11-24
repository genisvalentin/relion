#!/usr/bin/env python3
"""I47 FIX-RIB-30K campaigns: same-binary CTF-cache retention all vs active.

Usage (always via i47_ribosome.sh, which takes both locks):
  engage CAMPAIGN_DIR          untimed active-retention grid-stats run (engagement gate)
  screen CAMPAIGN_DIR          one timed pair: control(all) then candidate(active)
  pairs  CAMPAIGN_DIR N        N timed pairs, alternating order (warm-up excluded)
Argv/postprocess come from the frozen Q6 transfer plan; only binary, --o and
the retention environment change. Outputs are fresh per arm.
"""
import hashlib, json, re, shlex, subprocess as sp, sys, time
from pathlib import Path

ROOT = Path('/opt/relion-opt-tools/testbed')
BASE = ROOT / 'runs/EMPIAR-10028/baseline-30k-r1'
DATA = ROOT / 'datasets/EMPIAR-10028/30k'
PLAN = ROOT / 'runs/Q6-ctf-transfer/plan.json'
PINS = ROOT / 'runs/Q6-ctf-transfer/input-executable-pins.sha256'
BUILD = ROOT / 'runs/I47/build'
EXE = ROOT / 'builds/I47/bin/relion_refine_mpi'
SRC = ROOT / 'src/wt/I47'
BUILT_SHA = (BUILD / 'source.sha').read_text().strip()
POST = Path('/opt/relion-opt-tools/relion-fixed/bin/relion_postprocess')


def require(ok, msg):
    if not ok:
        raise RuntimeError(msg)


def sha(path):
    with open(path, 'rb') as f:
        return hashlib.file_digest(f, 'sha256').hexdigest()


def out(*a, **k):
    return sp.check_output(a, text=True, **k).strip()


def preflight(campaign):
    require(not campaign.exists(), f'{campaign} exists; refusing reuse')
    require((BUILD / 'native.pass').exists(), 'native build gate missing')
    exe_pin = dict(reversed(l.split('  ', 1)) for l in (BUILD / 'executables.sha256').read_text().splitlines())
    require(sha(EXE) == exe_pin[str(EXE)], 'executable hash differs from build receipt')
    require(out('git', '-C', str(SRC), 'diff', BUILT_SHA, 'HEAD', '--', 'src') == '', 'src changed since build commit')
    require(out('git', '-C', str(SRC), 'status', '--porcelain', '--', 'src') == '', 'dirty src tree')
    for line in PINS.read_text().splitlines():
        digest, path = line.split('  ', 1)
        if path.endswith('relion_refine_mpi'):
            continue  # old Q6 candidate binary; not used here
        require(sha(path) == digest, f'input pin mismatch: {path}')
    require(not out('nvidia-smi', '--query-compute-apps=pid', '--format=csv,noheader'), 'GPU busy')
    require(not re.search(r'nvidia-cuda-mps', out('ps', '-eo', 'args')), 'MPS present')
    require(Path('/proc/self/fd/9').resolve() == ROOT / 'gpu.lock', 'GPU lock not held')


def arm_spec(campaign, name, retention, grid_stats):
    plan = json.loads(PLAN.read_text())
    spec = plan['arms']['on']
    folder = campaign / name
    argv = list(spec['argv'])
    require(argv[4].endswith('Q6-ctf-cache/bin/relion_refine_mpi') and argv[5] == '--o', 'plan layout changed')
    argv[4], argv[6] = str(EXE), str(folder / 'run')
    env = dict(spec['env'])
    env.update(TMPDIR=str(campaign / 'tmp'), CUDA_MPS_PIPE_DIRECTORY=str(campaign / 'no-mps'),
               RELION_CTF_CACHE='1', RELION_CTF_CACHE_RETENTION=retention)
    if grid_stats:
        env['RELION_CTF_CACHE_GRID_STATS_DIR'] = str(folder / 'reports')
    pp = list(spec['postprocess'])
    require(pp[0] == str(POST) and pp[3] == '--i' and pp[5] == '--o', 'postprocess layout changed')
    pp[4], pp[6] = str(folder / 'run_half1_class001_unfil.mrc'), str(folder / 'pp/postprocess')
    return folder, argv, env, pp, plan['cwd']


def run_arm(campaign, name, retention, grid_stats=False):
    folder, argv, env, pp, cwd = arm_spec(campaign, name, retention, grid_stats)
    folder.mkdir()
    (folder / 'pp').mkdir()
    if grid_stats:
        (folder / 'reports').mkdir()
    (folder / 'command.json').write_text(json.dumps({'cwd': cwd, 'argv': argv, 'env': env, 'postprocess': pp,
                                                    'source_sha': BUILT_SHA, 'exe_sha256': sha(EXE),
                                                    'timed': not grid_stats}, indent=1) + '\n')
    require(not out('nvidia-smi', '--query-compute-apps=pid', '--format=csv,noheader'), 'GPU busy')
    with (folder / 'refine.log').open('x', buffering=1) as log, (folder / 'gpu.csv').open('x') as gpu:
        print('HOST_LOADAVG ' + Path('/proc/loadavg').read_text().strip(), file=log)
        print('\n'.join(out('ps', '-eo', 'pid,pcpu,comm', '--sort=-pcpu').splitlines()[:8]), file=log)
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
    s = (folder / 'refine.log').read_text()
    for marker in ('CUDA-ACC=single', 'Number of MPI processes                 = 3',
                   'Number of threads per MPI process       = 4', 'Auto-refine: Refinement has converged, stopping now...'):
        require(marker in s, f'{name}: missing marker {marker}')
    for rank in (1, 2):
        for t in range(4):
            require(f'Thread {t} on follower {rank} mapped to device 0' in s, f'{name}: CUDA mapping')
    for h in (1, 2):
        f = f'run_half{h}_class001_unfil.mrc'
        require((folder / f).stat().st_size == (BASE / f).stat().st_size, f'{name}: half-map {h}')
    require('Q6 CTF cache: unknown' not in s, 'retention env not recognised')
    iters = re.findall(r'Expectation iteration\s+(\d+)', s)
    estep = [float(x) for x in re.findall(r'^\s*expectation\s*:\s*([0-9.]+)', s, re.M)]
    with (folder / 'postproc.log').open('x') as log:
        sp.run(pp, cwd=cwd, env=env, check=True, stdout=log, stderr=sp.STDOUT)
    summary = {'arm': name, 'retention': retention, 'grid_stats': grid_stats, 'wall': wall,
               'expectation_iterations': len(iters), 'estep_timer_sum': sum(estep), 'estep_timers': len(estep),
               'loadavg_start': s.splitlines()[0]}
    (folder / 'summary.json').write_text(json.dumps(summary, indent=1) + '\n')
    print(json.dumps(summary), flush=True)
    return summary


def gate(campaign, fname, *runs):
    with (campaign / fname).open('x') as f:
        rc = sp.call([sys.executable, str(ROOT / 'tools/fsc_metrics.py'), '--gate', *map(str, runs)],
                     stdout=f, stderr=sp.STDOUT, env={'PYTHONPATH': str(ROOT / 'runs/A1/pydeps'), 'PATH': '/usr/bin:/bin'})
    print((campaign / fname).read_text(), end='', flush=True)
    return rc


def engagement(folder):
    result = {}
    for rank in (1, 2):
        rows = [l.split('\t') for l in (folder / f'reports/cache-grid-rank{rank}.tsv').read_text().splitlines()]
        require(['complete', '1'] in rows, f'rank {rank}: grid stats incomplete')
        its = [list(map(int, r[1:])) for r in rows if r[0] == 'iteration']
        retired = [list(map(int, r[1:])) for r in rows if r[0] == 'retired']
        # iteration: it keys bytes calls eligible hits inserted raced key_cap byte_cap alloc diffsize
        late = [r for r in its if r[0] >= 5]
        result[rank] = {
            'iterations': len(its), 'eligible': sum(r[4] for r in its), 'hits': sum(r[5] for r in its),
            'late_iterations_with_zero_hits': [r[0] for r in late if r[5] == 0],
            'key_cap': sum(r[8] for r in its), 'byte_cap': sum(r[9] for r in its), 'allocation': sum(r[10] for r in its),
            'max_keys_before_retire': max(r[1] for r in its), 'max_bytes_before_retire': max(r[2] for r in its),
            'retired_rows': len(retired), 'retired_keys': sum(r[1] for r in retired)}
    ok = all(v['hits'] > 0 and not v['late_iterations_with_zero_hits'] and v['key_cap'] == 0 and v['byte_cap'] == 0
             and v['retired_rows'] == v['iterations'] for v in result.values())
    result['pass'] = ok
    (folder.parent / 'engagement.json').write_text(json.dumps(result, indent=1) + '\n')
    print(json.dumps(result), flush=True)
    return ok


def main():
    mode, campaign = sys.argv[1], Path(sys.argv[2])
    require(campaign.parent == ROOT / 'runs/I47', 'campaign must be runs/I47/<name>')
    preflight(campaign)
    campaign.mkdir(); (campaign / 'tmp').mkdir()
    (campaign / 'provenance.json').write_text(json.dumps({
        'mode': mode, 'source_sha': BUILT_SHA, 'harness_sha': out('git', '-C', str(SRC), 'rev-parse', 'HEAD'),
        'exe': str(EXE), 'exe_sha256': sha(EXE), 'plan': str(PLAN), 'plan_sha256': sha(PLAN),
        'started': time.strftime('%FT%TZ', time.gmtime())}, indent=1) + '\n')
    if mode == 'engage':
        run_arm(campaign, 'active-grid', 'active', grid_stats=True)
        ok = engagement(campaign / 'active-grid')
        rc = gate(campaign, 'fsc-pinned.txt', BASE, campaign / 'active-grid')
        return 0 if ok and rc == 0 else 1
    if mode == 'screen':
        a = run_arm(campaign, 'control-all', 'all')
        b = run_arm(campaign, 'candidate-active', 'active')
        (campaign / 'paired-timing.json').write_text(json.dumps({
            'control_wall': a['wall'], 'candidate_wall': b['wall'], 'wall_delta_pct': 100 * (b['wall'] / a['wall'] - 1),
            'control_estep': a['estep_timer_sum'], 'candidate_estep': b['estep_timer_sum'],
            'estep_delta_pct': 100 * (b['estep_timer_sum'] / a['estep_timer_sum'] - 1), 'single_pair': True}, indent=1) + '\n')
        r1 = gate(campaign, 'fsc-pair.txt', campaign / 'control-all', campaign / 'candidate-active')
        r2 = gate(campaign, 'fsc-pinned.txt', BASE, campaign / 'control-all', campaign / 'candidate-active')
        return int(bool(r1 or r2))
    if mode == 'pairs':
        n = int(sys.argv[3]); rows = []
        for i in range(1, n + 1):
            order = [('all', 'control-all'), ('active', 'candidate-active')]
            if i % 2 == 0:
                order.reverse()
            res = {ret: run_arm(campaign, f'pair{i}-{name}', ret) for ret, name in order}
            rows.append({'pair': i, 'first': order[0][0], 'control': res['all'], 'candidate': res['active']})
            gate(campaign, f'fsc-pair{i}.txt', campaign / f'pair{i}-control-all', campaign / f'pair{i}-candidate-active')
        (campaign / 'pairs.json').write_text(json.dumps(rows, indent=1) + '\n')
        return 0
    raise SystemExit('unknown mode')


if __name__ == '__main__':
    raise SystemExit(main())
