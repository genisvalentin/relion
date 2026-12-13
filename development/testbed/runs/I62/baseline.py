#!/usr/bin/env python3
"""I62: freeze a real 6k-particle split-half ribosome baseline (native v11 Ada)."""
from collections import Counter
import hashlib
import json
import math
import os
from pathlib import Path
import random
import re
import signal
import struct
import subprocess
import sys
import time

from smoke import B, D, M, T, REF, ORIGINAL, OPT_FIELDS, h, header_map, particle_rows, roster

sys.path.insert(0, str(T / 'tools'))
from fsc_metrics import measure  # existing project scorer
from starfile_np import read_star

N = 6000
SEED = 62006
CONSENSUS_MAX = 2
MAX_BODY_UPDATES = 45
P = B / 'install/bin/relion_postprocess'
MASK_NAMES = ('mask_lsu.mrc', 'mask_ssu_body.mrc', 'mask_ssu_head.mrc')
BODY_NAMES = ('LSU', 'SSU body', 'SSU head')
SCORE_APX = '1.34'
EXPECTED_SOURCE = '5897ed9d0039444a38ad37890d32153539950e64'
COMMON = ['--gpu','0','--j','4','--pool','10','--dont_combine_weights_via_disc', '--oversampling','1',
          '--healpix_order','4','--auto_local_healpix_order','4','--offset_range','3','--offset_step','1.5']


def save(path, payload):
    path.write_text(json.dumps(payload, indent=2, allow_nan=False) + '\n')


def preflight():
    power = {str(p): p.read_text().strip() for p in Path('/sys/class/power_supply').glob('*/online')}
    cpu = {p.read_text().strip() for p in Path('/sys/devices/system/cpu/cpufreq').glob('policy*/energy_performance_preference')}
    assert power and set(power.values()) == {'1'} and cpu == {'performance'}, (power, cpu)
    assert not subprocess.check_output(['nvidia-smi','--query-compute-apps=process_name','--format=csv,noheader']).strip()
    assert (B/'source.sha').read_text().strip() == EXPECTED_SOURCE
    assert h(P) == '943a6a74bbfcdf36845d819560a1c5129c67858efec21f84e01ca5f450206829'
    subprocess.run(['sha256sum','-c','executables.sha256'],cwd=B,check=True)
    subprocess.run(['sha256sum','-c','inputs.sha256'],cwd=M,check=True)
    return dict(ac=power,epp=sorted(cpu),cpu_max=Path('/sys/fs/cgroup/cpu.max').read_text().strip(),
                gpu=subprocess.check_output(['nvidia-smi','--query-gpu=name,driver_version,memory.total','--format=csv,noheader'],text=True).strip())


def freeze_particles(out):
    pre, cols, rows = particle_rows(ORIGINAL)
    img, half, optics = [cols.index(x) for x in ('_rlnImageName','_rlnRandomSubset','_rlnOpticsGroup')]
    assert len(rows) == 30000 and len({r[img] for r in rows}) == len(rows)
    assert {r[optics] for r in rows} == {'1'} and {r[half] for r in rows} == {'1','2'}
    stack = D/'subset.mrcs'
    with stack.open('rb') as f:
        buf = f.read(1024)
    assert struct.unpack_from('<4i',buf) == (360,360,30000,2) and buf[208:212] == b'MAP '
    assert stack.stat().st_size == 1024 + struct.unpack_from('<i',buf,92)[0] + 360*360*30000*4
    for r in rows:
        index, fname = r[img].split('@',1)
        assert 1 <= int(index) <= 30000 and (D/fname).resolve() == stack.resolve()
    rng = random.Random(SEED)
    ix = sorted(i for z in ('1','2') for i in rng.sample([i for i,r in enumerate(rows) if r[half]==z],N//2))
    output = out/'particles.star'
    output.write_text('\n'.join(pre+[' '.join(rows[i]) for i in ix])+'\n')
    want = {rows[i][img]:int(rows[i][half]) for i in ix}
    assert roster(output) == want and Counter(want.values()) == {1:N//2,2:N//2}
    save(out/'particles.json',dict(n=N,seed=SEED,source=str(ORIGINAL),source_sha=h(ORIGINAL),star_sha=h(output),
                                  stack=str(stack),stack_size=stack.stat().st_size,stack_sha=h(stack),half_counts=Counter(want.values())))
    return output,want


def map_header(path, box=360):
    with path.open('rb') as f:
        a = f.read(1024)
    assert len(a) == 1024, path
    assert struct.unpack_from('<4i', a) == (box,box,box,2), path
    assert a[208:212] == b'MAP ' and path.stat().st_size == 1024 + struct.unpack_from('<i',a,92)[0] + 4*box**3, path


def check_checkpoint(directory, iteration, expected, box=360):
    root = directory/f'run_it{iteration:03d}'
    opt = Path(str(root)+'_optimiser.star')
    lines = [line.split(maxsplit=1) for line in opt.read_text().splitlines() if line.strip().startswith(OPT_FIELDS)]
    fields = dict(lines)
    deps = {k:Path(fields[k].strip()) for k in OPT_FIELDS}
    assert all(p.is_file() for p in deps.values()), deps
    assert roster(deps[OPT_FIELDS[2]]) == expected
    maps=[]
    for half,key in enumerate(OPT_FIELDS[:2],1):
        model=deps[key]
        target=Path(str(root)+f'_half{half}_class001.mrc')
        assert target.is_file() and str(target) in model.read_text(), (target,model)
        map_header(target,box)
        maps.append(target)
    assert h(maps[0]) != h(maps[1])
    return [opt,*deps.values(),*maps]


I49_FALLBACK = re.compile(r'^I49 (?:cuFFT|CUDA) error|^I49: (?:not enough device memory|device chain flagged error)', re.M)


def launch_env(env):
    """I79: never inherit PTX-JIT switches. With CUDA_DISABLE_PTX_JIT=1, cuFFT plan creation depends on the driver
    compute cache, and I49 silently falls back to CPU reconstruction (runs/I63/probes/jit_cache_probe.txt)."""
    return {k: v for k, v in env.items() if k not in ('CUDA_DISABLE_PTX_JIT', 'CUDA_FORCE_PTX_JIT')}


def run(directory, args, env, limit, *, workdir=D, monitor_stack=None, allow_i49_fallback=False):
    directory.mkdir()
    # Separate TMPDIR per arm and bounded commands. SIGTERM goes to the MPI group on watchdog expiry.
    arm_env = dict(env,TMPDIR=str(directory/'tmp'))
    (directory/'tmp').mkdir()
    argv = ['mpirun','--allow-run-as-root','-n','3',str(B/'bin/relion_refine_mpi'),'--o',str(directory/'run'),*args]
    save(directory/'argv.json',argv)
    save(directory/'launch.json',{'cwd':str(workdir),'source':EXPECTED_SOURCE,'python':sys.version,
         'env':{k:arm_env.get(k) for k in ('LD_LIBRARY_PATH','TMPDIR','CUDA_DISABLE_PTX_JIT','CUDA_FORCE_PTX_JIT','CUDA_CACHE_PATH')},'RELION_env':{},'preflight':preflight()})
    print('START',directory,flush=True)
    t0=time.monotonic()
    with (directory/'run.log').open('wb') as log:
        proc = subprocess.Popen(argv,cwd=workdir,env=arm_env,stdout=log,stderr=subprocess.STDOUT,start_new_session=True)
        with (directory/'monitor.log').open('wb') as logmon:
            mon=subprocess.Popen(['bash',str(T/'tools/runmon.sh'),str(directory/'runmon.csv'),str(proc.pid),str(monitor_stack or D/'subset.mrcs')],
                                 cwd=T,env=arm_env,stdout=logmon,stderr=subprocess.STDOUT,start_new_session=True)
            try:
                rc=proc.wait(timeout=limit)
            except (subprocess.TimeoutExpired, KeyboardInterrupt):
                os.killpg(proc.pid,signal.SIGTERM)
                try: proc.wait(timeout=20)
                except subprocess.TimeoutExpired:
                    os.killpg(proc.pid,signal.SIGKILL); proc.wait()
                raise
            finally:
                if mon.poll() is None:
                    os.killpg(mon.pid,signal.SIGTERM); mon.wait()
                save(directory/'exit.json',dict(exit_code=proc.returncode,wall_s=time.monotonic()-t0))
    log=(directory/'run.log').read_text(errors='replace')
    fallbacks=I49_FALLBACK.findall(log)
    save(directory/'i49.json',dict(fallback_lines=len(fallbacks),kinds=sorted(set(fallbacks))))
    print('I49_FALLBACK_LINES',len(fallbacks),flush=True)
    assert rc == 0 and 'Thread 0 on follower 1 mapped to device 0' in log and 'Thread 0 on follower 2 mapped to device 0' in log, directory
    assert allow_i49_fallback or not fallbacks, (directory, 'I49 reconstruction fell back to the CPU', len(fallbacks))
    print('DONE',directory,flush=True)
    return log


def score(directory, env, expected, log, *, box=360, angpix=SCORE_APX, masks=M, workdir=D):
    expect=re.findall(r'Expectation iteration\s+(\d+)',log)
    assert expect and len(expect) >= 3, (directory,expect)
    assert 'Refinement has converged, stopping now' in log, (directory,'native convergence missing')
    final=directory/'run_data.star'
    assert roster(final) == expected
    assert all(f'data_images_body_{k}' in final.read_text() for k in range(1,4))
    model_pairs={}
    results={}
    for k,(body,mask) in enumerate(zip(BODY_NAMES,MASK_NAMES),1):
        assert re.search(rf'Calculating solvent-corrected gold-standard FSC for {k}th body',log), (body,directory)
        finals=[directory/f'run_half{half}_body{k:03d}_unfil.mrc' for half in (1,2)]
        iteration='final'
        if not all(p.is_file() for p in finals):
            pat=re.compile(rf'run_it(\d+)_half1_body{k:03d}_unfil\.mrc')
            history=sorted([(int(pat.fullmatch(p.name)[1]),p) for p in directory.glob(f'run_it*_half1_body{k:03d}_unfil.mrc') if pat.fullmatch(p.name)],reverse=True)
            for it,path in history:
                pair=path.with_name(path.name.replace('_half1_','_half2_'))
                if pair.is_file():
                    finals=[path,pair]; iteration=it; break
        for p in finals: map_header(p,box)
        hashes=[h(p) for p in finals]
        assert len(set(hashes))==2, finals
        model_pairs[body]=finals
        root=directory/f'body{k:03d}'
        pp=root/'pp'; pp.mkdir(parents=True)
        argv=[str(P),'--i',str(finals[0]),'--i2',str(finals[1]),'--o',str(pp/'postprocess'),
              '--angpix',angpix,'--mask',str(masks/mask),'--force_mask','--random_seed','62006']
        save(pp/'argv.json',argv)
        pp_env=dict(env,TMPDIR=str(directory/'tmp'))
        with (pp/'run.log').open('wb') as f:
            subprocess.run(argv,cwd=workdir,env=pp_env,stdout=f,stderr=subprocess.STDOUT,check=True,timeout=240)
        st=read_star(pp/'postprocess.star')
        assert st.block('fsc').first_loop is not None
        values,grid=measure(str(root))
        assert len(grid)==box//2+1 and all(math.isfinite(float(x)) for x in values), (body,values,len(grid))
        results[body]=dict(mask_sha=h(masks/mask),score_iteration=iteration,halfmaps=list(map(str,finals)),halfmap_shas=hashes,
             fsc143=float(values[0]),fsc50=float(values[1]),unmasked143=float(values[2]),mean_corrected_fsc_shells_60_120=float(values[3]))
        save(directory/'body_fsc.json',results)
        print('FSC',body,values[:2],flush=True)
    assert len({x for v in results.values() for x in v['halfmap_shas']})==6
    full=Counter(int(n) for n in expect)
    assert all(x==1 for x in full.values()),full
    save(directory/'quality.json',dict(fsc=results,expectation_updates=list(full),particles_per_half=Counter(expected.values()),
          in_run_fsc_warnings=[s.strip() for s in log.splitlines() if 'FSC dipped' in s]))
    return results


def main():
    assert len(sys.argv)==2, 'usage: baseline.py NEW_CAMPAIGN_NAME'
    name = sys.argv[1]
    assert re.fullmatch(r'baseline-[a-z0-9-]+',name),name
    out=T/'runs/I62'/name
    preflight()
    out.mkdir(exist_ok=False)
    env={k:v for k,v in os.environ.items() if not k.startswith('RELION_')}
    env['LD_LIBRARY_PATH']='/opt/cuda/current/lib64:'+env.get('LD_LIBRARY_PATH','')
    env=launch_env(env)  # I79: PTX JIT stays enabled
    particles,expected=freeze_particles(out)
    cargs=['--auto_refine','--split_random_halves','--i',str(particles),'--ref',str(REF),
           '--ini_high','20','--pad','1','--ctf','--zero_mask','--flatten_solvent','--particle_diameter','360','--sym','C1',
           '--norm','--scale','--random_seed',str(SEED),'--auto_iter_max',str(CONSENSUS_MAX),*COMMON]
    run(out/'consensus',cargs,env,1800)
    restart=check_checkpoint(out/'consensus',CONSENSUS_MAX,expected)
    receipt=out/'restart.sha256'
    receipt.write_text(''.join(f'{h(p)}  {p}\n' for p in restart))
    results={}
    for arm in ('native-a','native-b'):
        subprocess.run(['sha256sum','-c',str(receipt)],check=True)
        log=run(out/arm,['--continue',str(restart[0]),'--multibody_masks',str(M/'bodies.star'),
              '--solvent_correct_fsc','--reconstruct_subtracted_bodies','--ini_high','15',
              '--auto_iter_max',str(MAX_BODY_UPDATES),*COMMON],env,5400)
        results[arm]=score(out/arm,env,expected,log)
    save(out/'result.json',results)
    print('I62_BASELINE_COMPLETE',out/'result.json',flush=True)


if __name__=='__main__':
    main()
