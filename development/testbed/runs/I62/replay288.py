#!/usr/bin/env python3
"""Replay I62 on the frozen 288-pixel consensus checkpoint (v2 restart since 2026-12-09)."""
import argparse
import json
import os
from pathlib import Path
import subprocess

import baseline as b

ROOT = b.T / 'runs/I62'
# FIX_RIB_VERSION selects the fixture (not a RELION_* variable, so queue scripts do not strip it):
#   v3 (default since 2026-12-09): the user's new body masks (fixture-288-r2, rebuild288_v3.py -> baseline-288-r3); the
#      consensus restart is v2's (body masks are not read by the consensus). All future jobs use v3.
#   v2: old masks (fixture-288-r1, baseline-288-r2), only to reproduce recorded v2 results. v1/v2/v3 are not comparable.
FIX_RIB_VERSION = os.environ.get('FIX_RIB_VERSION', 'v3')
assert FIX_RIB_VERSION in ('v2', 'v3'), FIX_RIB_VERSION
CAMPAIGN = ROOT / ('baseline-288-r3' if FIX_RIB_VERSION == 'v3' else 'baseline-288-r2')
FIXTURE = ROOT / ('fixture-288-r2' if FIX_RIB_VERSION == 'v3' else 'fixture-288-r1')
OPT = ROOT / 'baseline-288-r2/consensus/run_it002_optimiser.star'


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('out', type=Path, help='fresh immediate child of runs/I62')
    parser.add_argument('--updates', type=int, default=1, help='cap the native auto-refine after this many updates; use 45 for a full baseline repeat')
    parser.add_argument('--unsubtracted-reconstruction', action='store_true', help='diagnostic alternate reconstruction path; likelihood preparation remains subtracted')
    parser.add_argument('--verify-only', action='store_true', help='print verified effective arguments without starting a GPU process')
    parser.add_argument('--disable-ptx-jit', action='store_true', help='I79 diagnostic only: CUDA_DISABLE_PTX_JIT=1 (cuFFT plans then depend on the compute cache); tolerates I49 CPU fallback')
    ns=parser.parse_args()
    out=ns.out.resolve()
    assert (out.parent == ROOT or out.is_relative_to(b.T/'runs')) and not out.exists(), out
    assert 1 <= ns.updates <= b.MAX_BODY_UPDATES
    for folder,receipt in ((FIXTURE,'inputs.sha256'),(CAMPAIGN,'restart.sha256'),(b.B,'executables.sha256')):
        subprocess.run(['sha256sum','-c',receipt],cwd=folder,check=True)
    args=json.loads((CAMPAIGN/'native-a/argv.json').read_text())
    assert args[:7] == ['mpirun','--allow-run-as-root','-n','3',str(b.B/'bin/relion_refine_mpi'),'--o',str(CAMPAIGN/'native-a/run')]
    args=args[7:]
    assert args[:2] == ['--continue',str(OPT)] and args.count('--auto_iter_max') == 1
    assert args[args.index('--multibody_masks')+1] == str(FIXTURE/'bodies.star')
    assert '--reconstruct_subtracted_bodies' in args and '--solvent_correct_fsc' in args
    args[args.index('--auto_iter_max')+1] = str(ns.updates)
    if ns.unsubtracted_reconstruction:
        args.remove('--reconstruct_subtracted_bodies')
    if ns.verify_only:
        print(json.dumps({'cwd':str(FIXTURE),'out':str(out),'arguments':args},indent=2))
        return
    env=b.launch_env({k:v for k,v in os.environ.items() if not k.startswith('RELION_')})
    env.update(LD_LIBRARY_PATH='/opt/cuda/current/lib64:'+env.get('LD_LIBRARY_PATH',''))
    if ns.disable_ptx_jit:
        env['CUDA_DISABLE_PTX_JIT']='1'
    out.parent.mkdir(parents=True,exist_ok=True)
    log=b.run(out,args,env,5400,workdir=FIXTURE,monitor_stack=FIXTURE/'particles.mrcs',allow_i49_fallback=ns.disable_ptx_jit)
    expected=b.roster(FIXTURE/'particles.star')
    if ns.updates == b.MAX_BODY_UPDATES:
        b.score(out,env,expected,log,box=288,angpix='1.675',masks=FIXTURE,workdir=FIXTURE)
    elif ns.updates == 1:
        assert b.roster(out/'run_it001_data.star') == expected
        for body in (1,2,3):
            for half in (1,2):
                b.map_header(out/f'run_it001_half{half}_body{body:03d}_unfil.mrc',box=288)
        print('I62_REPLAY_FIRST_UPDATE_PASS',flush=True)


if __name__=='__main__':
    main()
