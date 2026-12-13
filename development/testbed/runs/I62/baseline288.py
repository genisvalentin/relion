#!/usr/bin/env python3
"""Run two native I62 trajectories on the verified memory-bounded copy."""
import json
import os
from pathlib import Path
import re
import subprocess
import sys

import baseline as b


def main():
    assert len(sys.argv)==3, 'usage: baseline288.py FIXTURE_DIR NEW_CAMPAIGN_DIR'
    fixture=Path(sys.argv[1]).resolve(); out=Path(sys.argv[2]).resolve()
    assert fixture.parent==out.parent==b.T/'runs/I62'
    assert re.fullmatch(r'baseline-288-[a-z0-9-]+',out.name)
    b.preflight()
    subprocess.run(['sha256sum','-c','inputs.sha256'],cwd=fixture,check=True)
    info=json.loads((fixture/'fixture.json').read_text())
    assert (info['box'],info['angpix'],info['count'],info['half_counts'])==(288,1.675,6000,{'1':3000,'2':3000})
    star=fixture/'particles.star'; expected=b.roster(star)
    assert expected=={new:half for _,new,half in info['old_new_half']}
    assert {old:half for old,_,half in info['old_new_half']}==b.roster(b.T/'runs/I62/baseline-6k-r1/particles.star')
    out.mkdir(exist_ok=False)
    (out/'particles.star').symlink_to(star)
    env={k:v for k,v in os.environ.items() if not k.startswith('RELION_')}
    env['LD_LIBRARY_PATH']='/opt/cuda/current/lib64:'+env.get('LD_LIBRARY_PATH','')
    env=b.launch_env(env)  # I79: PTX JIT stays enabled
    flags=b.COMMON.copy()
    flags[flags.index('--j')+1]='2'
    # Continuation syntax expects shifts in pixels on new body initialization. Keep the physical range/step.
    flags[flags.index('--offset_range')+1]='2.4'
    flags[flags.index('--offset_step')+1]='1.2'
    deps={'workdir':fixture,'monitor_stack':fixture/'particles.mrcs'}
    pre=['--auto_refine','--split_random_halves','--i',str(star),'--ref',str(fixture/'reference.mrc'),'--ini_high','20','--pad','1',
         '--ctf','--zero_mask','--flatten_solvent','--particle_diameter','360','--sym','C1','--norm','--scale','--random_seed',str(b.SEED),
         '--auto_iter_max',str(b.CONSENSUS_MAX),*flags]
    b.run(out/'consensus',pre,env,1800,**deps)
    restart=b.check_checkpoint(out/'consensus',b.CONSENSUS_MAX,expected,box=288)
    fingerprint=out/'restart.sha256'
    fingerprint.write_text(''.join(f'{b.h(p)}  {p}\n' for p in restart))
    for arm in ('native-a','native-b'):
        subprocess.run(['sha256sum','-c',str(fingerprint)],check=True)
        args=['--continue',str(restart[0]),'--multibody_masks',str(fixture/'bodies.star'), '--solvent_correct_fsc',
              '--reconstruct_subtracted_bodies','--ini_high','15','--auto_iter_max',str(b.MAX_BODY_UPDATES),*flags]
        log=b.run(out/arm,args,env,5400,**deps)
        b.score(out/arm,env,expected,log,box=288,angpix='1.675',masks=fixture,workdir=fixture)
    b.save(out/'result.json',{arm:json.loads((out/arm/'body_fsc.json').read_text()) for arm in ('native-a','native-b')})
    print('I62_BASELINE_COMPLETE',out/'result.json',flush=True)


if __name__=='__main__':
    main()
