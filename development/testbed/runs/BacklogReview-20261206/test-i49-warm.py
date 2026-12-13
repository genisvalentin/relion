#!/usr/bin/env python3
"""Compile and link the I49 unit against the actual static RELION build."""
from pathlib import Path
import os
import shlex
import subprocess
import sys

src, build, out = (Path(s).resolve() for s in sys.argv[1:])
apps = build / 'src/apps'
flags = dict(row.split(' = ', 1) for row in (apps/'CMakeFiles/relion_lib.dir/flags.make').read_text().splitlines() if ' = ' in row)
link = shlex.split((apps/'CMakeFiles/refine_mpi.dir/link.txt').read_text())
obj = out.with_suffix('.o')
cf = [flag for key in ('CXX_DEFINES', 'CXX_INCLUDES', 'CXX_FLAGS') for flag in shlex.split(flags[key])]
subprocess.run([link[0], *cf, '-c', str(src/'tests/i49_retain.cpp'), '-o', str(obj)], check=True, cwd=apps)
idx, = [i for i, x in enumerate(link) if x.endswith('/refine_mpi.cpp.o')]
link[idx] = str(obj)
link[link.index('-o') + 1] = str(out)
subprocess.run(link, check=True, cwd=apps)
env = os.environ.copy()
env['LD_LIBRARY_PATH'] = '/opt/cuda/current/lib64:' + env.get('LD_LIBRARY_PATH', '')
subprocess.run([out], check=True, env=env)
