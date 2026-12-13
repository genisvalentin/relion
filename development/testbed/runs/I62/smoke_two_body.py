#!/usr/bin/env python3
"""Native two-body smoke complementing the three-body I62 development fixture."""
import json
import os
from pathlib import Path
import subprocess

import numpy as np
import baseline as b

I = b.T/'runs/I62'
SRC = I/'smoke-r1'
OUT = I/'smoke-two-body-r1'


def main():
    b.preflight()
    subprocess.run(['sha256sum','-c',str(SRC/'restart.sha256')],check=True)
    opt = SRC/'consensus/run_it001_optimiser.star'
    take = ('mask_lsu.mrc','mask_ssu_body.mrc')
    OUT.mkdir(exist_ok=False)
    star=OUT/'bodies.star'
    star.write_text('data_\n\nloop_\n_rlnBodyMaskName #1\n_rlnBodyRotateRelativeTo #2\n'
                   '_rlnBodySigmaAngles #3\n_rlnBodySigmaOffsetAngst #4\n'+
                   ''.join(f'{b.M/name} {partner} 10 2.7\n' for name,partner in zip(take,(2,1))))
    env={k:v for k,v in os.environ.items() if not k.startswith('RELION_')}
    env['LD_LIBRARY_PATH']='/opt/cuda/current/lib64:'+env.get('LD_LIBRARY_PATH','')
    env=b.launch_env(env)  # I79: PTX JIT stays enabled
    args=['--continue',str(opt),'--multibody_masks',str(star),'--solvent_correct_fsc','--reconstruct_subtracted_bodies','--ini_high','30',
          '--auto_iter_max','1','--gpu','0','--j','2','--pool','10','--dont_combine_weights_via_disc','--oversampling','1',
          '--healpix_order','3','--auto_local_healpix_order','3','--offset_range','3','--offset_step','2']
    run=OUT/'native'
    log=b.run(run,args,env,280)
    assert 'Expectation iteration 1' in log
    assert len([x for x in log.splitlines() if 'A2_STATS' in x and 'particles_total=120' in x])==2
    out_data=run/'run_it001_data.star'
    assert b.roster(out_data)==b.roster(SRC/'particles.star')
    body_tables={l.strip() for l in out_data.read_text().splitlines() if l.startswith('data_images_body_')}
    assert body_tables=={'data_images_body_1','data_images_body_2'},body_tables
    pairs={}
    for ibody in (1,2):
        for half in (1,2):
            p=run/f'run_it001_half{half}_body{ibody:03d}_unfil.mrc'
            b.map_header(p)
            data=np.memmap(p,dtype='<f4',mode='r',offset=1024)
            assert np.isfinite(data).all() and data.max()>data.min(),p
            pairs[str(p)]=b.h(p)
    assert len(set(pairs.values()))==4
    b.save(OUT/'smoke.json',dict(exit=0,base=b.EXPECTED_SOURCE,checkpoint=str(opt),mask_star_sha=b.h(star),half_maps=pairs,particles=240))
    print('I62_TWO_BODY_SMOKE_PASS',flush=True)


if __name__=='__main__':
    main()
