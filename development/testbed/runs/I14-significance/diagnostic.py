#!/usr/bin/env python3
"""Temporarily instrument the production converter and verify its published threshold."""
import collections
import math
import pathlib
import re
import sys

mode, filename, *args = sys.argv[1:]
p = pathlib.Path(filename)
if mode == 'inject':
    source = p.read_text()
    def replace(old, new):
        global source
        assert source.count(old) == 1, old
        source = source.replace(old, new)
    # Model an arbitrary nonzero stack value without reading an indeterminate float.
    # On GREEN the original bare declaration no longer exists and no poison is injected.
    decl = '\tXFLOAT my_significant_weight;'
    if decl in source:
        replace(decl, '\tXFLOAT my_significant_weight = std::numeric_limits<XFLOAT>::quiet_NaN();')
    cc = '((baseMLO->iter == 1 && baseMLO->do_firstiter_cc) || baseMLO->do_always_cc)'
    needle = '    op.significant_weight = (RFLOAT) my_significant_weight;'
    replace(needle, needle + r'''
    const auto i14_n = (sp.iclass_max - sp.iclass_min + 1) * sp.nr_dir * sp.nr_psi * sp.nr_trans;
    std::fprintf(stderr, "I14 pass=%u cc=%d coarse_n=%lu over=%d threshold=%.17g\n",
            exp_ipass, static_cast<int>(I14_CC), static_cast<unsigned long>(i14_n),
            static_cast<int>(baseMLO->adaptive_oversampling), static_cast<double>(op.significant_weight));
'''.replace('I14_CC', cc))
    p.write_text('#include <cstdio>\n' + source)
else:
    case, = args
    counts = collections.Counter()
    failed = False
    bad_shape = False
    for line in p.read_text().splitlines():
        m = re.fullmatch(r'I14 pass=(\d+) cc=(\d+) coarse_n=(\d+) over=(\d+) threshold=(\S+)', line)
        if not m:
            continue
        pas, cc, n, over = map(int, m.groups()[:4])
        threshold = float(m[5])
        counts[pas] += 1
        shape = (case == 'single' and n == 1) or (case != 'single' and n > 1)
        bad_shape |= not (shape and cc == (case == 'cc') and over == (0 if case == 'no-over' else 1))
        valid = True
        if cc:
            valid = valid and math.isclose(threshold, .999, abs_tol=1e-7)
        elif pas == 0:
            valid = valid and threshold == 0
        else:
            valid = valid and math.isfinite(threshold) and (threshold > 0 if over else threshold >= 0)
        if not valid:
            if not failed:
                print('FAIL', case, line)
            failed = True
    print(case, dict(counts))
    if bad_shape or counts != {0: 200, 1: 200}:
        sys.exit(2)
    sys.exit(int(failed))
