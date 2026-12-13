#!/usr/bin/env python3
"""I91 acceptance item 3: the 288 px S0b arm (head, seed 90) on two GPU followers without RELION_D2C_TEX2=0.

usage: mem288.py OUT BUILD   (testbed root, under the bench and GPU locks; runs/I91/queue-mem.sh)
Same subtraction, preparation and refinement as runs/I90/s0b.py arm 288s90 (mpirun -n 3), but with
builds/BUILD/bin/relion_refine_mpi and no RELION_* settings. Without the fix this arm ran out of GPU memory in the final
iteration in r1, r2 and r5 of I90 S0b (INT18); with RELION_D2C_TEX2=0 it completed (s0b-r6). The device-memory trace is
written by the queue (nvidia-smi). Large intermediates are deleted after scoring; OUT/summary.json keeps the numbers.
"""
import json, os, subprocess, sys
from pathlib import Path
sys.path.insert(0, '/opt/relion-opt-tools/testbed/runs/I90')
import s0  # noqa: E402

out, build = Path(sys.argv[1]).resolve(), sys.argv[2]
assert not os.environ.get('I90_RELION_ENV'), 'no RELION settings in this acceptance run'
s0.REFINE = s0.T / f'builds/{build}/bin/relion_refine_mpi'
assert s0.REFINE.exists(), s0.REFINE
out.mkdir(exist_ok=False)
res = dict(build=build, refine_binary=str(s0.REFINE))
res['sub'] = s0.subtract(out, 288, 3)
res['prep'] = s0.prep(out, 288, res['sub']['com_px'])
try:
    res['refine'] = s0.refine(out, '288s90', 288, res['sub'], res['prep'], seed='90', nmpi=3)
except subprocess.CalledProcessError as e:
    res['refine'] = dict(failed=f'rc {e.returncode}', dir=str(out / 'ref-288s90'))
    print('FAILED 288s90', e.returncode, flush=True)
s0.save(out / 'summary.json', res)
if 'failed' not in res['refine']:
    # against S0 288a (INT18, seed 90, both projector copies at 288 px in S0, which fitted with one fewer resident map)
    res['posecmp_vs_S0_288a'] = s0.posecmp(str(s0.T / 'runs/I90/s0-r1/ref-288a'), res['refine']['dir']) \
        if (s0.T / 'runs/I90/s0-r1/ref-288a/run_data.star').exists() else 'S0 288a data STAR deleted'
res['deleted_bytes'] = s0.cleanup(out)
s0.save(out / 'summary.json', res)
print(json.dumps({k: res[k] for k in ('refine',)}, indent=1))
print('I91_MEM288_DONE', out, flush=True)
