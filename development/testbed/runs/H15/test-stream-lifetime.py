#!/usr/bin/env python3
"""Link the H15 regression against the pinned RELION CUDA static build."""
from pathlib import Path
import os
import shlex
import subprocess
import sys

src, build, out = (Path(s).resolve() for s in sys.argv[1:])
apps = build / 'src/apps'
flags = dict(line.split(' = ', 1) for line in (apps/'CMakeFiles/relion_lib.dir/flags.make').read_text().splitlines() if ' = ' in line)
link = shlex.split((apps/'CMakeFiles/refine_mpi.dir/link.txt').read_text())
cf = [flag for key in ('CXX_DEFINES', 'CXX_INCLUDES', 'CXX_FLAGS') for flag in shlex.split(flags[key])]
obj = out.with_suffix('.o')
(out.parent).mkdir(parents=True, exist_ok=True)
subprocess.run([link[0], '-I', str(src), *cf, '-c', str(src/'tests/h15_stream_lifetime.cpp'), '-o', str(obj)], check=True, cwd=apps)
idx, = [i for i, flag in enumerate(link) if flag.endswith('/refine_mpi.cpp.o')]
link[idx:idx+1] = [str(obj), '-Wl,--wrap=cudaStreamDestroy,--wrap=cudaEventRecord_ptsz']
link[link.index('-o') + 1] = str(out)
subprocess.run(link, check=True, cwd=apps)
env = {k: v for k, v in os.environ.items() if not k.startswith('RELION_')}
env['LD_LIBRARY_PATH'] = '/opt/cuda/current/lib64:' + env.get('LD_LIBRARY_PATH', '')
sys.exit(subprocess.run([out], env=env).returncode)
