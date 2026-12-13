#!/usr/bin/env python3
"""Verify the real BB7 device code in each C1 executable, not just arch labels."""
import re
import subprocess
import sys
from pathlib import Path

TOOL, BUILD, *ARCHS = sys.argv[1:]
BUILD = Path(BUILD)


def dump(binary, arg, sm, *options):
    return subprocess.run([TOOL, arg, '-arch', f'sm_{sm}', *options, binary],
                          check=True, capture_output=True, text=True).stdout


i_agg = re.compile(r'backproject3D_tiledILb[01]ELi\d+ELb([01])EE')
for name in ('relion_refine', 'relion_refine_mpi'):
    binary = BUILD/'bin'/name
    for sm in ARCHS:
        symbols = dump(binary, '--dump-elf-symbols', sm)
        kernels = {line.split()[-1] for line in symbols.splitlines()
                   if 'STO_ENTRY' in line and i_agg.search(line)}
        if len(kernels) != 4 or sum(i_agg.search(k)[1] == '1' for k in kernels) != 2:
            sys.exit(f'{name} sm_{sm}: expected 4 scalar/aggregation kernels, found {kernels}')
        sass = dump(binary, '--dump-sass', sm, '--function', ','.join(sorted(kernels)))
        covered = set()
        for chunk in re.split(r'Function\s*:\s*', sass)[1:]:
            symbol, _, body = chunk.partition('\n')
            if symbol.strip() not in kernels:
                continue
            symbol = symbol.strip()
            agg = i_agg.search(symbol)[1] == '1'
            match = len(re.findall(r'\bMATCH\.ANY\b', body))
            atom = len(re.findall(r'\b(?:ATOM|RED)\.', body))
            if not atom or bool(match) != (int(sm) >= 70 and agg):
                sys.exit(f'{name} sm_{sm} {symbol}: unexpected MATCH.ANY={match}, ATOM/RED={atom}')
            covered.add(symbol)
            print(f'{name} sm_{sm} {symbol}: MATCH.ANY={match} ATOM/RED={atom}')
        if covered != kernels:
            sys.exit(f'{name} sm_{sm}: missing kernel disassembly {kernels-covered}')
print('C1_BB7_CODEGEN_PASS')
