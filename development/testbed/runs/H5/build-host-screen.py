#!/usr/bin/env python3
"""Reproducible host slice, no CUDA libraries or project build products."""
import concurrent.futures
import hashlib
import os
from pathlib import Path
import subprocess as sp
import sys

T = Path('/opt/relion-opt-tools/testbed')
S = T/'src/wt/Release11'
H = Path(__file__).resolve().parent
PIN = '3701edccc2592562e76692584e1d1fb82933dc52'
CXX = ['/usr/bin/g++', '-std=c++17', '-O3', '-DNDEBUG', '-march=x86-64-v3', '-ffp-contract=off',
       '-ffunction-sections', '-fdata-sections', '-pthread', '-I'+str(S)]
REL = 'src/healpix_sampling.cpp'


def replace(source, old, new):
    if source.count(old) != 1:
        raise ValueError(f'non-unique source anchor: {old}')
    return source.replace(old, new)


def variant_text(src, profile):
    src = replace(src, '\tstd::vector<bool> idir_flag(rot_angles.size(), false);', '')
    src = replace(src, '\tif (h2_done) {}\n\telse if (is_3D)\n\t{',
                  '\tif (h2_done) {}\n\telse if (is_3D)\n\t{\n\t\tstd::vector<bool> idir_flag(rot_angles.size(), false);')
    if not profile:
        return src
    src = '#include <chrono>\n#include <cstdint>\nthread_local uint64_t h5_scan_ns, h5_blocks, h5_kept, h5_fallback;\n'+src
    src = replace(src, '\t\tsumprior = 0.; best_idir = -999;', '''
        using Clock = std::chrono::steady_clock;
        auto traversal_start = cull ? Clock::now() : Clock::time_point{};
        auto traversal_ns = [&] { return std::chrono::duration_cast<std::chrono::nanoseconds>(Clock::now()-traversal_start).count(); };
        uint64_t blocks = 0, kept = 0, traversal = 0;
\t\tsumprior = 0.; best_idir = -999;''')
    src = replace(src, '\t\t\t\tif (!keep) { idir += B - 1; continue; }', '''                ++blocks;
\t\t\t\tif (!keep) { idir += B - 1; continue; }
                ++kept;
                traversal += traversal_ns();''')
    src = replace(src, '\t\t\t}\n\t\t};\n\t\tRFLOAT sumprior; long int best_idir;', '''
            if (cull && (idir % B == B-1 || idir == ndir-1)) traversal_start = Clock::now();
\t\t\t}
        if (cull) { h5_scan_ns += traversal + traversal_ns(); h5_blocks += blocks; h5_kept += kept; }
\t\t};
\t\tRFLOAT sumprior; long int best_idir;''')
    src = replace(src, '\t\t\tscan(false, pointer_dir_nonzeroprior, directions_prior, sumprior, best_idir);   // exact best_idir',
                  '\t\t{ ++h5_fallback; scan(false, pointer_dir_nonzeroprior, directions_prior, sumprior, best_idir); }')
    return src


def main():
    out = H/sys.argv[1]
    out.mkdir(exist_ok=False)
    assert sp.check_output(['git','rev-parse','HEAD'], cwd=S,text=True).strip() == PIN
    assert not sp.check_output(['git','status','--porcelain'],cwd=S)
    original = sp.check_output(['git','show',f'{PIN}:{REL}'],cwd=S,text=True)
    for mode in ('lazy','profile'):
        (out/f'{mode}.cpp').write_text(variant_text(original, mode=='profile'))
    units = [REL, 'src/Healpix_2.15a/healpix_base.cc', 'src/Healpix_2.15a/cxxutils.cc',
             'src/euler.cpp', 'src/error.cpp', 'src/funcs.cpp', 'src/strings.cpp', 'src/filename.cpp',
             'src/symmetries.cpp', 'src/matrix1d.cpp', 'src/helix.cpp', 'src/transformations.cpp', 'src/numerical_recipes.cpp']
    shared = [(S/p, out/(Path(p).stem+'.o'),[]) for p in units]
    extra = [(out/f'{m}.cpp',out/f'{m}.o',[]) for m in ('lazy','profile')] + [
        (H/'host-screen.cpp',out/f'{m}-main.o', ['-DH5_PROFILE'] if m=='profile' else []) for m in ('stock','profile')]
    def compile_one(job):
        src, obj, flags = job
        sp.run(CXX+flags+['-c',str(src),'-o',str(obj)],check=True)
    with concurrent.futures.ThreadPoolExecutor(6) as pool:
        list(pool.map(compile_one, shared+extra))
    for name, sampling in [('stock','healpix_sampling'),('lazy','lazy'),('profile','profile')]:
        objs = [obj for _,obj,_ in shared[1:]]+[out/f'{sampling}.o',out/('profile-main.o' if name=='profile' else 'stock-main.o')]
        sp.run(CXX+['-Wl,--gc-sections','-o',str(out/name),*map(str,objs)],check=True)
    (out/'source.sha').write_text(PIN+'\n')
    with (out/'sha256').open('w') as f:
        for p in [Path(__file__),H/'host-screen.cpp',*(out/n for n in ('stock','lazy','profile','lazy.cpp','profile.cpp'))]:
            with p.open('rb') as inp:
                f.write(f'{hashlib.file_digest(inp,"sha256").hexdigest()}  {os.path.relpath(p,out)}\n')

if __name__ == '__main__':
    main()
