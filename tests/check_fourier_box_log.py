#!/usr/bin/env python3
"""Check I60 refinement stdout against known scoring windows or model STARs."""
import argparse
import math
from pathlib import Path
import re

RECORD = re.compile(r'^ FourierBoxSize: iteration=(\d+) optics_group=(\d+) coarse=(\d+) fine=(\d+|n/a) Fourier_pixels$', re.M)
ITERATION = re.compile(r'^ Expectation iteration (\d+)\b', re.M)
CURRENT = re.compile(r'^_rlnCurrentImageSize\s+(\d+)\s*$', re.M)
ORDER = re.compile(r'^_rlnHealpixOrder\s+(\d+)\s*$', re.M)


def check(log, expected):
    text = log.read_text(errors='replace')
    observed = [(int(i), int(g), int(c), int(f) if f != 'n/a' else None)
                 for i,g,c,f in RECORD.findall(text)]
    assert observed, 'missing FourierBoxSize records'
    assert observed == expected, (observed, expected)
    assert list(dict.fromkeys(i for i, *_ in observed)) == list(map(int, ITERATION.findall(text)))


def l3(log):
    # The model STAR gives the model (not optics) box. In FIX-BG-L3 the
    # particle STAR has slightly larger pixels than the 1.244-A reference.
    run = log.parent/'run'
    remap = 1.244531 / 1.244
    def box(path):
        vals = set(CURRENT.findall(path.read_text()))
        assert len(vals) == 1, (path, vals)
        return int(vals.pop())
    text = log.read_text(errors='replace')
    iters = list(map(int, ITERATION.findall(text)))
    assert 'EXIT_CODE 0' in text and iters == list(range(1,22)), iters
    expect = []
    for i in iters:
        model = run/('run_model.star' if i==iters[-1] else f'run_it{i:03d}_half1_model.star')
        fine = min(256, 2*math.ceil(0.5*remap*box(model)))
        if i==iters[-1]:
            assert fine == 256, fine
        # RELION sizes the Fourier window before changing the angular grid
        # for this update. Read the order from the preceding checkpoint.
        prev = run/f'run_it{i-1:03d}_sampling.star'
        order = int(ORDER.search(prev.read_text())[1])
        coarse_cap = 2 * math.ceil(256*1.244531*1.2 / (math.pi*200/(6*2**order)))
        expect.append((i, 1, min(coarse_cap, fine), fine))
    return expect


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('log', type=Path)
    parser.add_argument('values', nargs='+', help='iteration:group:coarse:fine (fine may be n/a)')
    args = parser.parse_args()
    def row(s):
        i,g,c,f = s.split(':')
        return int(i), int(g), int(c), None if f=='n/a' else int(f)
    expected = [row(s) for s in args.values] if args.values != ['L3'] else l3(args.log)
    check(args.log, expected)
    print(f'FOURIER_BOX_LOG_PASS records={len(expected)} {args.log}')


if __name__ == '__main__':
    main()
