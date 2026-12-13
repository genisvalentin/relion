#!/usr/bin/env python3
"""Short real-particle 600 px extraction smoke for I85; not a performance or FSC run."""
import os
import random
import struct
import subprocess
import sys
from pathlib import Path

import numpy as np

T = Path('/opt/relion-opt-tools/testbed')
O = T / 'runs/I85/wide600-r1'
S = T / 'runs/I62/smoke-r1/particles.star'
D = T / 'datasets/EMPIAR-10028/30k'
REF = T / 'runs/D4/global/trunk/rib/run/run_class001.mrc'
B = Path(sys.argv[1]).resolve(strict=True)
BUILD = T / 'runs/I85/v12-stage'
N, OLD = 600, 360
lo, hi = (N - OLD) // 2, (N + OLD) // 2


def read_header(path):
    with path.open('rb') as f:
        header = bytearray(f.read(1024))
    nx, ny, nz, mode = struct.unpack_from('<4i', header)
    ext = struct.unpack_from('<i', header, 92)[0]
    assert nx == ny == OLD and mode == 2 and ext == 0 and header[208:212] == b'MAP '
    assert path.stat().st_size == 1024 + nx * ny * nz * 4
    return header, nz


def write_mrc(path, header, data_dims, cell_dims, sampled):
    nx, ny, nz = data_dims
    mx, my, mz = sampled
    struct.pack_into('<4i', header, 0, nx, ny, nz, 2)
    struct.pack_into('<3i', header, 28, mx, my, mz)
    struct.pack_into('<3f', header, 40, *cell_dims)
    struct.pack_into('<3f', header, 76, 0.0, 0.0, 0.0)
    struct.pack_into('<f', header, 216, 0.0)
    with path.open('xb') as f:
        f.write(header)
        f.truncate(1024 + nx * ny * nz * 4)
    return np.memmap(path, mode='r+', dtype='<f4', offset=1024, shape=(nz, ny, nx))


def main():
    assert (BUILD / 'verified.txt').is_file()
    subprocess.run(['sha256sum', '-c', 'executables.sha256'], cwd=BUILD, check=True)
    opower = Path('/sys/class/power_supply/AC/online')
    assert opower.read_text().strip() == '1'
    assert {p.read_text().strip() for p in Path('/sys/devices/system/cpu/cpufreq').glob('policy*/energy_performance_preference')} == {'performance'}
    O.mkdir()
    lines = S.read_text().splitlines()
    first_particle = lines.index('data_particles')
    opts = [i for i in range(first_particle) if lines[i].strip().startswith('1 opticsGroup1') or ' opticsGroup1 ' in lines[i]]
    assert len(opts) == 1
    i = opts[0]
    optics = lines[i].split()
    assert optics[6:] == ['360', '2']
    pix = float(optics[5]); optics[6] = '600'; lines[i] = ' '.join(optics)
    i = first_particle + 1
    while lines[i].strip() != 'loop_':
        i += 1
    i += 1
    j = i
    while lines[i].startswith('_'):
        i += 1
    cols = [line.split()[0] for line in lines[j:i]]
    image = cols.index('_rlnImageName')
    half = cols.index('_rlnRandomSubset')
    rows = [line.split() for line in lines[i:] if line.strip()]
    assert all(len(row) == len(cols) for row in rows)
    rng = random.Random(8500)
    selected = [row for h in ('1', '2') for row in rng.sample([row for row in rows if row[half] == h], 48)]
    header, nz = read_header(D / 'subset.mrcs')
    old_images = np.memmap(D / 'subset.mrcs', mode='r', dtype='<f4', offset=1024, shape=(nz, OLD, OLD))
    new_images = write_mrc(O / 'particles.mrcs', header, (N, N, len(selected)), (N*pix, N*pix, pix), (N,N,1))
    for k, row in enumerate(selected):
        idx, path = row[image].split('@')
        assert (D / path).resolve() == (D / 'subset.mrcs').resolve() and 1 <= int(idx) <= nz
        new_images[k,lo:hi,lo:hi] = old_images[int(idx)-1]
        row[image] = f'{k+1}@{O / "particles.mrcs"}'
    new_images.flush()
    star = O / 'particles.star'
    star.write_text('\n'.join(lines[:i] + [' '.join(row) for row in selected]) + '\n')
    header, nz = read_header(REF)
    assert nz == OLD
    original = np.memmap(REF, mode='r', dtype='<f4', offset=1024, shape=(OLD, OLD, OLD))
    ref = O / 'ref.mrc'
    volume = write_mrc(ref, header, (N,N,N), (N*pix,)*3, (N,N,N))
    volume[lo:hi,lo:hi,lo:hi] = original
    volume.flush()
    del volume, original, new_images, old_images
    env = {k: v for k,v in os.environ.items() if not k.startswith('RELION_') and k not in {'CUDA_DISABLE_PTX_JIT', 'CUDA_FORCE_PTX_JIT'}}
    env.update(RELION_I85_NOISE_GRID='2', RELION_A2_BATCH='0', OPENBLAS_NUM_THREADS='1')
    # Do not use --firstiter_cc: that deliberately bypasses I85.
    cmd = [str(T / 'gpu_lock.sh'), str(B / 'relion_refine'), '--i', str(star), '--ref', str(ref), '--o', str(O/'run'),
           '--K', '1', '--iter', '1', '--ini_high', '30', '--pad', '1', '--ctf', '--gpu', '0', '--j', '2',
           '--healpix_order', '2', '--oversampling', '1', '--offset_range', '3', '--offset_step', '2',
           '--zero_mask', '--flatten_solvent', '--norm', '--scale', '--particle_diameter', '360', '--sym', 'C1', '--random_seed', '8500']

    with (O/'run.log').open('w') as log:
        result = subprocess.run(cmd, stdout=log, stderr=subprocess.STDOUT, env=env, text=True, timeout=360)
        print(f'EXIT_CODE {result.returncode}', file=log)
    result.check_returncode()
    subprocess.run(['python3', str(BUILD/'export/relion-opt-v12/tests/i85_noise_grid.py'), str(O/'run.log')], check=True)
    with (O/'run_it001_class001.mrc').open('rb') as f:
        header = f.read(16)
    assert struct.unpack('<4i', header) == (N,N,N,2)
    print('I85_WIDE600_SMOKE_PASS particles=96; extraction box=600; active Fourier grid may be smaller')


if __name__ == '__main__':
    main()
