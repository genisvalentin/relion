#!/usr/bin/env python3
"""Stage NVIDIA's checksum-verified CUDA 12.9.1 Linux redistributables under the testbed.

Usage: stage-cuda-12.py [NVIDIA CDN IP override, if container DNS is unavailable].
Does not modify the system search path, driver, or /opt/cuda/current.
"""
from concurrent.futures import ThreadPoolExecutor
from hashlib import file_digest
import json
from pathlib import Path
import subprocess
import sys

T = Path('/opt/relion-opt-tools/testbed')
ROOT = T / 'toolchains' / 'cuda-12.9.1'
CACHE = T / 'toolchains' / 'cuda-12.9.1-redist'
BASE = 'https://developer.download.nvidia.com/compute/cuda/redist/'
PARTS = ('cuda_nvcc', 'cuda_cudart', 'cuda_cccl', 'cuda_cuobjdump', 'cuda_nvdisasm',
         'cuda_nvtx', 'libcublas', 'libcufft', 'libcurand', 'libnvjitlink')
CURL = ['curl', '--fail', '--silent', '--show-error', '--location', '--connect-timeout', '12', '--retry', '2']
if len(sys.argv) == 2:
    CURL += ['--resolve', f'developer.download.nvidia.com:443:{sys.argv[1]}']
elif len(sys.argv) != 1:
    sys.exit(__doc__)


def run(*args, **kw):
    return subprocess.run(args, check=True, **kw)


def digest(path):
    with path.open('rb') as f:
        return file_digest(f, 'sha256').hexdigest()


def main():
    CACHE.mkdir(parents=True, exist_ok=True)
    if ROOT.exists():
        sys.exit(f'Refusing to replace existing toolkit at {ROOT}')
    manifest = CACHE/'redistrib_12.9.1.json'
    run(*CURL, '--max-time', '60', BASE+manifest.name, '-o', manifest)
    doc = json.loads(manifest.read_text())
    if doc['release_label'] != '12.9.1':
        sys.exit('Unexpected manifest release')

    def download(name):
        info = doc[name]['linux-x86_64']
        rel = info['relative_path']
        path = CACHE/Path(rel).name
        if not path.exists():
            part = path.with_suffix('.partial')
            run(*CURL, '--max-time', '900', '--continue-at', '-', BASE+rel, '-o', part)
            if part.stat().st_size != int(info['size']) or digest(part) != info['sha256']:
                sys.exit(f'Invalid downloaded archive for {name}')
            part.rename(path)
        elif path.stat().st_size != int(info['size']) or digest(path) != info['sha256']:
            sys.exit(f'Invalid cached archive for {name}')
        print(name, 'verified', flush=True)
        return name, path, info['sha256']

    with ThreadPoolExecutor(max_workers=3) as pool:
        archives = list(pool.map(download, PARTS))
    stage = ROOT.with_name(ROOT.name+'.staging')
    stage.mkdir()
    (stage/'licenses').mkdir()
    # Other jobs use this lock for timings. Do not decompress gigabytes alongside them.
    import fcntl
    with open('/tmp/relion-opt-build-or-bench.lock', 'a') as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        for name, path, sha in archives:
            package = path.name.removesuffix('.tar.xz')
            run('tar', '-xf', path, '-C', stage, '--strip-components=1', f'--exclude={package}/LICENSE')
            with (stage/'licenses'/f'{name}.txt').open('wb') as f:
                run('tar', '-xOf', path, f'{package}/LICENSE', stdout=f)
        # The redistrib packages place the libraries in lib/, but this nvcc's
        # compiler-id/device-link recipe hardcodes the lib64/ lookup path.
        (stage/'lib64').symlink_to('lib', target_is_directory=True)
        (stage/'archives.sha256').write_text(''.join(f'{sha}  {path}\n' for _, path, sha in archives))
        run(stage/'bin/nvcc', '--version')
        targets = run(stage/'bin/nvcc', '--list-gpu-code', capture_output=True, text=True).stdout.split()
        if not {'sm_60', 'sm_61', 'sm_75'} <= set(targets):
            sys.exit(f'Toolkit cannot target the C1 matrix: {targets}')
        stage.rename(ROOT)
    print(f'CUDA_12_READY {ROOT}', flush=True)


if __name__ == '__main__':
    main()
