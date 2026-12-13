#!/usr/bin/env python3
"""One native consensus update + one native multi-body update; not a quality/timing baseline."""
import collections
import hashlib
import json
import os
from pathlib import Path
import random
import re
import struct
import subprocess
import sys

T = Path('/opt/relion-opt-tools/testbed')
D = T / 'datasets/EMPIAR-10028/30k'
B = T / 'builds/V11-Ada'
M = T / 'runs/I62/mask-intake-r1'
O = T / 'runs/I62/smoke-r1'
REF = T / 'runs/D4/global/trunk/rib/run/run_class001.mrc'
ORIGINAL = REF.with_name('run_data.star')
OPT_FIELDS = ('_rlnModelStarFile', '_rlnModelStarFile2', '_rlnExperimentalDataStarFile', '_rlnOrientSamplingStarFile')


def h(path):
    with path.open('rb') as f:
        return hashlib.file_digest(f, 'sha256').hexdigest()


def particle_rows(file):
    text = file.read_text()
    lines = text.splitlines()
    i = lines.index('data_particles') + 1
    while lines[i].strip() != 'loop_':
        i += 1
    i += 1
    columns = []
    while lines[i].startswith('_'):
        columns.append(lines[i].split()[0]); i += 1
    rows = []
    for line in lines[i:]:
        if line.startswith('data_'):
            break
        if line.strip() and not line.startswith('#'):
            fields = line.split()
            assert len(fields) == len(columns), (file, line)
            rows.append(fields)
    return lines[:i], columns, rows


def roster(file):
    _, c, rows = particle_rows(file)
    names = [x[c.index('_rlnImageName')] for x in rows]
    ids = {x: int(r[c.index('_rlnRandomSubset')]) for x, r in zip(names, rows)}
    assert len(ids) == len(rows)
    return ids


def make_subset():
    pre, cols, rows = particle_rows(ORIGINAL)
    subsetcol = cols.index('_rlnRandomSubset')
    imagecol = cols.index('_rlnImageName')
    rnd = random.Random(6200)
    selected = sorted(i for half in (1, 2) for i in rnd.sample([i for i, x in enumerate(rows) if int(x[subsetcol]) == half], 120))
    stack = D/'subset.mrcs'
    with stack.open('rb') as f:
        nx, ny, nz, mode = struct.unpack('<4i', f.read(16))
    assert (nx, ny, nz, mode) == (360,360,30000,2)
    for i in selected:
        index, path = rows[i][imagecol].split('@')
        assert (D/path).resolve() == stack.resolve() and 1 <= int(index) <= nz
    output = O/'particles.star'
    output.write_text('\n'.join(pre + [' '.join(rows[i]) for i in selected]) + '\n')
    assert collections.Counter(roster(output).values()) == {1:120, 2:120}
    return output


def header_map(path):
    with path.open('rb') as f:
        a = f.read(1024)
    assert struct.unpack_from('<4i', a) == (360,360,360,2), path
    assert a[208:212] == b'MAP ' and path.stat().st_size >= 186625024, path


def check_checkpoint(root, count, expected):
    opt = root.with_name(root.name + '_it001_optimiser.star')
    fields = dict(x.split(maxsplit=1) for x in opt.read_text().splitlines() if x.strip().startswith(OPT_FIELDS))
    dependencies = [Path(fields[key].strip()) for key in OPT_FIELDS]
    assert all(p.is_file() for p in dependencies), dependencies
    assert roster(dependencies[2]) == expected, dependencies[2]
    maps = []
    for half, model in enumerate(dependencies[:2], 1):
        lines = [x.split()[0] for x in model.read_text().splitlines()
                 if x.split() and re.search(rf'_it001_half{half}_(?:body[0-9]+|class001)\.mrc$', x.split()[0])]
        paths = sorted(set(Path(x) for x in lines))
        assert len(paths) == count, (model, paths)
        for path in paths:
            header_map(path)
        maps.append(paths)
    if count == 3:
        metadata = dependencies[2].read_text()
        assert all(f'data_images_body_{k}' in metadata for k in range(1,4)), dependencies[2]
    return opt, dependencies, maps


def run(name, args, timeout, env):
    root = O/name
    root.mkdir()
    argv = ['mpirun', '--allow-run-as-root', '-n', '3', str(B/'bin/relion_refine_mpi'), '--o', str(root/'run'), *args]
    (root/'argv.json').write_text(json.dumps(argv, indent=2)+'\n')
    with (root/'run.log').open('wb') as log:
        result = subprocess.run(argv, cwd=D, env=env, stdout=log, stderr=subprocess.STDOUT, timeout=timeout)
    (root/'exit_code').write_text(str(result.returncode)+'\n')
    assert result.returncode == 0, (name, result.returncode, root/'run.log')
    log = (root/'run.log').read_text()
    assert 'GPU' in log and 'Expectation iteration 1' in log, root/'run.log'
    return root/'run'


def main():
    assert all(int(p.read_text().strip()) == 1 for p in Path('/sys/class/power_supply').glob('*/online'))
    assert {p.read_text().strip() for p in Path('/sys/devices/system/cpu/cpufreq').glob('policy*/energy_performance_preference')} == {'performance'}
    assert not any('mps' in p.lower() for p in subprocess.check_output(['nvidia-smi','--query-compute-apps=process_name','--format=csv,noheader'], text=True).splitlines())
    subprocess.run(['sha256sum','-c','executables.sha256'],cwd=B,check=True)
    subprocess.run(['sha256sum','-c','inputs.sha256'],cwd=M,check=True)
    O.mkdir(exist_ok=False)
    (O/'tmp').mkdir()
    env = {k:v for k,v in os.environ.items() if not k.startswith('RELION_')}
    env['LD_LIBRARY_PATH'] = '/opt/cuda/current/lib64:' + env.get('LD_LIBRARY_PATH','')
    env['TMPDIR'] = str(O/'tmp')
    for k in ('CUDA_DISABLE_PTX_JIT', 'CUDA_FORCE_PTX_JIT'):  # I79: PTX JIT stays enabled
        env.pop(k, None)
    particles = make_subset()
    expected = roster(particles)
    common = ['--gpu','0','--j','2','--pool','10','--auto_iter_max','1','--dont_combine_weights_via_disc',
              '--healpix_order','3','--auto_local_healpix_order','3','--oversampling','1','--offset_range','3','--offset_step','2']
    consensus = run('consensus', ['--auto_refine','--split_random_halves','--i',str(particles),'--ref',str(REF),
                                 '--ini_high','30','--pad','1','--ctf','--zero_mask','--flatten_solvent',
                                 '--particle_diameter','360','--sym','C1','--norm','--scale','--random_seed','6200',
                                 *common], 240, env)
    opt, inputs, halfmaps = check_checkpoint(consensus, 1, expected)
    (O/'restart.sha256').write_text(''.join(f'{h(p)}  {p}\n' for p in [opt,*inputs,*sum(halfmaps,[])]))
    multi = run('multibody', ['--continue',str(opt),'--multibody_masks',str(M/'bodies.star'),'--solvent_correct_fsc',
                              '--reconstruct_subtracted_bodies','--ini_high','30',*common], 270, env)
    opt2, outs, maps = check_checkpoint(multi, 3, expected)
    report = dict(result='native split-half three-body smoke', source=(B/'source.sha').read_text().strip(),
                  particles_per_half=dict(collections.Counter(expected.values())), start=str(opt), completion=str(opt2),
                  body_output_halfmaps=[[str(p) for p in half] for half in maps],
                  body_maps_sha256={str(p):h(p) for p in sum(maps,[])})
    (O/'smoke.json').write_text(json.dumps(report,indent=2)+'\n')
    print(json.dumps(report,indent=2))


if __name__ == '__main__':
    main()
