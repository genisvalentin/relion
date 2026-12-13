#!/usr/bin/env python3
"""Build a host probe against the production I07 capture binary's configured libs."""
from pathlib import Path
import shlex
import subprocess
import sys

build = Path(sys.argv[1]).resolve()
out = Path(sys.argv[2]).resolve()
expected = 'd654812dfb9a9f43f7960ba05618d850878d5e78'
if (build/'source.sha').read_text().strip() != expected or out.exists():
    raise SystemExit('wrong I07 build or existing probe output')
subprocess.run(['sha256sum', '-c', 'executables.sha256'], check=True, cwd=build)
apps = build/'src/apps'
refine = apps/'CMakeFiles/refine.dir'
flags = dict(row.split(' = ', 1) for row in (refine/'flags.make').read_text().splitlines() if ' = ' in row)
cf = [v for key in ('CXX_DEFINES', 'CXX_INCLUDES', 'CXX_FLAGS') for v in shlex.split(flags[key])]
link = shlex.split((refine/'link.txt').read_text())
source = Path(__file__).resolve().with_name('sample-orientations.cpp')
obj = str(out.with_suffix('.o'))
subprocess.run([link[0], *cf, '-c', str(source), '-o', obj], check=True, cwd=apps)
idx, = [i for i, x in enumerate(link) if x.endswith('/refine.cpp.o')]
link[idx] = obj
link[link.index('-o') + 1] = str(out)
subprocess.run(link, check=True, cwd=apps)
