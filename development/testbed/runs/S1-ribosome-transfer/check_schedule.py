"""Compare complete two-pass RELION auto-refine schedules, not just the finest angle."""
import argparse
import json
from pathlib import Path
import re


def parse(text):
    if re.findall(r'^EXIT_CODE (\d+)$', text, re.M) != ['0']:
        raise ValueError('missing or nonzero refinement exit status')
    angles, rows = [], []
    for line in text.splitlines():
        m = re.match(r'\s*OrientationalSampling=\s*(\d+(?:\.\d+)?) NrOrientations=\s*(\d+)', line)
        if m:
            angles.append((float(m[1]), int(m[2])))
        m = re.match(r'\s*Expectation iteration (\d+)\b', line)
        if m:
            if int(m[1]) != len(rows) + 1 or len(angles) != 2:
                raise ValueError(f'incomplete or unexpected two-pass sampling at iteration {m[1]}')
            rows.append(angles)
            angles = []
    if not rows or angles:
        raise ValueError('incomplete sampling schedule')
    caps = list(map(int, re.findall(r'^\s*Post-CC global iteration (\d+): coarse maxsig \d+', text, re.M)))
    return rows, caps


def analyze(control, candidate):
    (a, ac), (b, bc) = (parse(Path(p).read_text()) for p in (control, candidate))
    pairs = [[i, x, y] for i, (x, y) in enumerate(zip(a, b), 1) if [j[0] for j in x] != [j[0] for j in y]]
    return dict(iterations=[len(a), len(b)], cap_iterations=[ac, bc],
                finest_degrees=[min(j[0] for row in x for j in row) for x in (a,b)],
                first_angle_difference=pairs[0][0] if pairs else None, angle_differences=pairs)


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('control')
    parser.add_argument('candidate')
    parser.add_argument('--require-s1', action='store_true')
    args = parser.parse_args()
    result = analyze(args.control, args.candidate)
    print(json.dumps(result, indent=2))
    if args.require_s1:
        a, b = result['finest_degrees']
        if not (result['cap_iterations'] == [[], []] and result['first_angle_difference'] is not None and b > a):
            raise SystemExit('Angular-only engagement not verified')
