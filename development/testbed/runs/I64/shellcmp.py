#!/usr/bin/env python3
"""Shell-resolved comparison of per-body half maps between replay runs of the same point.

usage: shellcmp.py REF_DIR OTHER_DIR [OTHER_DIR ...] [--maps PATTERN] [--json OUT]
For every map matching PATTERN (default run_it001_half*_body*_unfil.mrc) in REF_DIR: Fourier transform both maps and
report, per group of shells, the relative squared difference sum|A-B|^2 / sum|A|^2 and the FSC between A and B.
Groups: radii 0-9, 10-29, 30-59, 60-89, 90-119, 120-143 (box 288, Fourier pixels). Use it to see whether two
back-projection kernels differ like a same-kernel repeat or systematically at some radius.
"""
import json, sys
from pathlib import Path
import numpy as np

sys.path.insert(0, '/opt/relion-opt-tools/testbed/tools')
from mrc_np import read_mrc  # noqa: E402

GROUPS = [(0, 10), (10, 30), (30, 60), (60, 90), (90, 120), (120, 144)]


def shells(shape):
    n = shape[0]
    k = np.fft.fftfreq(n) * n
    kr = np.fft.rfftfreq(n) * n
    r = np.sqrt(k[:, None, None] ** 2 + k[None, :, None] ** 2 + kr[None, None, :] ** 2)
    return np.rint(r).astype(np.int32)


def main():
    args = sys.argv[1:]
    out, pat = None, 'run_it001_half*_body*_unfil.mrc'
    for flag in ('--json', '--maps'):
        if flag in args:
            i = args.index(flag)
            if flag == '--json':
                out = Path(args[i + 1])
            else:
                pat = args[i + 1]
            del args[i:i + 2]
    ref, others = Path(args[0]), [Path(a) for a in args[1:]]
    names = sorted(p.name for p in ref.glob(pat))
    assert names, f'no maps matching {pat} in {ref}'
    R = None
    res = {}
    hdr = ' | '.join(f'{a}-{b - 1}' for a, b in GROUPS)
    print(f'rel sq diff per shell group (radius in Fourier px) and FSC; ref {ref}')
    for n in names:
        A = np.fft.rfftn(read_mrc(str(ref / n))[0].astype(np.float64))
        if R is None:
            R = shells(read_mrc(str(ref / n))[0].shape)
        res[n] = {}
        for o in others:
            B = np.fft.rfftn(read_mrc(str(o / n))[0].astype(np.float64))
            rows = []
            for a, b in GROUPS:
                m = (R >= a) & (R < b)
                d = np.sum(np.abs(A[m] - B[m]) ** 2) / np.sum(np.abs(A[m]) ** 2)
                fsc = np.real(np.sum(A[m] * np.conj(B[m]))) / np.sqrt(np.sum(np.abs(A[m]) ** 2) * np.sum(np.abs(B[m]) ** 2))
                rows.append(dict(shells=f'{a}-{b - 1}', rel_sq_diff=float(d), fsc=float(fsc)))
            res[n][o.name] = rows
            print(f'{n:36s} {o.name:12s} ' + '  '.join(f"{x['rel_sq_diff']:.1e}" for x in rows) + '   fsc_min '
                  f"{min(x['fsc'] for x in rows):.6f}")
    print('groups:', hdr)
    if out:
        out.write_text(json.dumps(dict(ref=str(ref), others=[str(o) for o in others], groups=GROUPS, maps=res), indent=2) + '\n')


if __name__ == '__main__':
    main()
