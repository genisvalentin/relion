#!/usr/bin/env python3
"""Build a CPU-only screen from the exact tagged selector, in a scratch tree."""
import shlex
import subprocess as sp
from pathlib import Path
import sys
from concurrent.futures import ThreadPoolExecutor

mode=sys.argv[2] if len(sys.argv)==3 else 'screen'
if mode not in ('screen','candidate','stock'): raise ValueError(mode)
S=Path('/opt/relion-opt-tools/testbed/src/wt')/('H5' if mode=='candidate' else 'Release11')
TAG='3701edccc2592562e76692584e1d1fb82933dc52'
H=Path(__file__).resolve().parent
B=Path(sys.argv[1]).resolve()
if mode == 'candidate':
    tree=sp.check_output(['git','write-tree'],cwd=S,text=True).strip()
    assert tree=='950d511d77eef436379eeb4153350229cabdea8e'
    sp.run(['git','diff','--quiet'],cwd=S,check=True)
else:
    assert sp.check_output(['git','rev-parse','HEAD'],cwd=S,text=True).strip()==TAG
    assert not sp.check_output(['git','status','--porcelain','--untracked-files=no'],cwd=S,text=True).strip()
B.mkdir()
code=(S/'src/healpix_sampling.cpp').read_text()
def change(old,new):
    global code
    if mode!='screen': return
    if code.count(old)!=1: raise ValueError(old)
    code=code.replace(old,new)
change('std::vector<bool> idir_flag(rot_angles.size(), false);','extern int h5_mode;\n\textern const std::vector<long>* h5_blocks;\n\tstd::vector<bool> idir_flag;\n\tif (h5_mode == 0) idir_flag.resize(rot_angles.size(), false);')
change('else if (is_3D)\n\t{\n\t\t//std::cerr','else if (is_3D)\n\t{\n\t\tif (h5_mode != 0) idir_flag.resize(rot_angles.size(), false);\n\t\t//std::cerr')
change('const bool bb1 = !bb1_off','const bool bb1 = h5_mode != 3 && !bb1_off')
change('for (long int idir = 0; idir < ndir; idir++)\n\t\t\t{\n\t\t\t\tif (cull && (idir % B) == 0)\n\t\t\t\t{\n\t\t\t\t\tconst long int b = idir / B;', '''size_t list_idx = 0;
        for (long int idir = 0; idir < ndir; idir++)
        {
            if (cull && (idir % B) == 0 && h5_mode == 2)
            {
                if (list_idx == h5_blocks->size()) break;
                idir = (*h5_blocks)[list_idx++];
            }
            else if (cull && (idir % B) == 0)
            {
                const long int b = idir / B;''')
if mode=='screen': (B/'healpix_sampling.cpp').write_text(code)
paths=[H/'selector.cpp',(B if mode=='screen' else S/'src')/'healpix_sampling.cpp',*[S/f'src/{p}.cpp' for p in ('euler','funcs','args','symmetries','matrix2d','filename','error','numerical_recipes','matrix1d','transformations','strings')],*sorted((S/'src/Healpix_2.15a').glob('*.cc'))]
args=shlex.split('-std=c++17 -O3 -march=x86-64-v3 -ffp-contract=off -DNDEBUG -ffunction-sections -fdata-sections -pthread')
flags=['-I'+str(S),*args]
if mode!='screen': flags.append('-DH5_REAL_SELECTOR')
def compile(p):
    out=B/(p.stem+'.o')
    sp.run(['g++',*flags,'-c',str(p),'-o',str(out)],check=True)
    return out
with ThreadPoolExecutor(max_workers=8) as pool:
    objects=list(pool.map(compile,paths))
sp.run(['g++','-Wl,--gc-sections','-pthread',*map(str,objects),'-o',str(B/'selector')],check=True)
if mode=='candidate': (B/'source.tree').write_text(tree+'\n')
else: (B/'source.sha').write_text(TAG+'\n')
sp.run(['sha256sum','selector',str(paths[1])],cwd=B,check=True)
