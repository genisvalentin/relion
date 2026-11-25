#!/usr/bin/env python3
"""Generic locked FIX-BG-L3 paired runner (control vs candidate = env/thread overrides on one build).

  l3_pairs.py --build builds/I52 --campaign runs/J8/pairs-1 --pairs 3 \
      --control 'j4:NTHREADS=4' --candidate 'j8:NTHREADS=8' [--common RELION_CTF_CACHE=1]
  Cross-binary: --control 'v2@builds/I52:' --candidate 'new@builds/Q5b:' (each build needs runs/<name>/build receipts).

Each arm: fixtures/L3.sh (n3, pad 1, unchanged flags), tools/postproc.sh, maps deleted after
scoring (pp/ kept). Order alternates (pair 1 control first). Scoring/report via the vault's
relopt (paired-comparison schema, FSC vs control and pinned runs/L3/baseline_pad1).
Must run under both locks: use l3_pairs.sh.
"""
import argparse, json, os, re, subprocess as sp, sys, time
from pathlib import Path

T = Path('/opt/relion-opt-tools/testbed')
VAULT_TOOLS = Path('/workspace/projects/RELION-opt/RELION-CUDA-Development/tools')
PINNED = T / 'runs/L3/baseline_pad1'


def arm(spec):
    """'name[@builds/X]:K=V,...' -> (name, env, build or None). A per-arm build allows cross-binary pairs."""
    head, _, kv = spec.partition(':')
    name, _, build = head.partition('@')
    env = dict(x.split('=', 1) for x in kv.split(',') if x)
    return name, env, (build or None)


def verify_build(B):
    specs = [arm(a.control), arm(a.candidate)]
    builds = {n: (T / b if b else B) for n, _, b in specs}
    receipts = {n: verify_build(bb) for n, bb in builds.items()}
    return {'build': str(B), 'source_sha': (receipt / 'source.sha').read_text().strip(),
            'executables': (receipt / 'executables.sha256').read_text()}


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--build', required=True); ap.add_argument('--campaign', required=True)
    ap.add_argument('--pairs', type=int, default=3); ap.add_argument('--control', required=True)
    ap.add_argument('--candidate', required=True); ap.add_argument('--common', default='')
    a = ap.parse_args()
    B, C = T / a.build, T / a.campaign
    assert Path('/proc/self/fd/9').resolve() == T / 'gpu.lock', 'GPU lock not held (use l3_pairs.sh)'
    assert not C.exists(), f'{C} exists'
    specs = [arm(a.control), arm(a.candidate)]
    builds = {n: (T / b if b else B) for n, _, b in specs}
    receipts = {n: verify_build(bb) for n, bb in builds.items()}
    assert not sp.check_output(['nvidia-smi', '--query-compute-apps=pid', '--format=csv,noheader'], text=True).strip(), 'GPU busy'
    C.mkdir(parents=True); (C / 'tmp').mkdir()
    common = dict(x.split('=', 1) for x in a.common.split(',') if x)
    arms = {n: e for n, e, _ in specs}
    ctl, cand = specs[0][0], specs[1][0]
    (C / 'receipt.json').write_text(json.dumps({'build': str(B), 'source_sha': receipts[ctl]['source_sha'],
        'executables': receipts[ctl]['executables'], 'arm_builds': receipts, 'harness_sha': sp.check_output(['git', '-C', str(Path(__file__).parent), 'rev-parse', 'HEAD'], text=True).strip(),
        'common': common, 'arms': arms, 'control': ctl, 'candidate': cand, 'started': time.strftime('%FT%TZ', time.gmtime())}, indent=1) + '\n')
    base = {k: v for k, v in os.environ.items() if not k.startswith('RELION_') and k not in ('NTHREADS', 'EXTRA_FLAGS')}
    base.update(RELION_BIN=str(B / 'bin'), TMPDIR=str(C / 'tmp'), OPENBLAS_NUM_THREADS='1',
                LD_LIBRARY_PATH='/opt/cuda/current/lib64:' + base.get('LD_LIBRARY_PATH', ''), **common)
    pairs = []
    for i in range(1, a.pairs + 1):
        order = [ctl, cand] if i % 2 else [cand, ctl]
        for name in order:
            d = C / f'pair{i}-{name}'
            env = dict(base, OUTDIR=str(d), RELION_BIN=str(builds[name] / 'bin'), **arms[name])
            d.mkdir()
            (d / 'env.json').write_text(json.dumps({k: v for k, v in env.items() if k.startswith(('RELION', 'NTHREADS', 'OUTDIR', 'EXTRA'))}, indent=1))
            with (d / 'run.log').open('x') as log:
                print('HOST_LOADAVG ' + Path('/proc/loadavg').read_text().strip(), file=log, flush=True)
                rc = sp.call(['bash', str(T / 'fixtures/L3.sh')], env=env, stdout=log, stderr=sp.STDOUT)
            s = (d / 'run.log').read_text()
            assert rc == 0 and 'EXIT_CODE 0' in s and 'Refinement has converged' in s, f'{d}: failed'
            for h in (1, 2): assert (d / f'run_half{h}_class001_unfil.mrc').exists()
            with (d / 'postproc.log').open('x') as log:
                sp.run(['bash', str(T / 'tools/postproc.sh'), str(d)], check=True, stdout=log, stderr=sp.STDOUT, cwd=str(T))
            for m in d.glob('*.mrc'):
                m.unlink()
            print(f'pair{i}-{name} {re.search(r"WALL_SECONDS (\S+)", s)[1]} s', flush=True)
        pairs.append((str(C / f'pair{i}-{ctl}'), str(C / f'pair{i}-{cand}'), order[0]))
    sys.path.insert(0, str(VAULT_TOOLS))
    from relopt import report, schema
    c = report.build_comparison(pairs, fixture='FIX-BG-L3', control=ctl, candidate=cand, pinned=PINNED)
    schema.check(c, 'paired-comparison')
    (C / 'comparison.json').write_text(json.dumps(c, indent=1, default=str) + '\n')
    (C / 'comparison.md').write_text(report.md_comparison(c) + '\n')
    print(report.md_comparison(c))


if __name__ == '__main__':
    main()
