#!/usr/bin/env python3
"""Report I62 repeat spread and per-body dispatch history from completed outputs only."""
import json
import math
from pathlib import Path
import re
import subprocess
import sys

import numpy as np
from baseline import BODY_NAMES, T, h, roster
from fsc_metrics import measure
from starfile_np import read_star


def main():
    campaign = Path(sys.argv[1]).resolve()
    raw = json.loads((campaign/'result.json').read_text())
    assert set(raw) == {'native-a','native-b'}
    assert all(set(v) == set(BODY_NAMES) for v in raw.values())
    roster0 = roster(campaign/'particles.star')
    assert len(sys.argv) in (2,3), 'usage: report_baseline.py CAMPAIGN [NEW_REPORT_DIRECTORY_BASENAME]'
    name = sys.argv[2] if len(sys.argv) == 3 else 'reports'
    assert re.fullmatch(r'reports(?:-[a-z0-9-]+)?',name), name
    out = campaign/name
    out.mkdir(exist_ok=False)
    trajectory = {}
    rep = T/'tools/refine_report.py'
    for arm in ('consensus','native-a','native-b'):
        run = campaign/arm
        assert json.loads((run/'exit.json').read_text())['exit_code']==0
        subprocess.run([sys.executable,str(rep),'table',str(run),'--md',str(out/f'{arm}.md'),'--json',str(out/f'{arm}.json')],check=True,stdout=subprocess.DEVNULL)
        if arm=='consensus': continue
        assert roster(run/'run_data.star') == roster0
        for k, body in enumerate(BODY_NAMES,1):
            receipt=raw[arm][body]
            assert all(h(Path(p))==expected for p,expected in zip(receipt['halfmaps'],receipt['halfmap_shas'],strict=True))
            fst,_ = measure(str(run/f'body{k:03d}'))
            assert all(math.isfinite(float(x)) for x in fst) and np.array_equal(fst[:2],[receipt['fsc143'],receipt['fsc50']])
        trajectory[arm] = []
        for model in sorted(run.glob('run_it*_half1_model.star')):
            it=int(re.search(r'_it(\d+)_',model.name)[1])
            st=read_star(model)
            if it == 0: continue
            row=st.block('model_bodies').first_loop
            fixed=list(map(int,row['rlnBodyKeepFixed']))
            rot=list(map(float,row['rlnAccuracyRotations']))
            m=st.block('model_general')
            trajectory[arm].append(dict(iteration=it, model_box=int(m.get('_rlnCurrentImageSize')), fixed=fixed, accuracy_deg=rot))
            assert len(fixed)==len(rot)==3
        assert trajectory[arm] and all(any(not r['fixed'][k] for r in trajectory[arm]) for k in range(3))
    spread = {}
    for k,body in enumerate(BODY_NAMES,1):
        la=campaign/'native-a'/f'body{k:03d}'
        lb=campaign/'native-b'/f'body{k:03d}'
        va,ra=measure(str(la)); vb,rb=measure(str(lb))
        assert np.array_equal(ra,rb),body
        delta=np.asarray(vb)-va
        spread[body]=dict(native_a=list(map(float,va)),native_b=list(map(float,vb)),delta_b_minus_a=list(map(float,delta)),
                          within_repeat_envelope=bool((abs(delta[:2]) <= .10).all()),strict=bool((abs(delta[:2]) <= .02).all() and abs(delta[3]) <= .005))
        for arm in raw:
            fsc=read_star(campaign/arm/f'body{k:03d}'/'pp/postprocess.star').block('fsc').first_loop
            r=np.array(fsc['rlnResolution'],dtype=float)
            f=np.array(fsc['rlnFourierShellCorrelationCorrected'],dtype=float)
            crossings={str(t):list(map(float,1/r[np.where((f[1:]<t)&(f[:-1]>=t))[0]+1])) for t in (.143,.5)}
            spread[body][arm+'_crossing_shell_A']=crossings
        subprocess.run([sys.executable,str(rep),'fsc',f'native-a={la}@final',f'native-b={lb}@final','--svg',str(out/f'body{k:03d}-fsc.svg'),
                        '--md',str(out/f'body{k:03d}-fsc.md'),'--title',body+' — corrected masked FSC','--diff'],check=True,stdout=subprocess.DEVNULL)
    summary=dict(fsc_spread=spread,body_history=trajectory,updates={a:len(x) for a,x in trajectory.items()})
    (out/'summary.json').write_text(json.dumps(summary,indent=2,allow_nan=False)+'\n')
    for body,d in spread.items():
        print(body,d)
    print('Per-body repeat envelope',all(v['within_repeat_envelope'] for v in spread.values()))
    return 0 if all(v['within_repeat_envelope'] for v in spread.values()) else 1


if __name__=='__main__':
    raise SystemExit(main())
