#!/usr/bin/env python3
"""Pinned-candidate L3-MBRIB / L2-MBSMOKE wrapper: runs/I62/replay288.py with another build and RELION_* switches.

usage: l3.py OUT --build NAME [--env K=V ...] [--updates 45]
Same frozen 288-grid restart, native argv (only --o, --auto_iter_max and the executable differ), I79 launch rules
(PTX JIT enabled, any I49 CPU fallback fails the run), runmon, and the I62 per-body scoring at --updates 45.
Disk rule: after scoring the run is swept with tools/clean_runs.py (KEEP_OUTPUTS=1 keeps the maps); refuses to
start with less than 60 GB free.
"""
import argparse, json, os, subprocess, sys
from pathlib import Path

sys.path.insert(0, '/opt/relion-opt-tools/testbed/runs/I62')
import baseline as b  # noqa: E402
import replay288 as r  # noqa: E402

ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
ap.add_argument('out', type=Path)
ap.add_argument('--build', required=True)
ap.add_argument('--env', action='append', default=[], help='RELION_* switch K=V for the candidate arm')
ap.add_argument('--updates', type=int, default=45)
ns = ap.parse_args()
out = ns.out.resolve()
assert __import__('shutil').disk_usage(b.T).free > 60e9, 'less than 60 GB free on the testbed disk: clean up first'
assert out.is_relative_to(b.T / 'runs') and not out.exists(), out
build = b.T / 'builds' / ns.build
extra = dict(kv.split('=', 1) for kv in ns.env)
assert all(k.startswith('RELION_') for k in extra), extra
for folder, receipt in ((r.FIXTURE, 'inputs.sha256'), (r.CAMPAIGN, 'restart.sha256'), (build, 'executables.sha256')):
    subprocess.run(['sha256sum', '-c', '--quiet', receipt], cwd=folder, check=True)
args = json.loads((r.CAMPAIGN / 'native-a/argv.json').read_text())
assert args[:7] == ['mpirun', '--allow-run-as-root', '-n', '3', str(b.B / 'bin/relion_refine_mpi'), '--o', str(r.CAMPAIGN / 'native-a/run')]
args = args[7:]
assert args[:2] == ['--continue', str(r.OPT)] and args.count('--auto_iter_max') == 1
args[args.index('--auto_iter_max') + 1] = str(ns.updates)
env = b.launch_env({k: v for k, v in os.environ.items() if not k.startswith('RELION_')})
env.update(LD_LIBRARY_PATH='/opt/cuda/current/lib64:' + env.get('LD_LIBRARY_PATH', ''), **extra)
out.parent.mkdir(parents=True, exist_ok=True)
b.B = build   # baseline.run() builds the argv from this module global
b.EXPECTED_SOURCE = (build / 'source.sha').read_text().strip()   # baseline.preflight() pins the build's source
log = b.run(out, args, env, 5400, workdir=r.FIXTURE, monitor_stack=r.FIXTURE / 'particles.mrcs')
b.save(out / 'candidate.json', dict(build=str(build), source=(build / 'source.sha').read_text().strip(), env=extra))
expected = b.roster(r.FIXTURE / 'particles.star')
if ns.updates == b.MAX_BODY_UPDATES:
    b.score(out, env, expected, log, box=288, angpix='1.675', masks=r.FIXTURE, workdir=r.FIXTURE)
    print('L3_CANDIDATE_SCORED', out, flush=True)
    if os.environ.get('KEEP_OUTPUTS') != '1':   # disk rule: body_fsc.json/quality.json are the receipts; maps go
        subprocess.run([sys.executable, str(b.T / 'tools/clean_runs.py'), '--apply', str(out)], check=False)
elif ns.updates == 1:
    assert b.roster(out / 'run_it001_data.star') == expected
    for body in (1, 2, 3):
        for half in (1, 2):
            b.map_header(out / f'run_it001_half{half}_body{body:03d}_unfil.mrc', box=288)
    print('L2_CANDIDATE_FIRST_UPDATE_PASS', flush=True)
