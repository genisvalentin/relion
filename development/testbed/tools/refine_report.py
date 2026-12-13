#!/usr/bin/env python3
"""refine_report.py - per-iteration tables, run comparisons and FSC overlays for RELION auto-refine runs.

Dependencies: Python 3 stdlib + numpy. Plots are written as standalone SVG (render in Obsidian, browsers, GitHub).

A RUN argument is a run directory: either the harness layout (DIR/run/run_it*_*.star, DIR/run.log, DIR/runmon.csv,
DIR/run/pp/postprocess.star) or a bare RELION output directory (DIR/run_it*_*.star). Optionally prefix a label:
'FL=/path/to/FL'. Fork runs made by d4p3_fork.sh hold the origin's early iterations as symlinks; those rows are
marked 'prefix:<origin>' and their wall comes from the origin's own file times. The checkpoint the fork continued from
is the first regular file after the symlinks (RELION --continue rewrites it at start-up) and is marked 'ckpt'.

Subcommands
-----------
table RUN [--md OUT.md] [--json OUT.json] [--log-kv TAG ...]
    One row per iteration (it000 .. last itNNN, then 'final' if the joined iteration finished):
      iter, src, res_A (half1 rlnCurrentResolution), img (rlnCurrentImageSize), hp (HEALPix order from
      itNNN_sampling.star), ang_deg (finest angular step 360/(6*2^(hp+A))), local (orientational prior on),
      off_range/off_step (A), d_ang/d_off (rlnChangesOptimal*), ng_res/ng_hid (no-gain counters), acc_rot,
      pmax, wall_s (time from the previous iteration's optimiser.star to this one), cum_s (cumulative over the
      run's own updates), ac (AC power during the update, from runmon.csv), sm_mhz (median GPU clock).
    --log-kv TAG adds the key=value fields of log lines ' TAG iter=<n> ...' (e.g. D4L, D4M2) as columns.
    Extra optimiser labels present in any iteration are added automatically: rlnD4LadderStage -> 'stage'.

fsc CURVE [CURVE ...] --svg OUT.svg [--md OUT.md] [--title T] [--diff] [--xmax INV_A]
    CURVE = [label=]RUN[@spec]; spec:
      final (default)  post-processed corrected FSC (run/pp/postprocess.star); falls back to the gold-standard
                       FSC of run_model.star / run_half1_model.star when there is no postprocess.star
      final:corrected | final:masked | final:unmasked | final:phase   other postprocess.star curves
      gold             gold-standard FSC of the final joined model (run_model.star or run_half1_model.star)
      itN              gold-standard FSC of iteration N (run_itNNN_half1_model.star)
      all              one curve per iteration (it001..last), for watching one run's FSC evolve
    Prints (and with --md writes) the 0.143 and 0.5 crossings (linear interpolation in 1/A between the last shell
    above and the first shell below the threshold) and their difference to the first curve. --diff adds a lower
    panel with FSC(curve) - FSC(first curve), on the first curve's shells.

compare RUN [RUN ...] [--md OUT.md] [--json OUT.json] [--from-iter K]
    One row per run: own updates, last iteration, HEALPix schedule (one digit per iteration it001..last),
    wall of the run's own updates (from its first own update to the last itNNN, plus the final joined iteration),
    wall from iteration K (--from-iter, e.g. the common fork point; uses each run's own or origin file times),
    rlnFinalResolution and B-factor (postprocess.star), the corrected-FSC 0.143/0.5 crossings and their change
    vs the first run, and AC/clock status from runmon.csv.
    Pass/fail gates are NOT recomputed here: use the campaign's gates.py / d4p3_fork.sh scoring for those.

Examples
--------
  refine_report.py table runs/D4/fl/bg/FL --md /tmp/fl_table.md
  refine_report.py fsc N2=runs/D4/fl/bg/N2 FL=runs/D4/fl/bg/FL --svg /tmp/bg_fsc.svg --diff
  refine_report.py fsc runs/D4/fl/bg/FL@it5 runs/D4/fl/bg/FL@it10 runs/D4/fl/bg/FL@gold --svg /tmp/evo.svg
  refine_report.py compare runs/D4/fl/bg/N2 runs/D4/fl/bg/FL runs/D4/fl/bg/FL-2 --from-iter 10 --md /tmp/cmp.md
"""
import argparse
import glob
import json
import math
import os
import re
import statistics
import sys

import numpy as np

# ----------------------------------------------------------------------------------------------------------------
# STAR parsing
# ----------------------------------------------------------------------------------------------------------------


def read_star(fn):
    """Return {block: {'kv': {label: str}, 'cols': [labels], 'rows': [[str]]}} (labels without the leading '_')."""
    blocks, cur, inloop = {}, None, False
    with open(fn) as f:
        for line in f:
            s = line.strip()
            if not s or s.startswith('#'):
                if inloop and cur is not None and cur['rows'] and not s:
                    inloop = False
                continue
            if s.startswith('data_'):
                cur = {'kv': {}, 'cols': [], 'rows': []}
                blocks[s[5:]] = cur
                inloop = False
                continue
            if cur is None:
                continue
            if s == 'loop_':
                inloop = True
                continue
            if s.startswith('_'):
                parts = s.split()
                if inloop and (len(parts) == 1 or parts[1].startswith('#')):
                    cur['cols'].append(parts[0][1:])
                else:
                    inloop = False
                    cur['kv'][parts[0][1:]] = parts[1] if len(parts) > 1 else ''
                continue
            if inloop:
                cur['rows'].append(s.split())
    return blocks


def kv(blocks, block, label, conv=float, default=None):
    try:
        return conv(blocks[block]['kv'][label])
    except (KeyError, ValueError):
        return default


def column(blocks, block, label, conv=float):
    b = blocks.get(block)
    if not b or label not in b['cols']:
        return None
    i = b['cols'].index(label)
    return np.array([conv(r[i]) for r in b['rows']])


# ----------------------------------------------------------------------------------------------------------------
# Run layout
# ----------------------------------------------------------------------------------------------------------------


def split_label(arg):
    if '=' in arg and not os.path.exists(arg):
        lab, path = arg.split('=', 1)
        return lab, path
    return None, arg


class Run:
    def __init__(self, arg):
        lab, path = split_label(arg)
        self.dir = os.path.abspath(path.rstrip('/'))
        self.rundir = os.path.join(self.dir, 'run') if os.path.isdir(os.path.join(self.dir, 'run')) else self.dir
        self.label = lab or os.path.relpath(self.dir, os.path.dirname(os.path.dirname(self.dir)))
        self.its = sorted(int(m.group(1)) for p in glob.glob(os.path.join(self.rundir, 'run_it*_optimiser.star'))
                          for m in [re.search(r'run_it(\d+)_optimiser\.star$', p)] if m)
        if not self.its:
            raise SystemExit(f'{self.dir}: no run_itNNN_optimiser.star found')
        self.log = next((p for p in (os.path.join(self.dir, 'run.log'), os.path.join(self.rundir, 'run.log'))
                         if os.path.exists(p)), None)
        self.runmon = self._read_runmon()
        # Fork layout: symlinked prefix, then the checkpoint (first regular file), then own updates.
        self.origin = {}
        for i in self.its:
            p = self.f(i, 'optimiser.star')
            if os.path.islink(p):
                self.origin[i] = os.path.dirname(os.path.realpath(p))
        regular = [i for i in self.its if i not in self.origin]
        self.ckpt = regular[0] if self.origin and regular else None
        self.own = [i for i in regular if i != self.ckpt] if self.ckpt is not None else [i for i in regular if i > 0]

    def f(self, it, suffix):
        return os.path.join(self.rundir, f'run_it{it:03d}_{suffix}')

    def mtime(self, it):
        return os.stat(self.f(it, 'optimiser.star')).st_mtime  # follows symlinks: origin's time for prefix rows

    def final_time(self):
        for n in ('run_model.star', 'run_half1_model.star', 'run_optimiser.star'):
            p = os.path.join(self.rundir, n)
            if os.path.exists(p) and os.path.getmtime(p) >= self.mtime(self.its[-1]):
                return os.path.getmtime(p)
        return None

    def src(self, it):
        if it in self.origin:
            o = self.origin[it]
            o = o[:-4] if o.endswith('/run') else o
            return 'prefix:' + os.path.basename(o)
        if it == self.ckpt:
            return 'ckpt'
        return 'own' if it > 0 else 'init'

    def _read_runmon(self):
        p = os.path.join(self.dir, 'runmon.csv')
        if not os.path.exists(p):
            return None
        rows = []
        with open(p) as fh:
            hdr = fh.readline().strip().split(',')
            for line in fh:
                v = line.strip().split(',')
                if len(v) >= len(hdr) - 1:
                    rows.append(dict(zip(hdr, v)))
        return rows

    def runmon_window(self, t0, t1):
        """(ac, median sm_mhz) for samples in [t0, t1]; ac = 'yes' / 'NO' / '?' (column absent: pre-dbd45fca)."""
        if not self.runmon or t0 is None or t1 is None:
            return '', ''
        w = [r for r in self.runmon if t0 <= float(r['epoch']) <= t1 + 1]
        if not w:
            return '', ''
        if 'ac_online' in w[0]:
            ac = 'yes' if all(r.get('ac_online') == '1' for r in w) else 'NO'
        else:
            ac = '?'
        sm = [float(r['sm_mhz']) for r in w if r.get('sm_mhz', '').replace('.', '', 1).isdigit()]
        return ac, (f'{statistics.median(sm):.0f}' if sm else '')

    def start_time(self):
        """Launch time: first runmon sample if available, else None."""
        if self.runmon:
            return float(self.runmon[0]['epoch'])
        return None


# ----------------------------------------------------------------------------------------------------------------
# Log parsing
# ----------------------------------------------------------------------------------------------------------------


def log_kv(run, tags):
    """{iter: {tag.key: value}} from log lines ' TAG iter=<n> key=value ...'."""
    out = {}
    if not run.log or not tags:
        return out
    pat = re.compile(r'^\s*(' + '|'.join(re.escape(t) for t in tags) + r')\s+iter=(\d+)\s*(.*)$')
    with open(run.log, errors='replace') as fh:
        for line in fh:
            m = pat.match(line)
            if not m:
                continue
            d = out.setdefault(int(m.group(2)), {})
            for k, v in re.findall(r'(\w+)=(\S+)', m.group(3)):
                d[f'{m.group(1)}.{k}'] = v
    return out


# ----------------------------------------------------------------------------------------------------------------
# table
# ----------------------------------------------------------------------------------------------------------------


def fmt(v, nd=3):
    if v is None or v == '':
        return ''
    if isinstance(v, float):
        if math.isnan(v):
            return ''
        return f'{v:.{nd}f}'
    return str(v)


def iteration_rows(run, tags=()):
    rows = []
    extra = log_kv(run, tags)
    cum = 0.0
    prev_t = None
    for it in run.its:
        opt = read_star(run.f(it, 'optimiser.star'))
        smp = read_star(run.f(it, 'sampling.star')) if os.path.exists(run.f(it, 'sampling.star')) else {}
        mfn = run.f(it, 'half1_model.star')
        if not os.path.exists(mfn):
            mfn = run.f(it, 'model.star')
        mod = read_star(mfn) if os.path.exists(mfn) else {}
        A = kv(opt, 'optimiser_general', 'rlnAdaptiveOversampleOrder', int, 1)
        hp = kv(smp, 'sampling_general', 'rlnHealpixOrder', int)
        t = run.mtime(it)
        wall = None
        if prev_t is not None and run.src(it) == 'own':
            wall = t - prev_t
        elif prev_t is not None and it in run.origin and run.origin.get(it - 1) == run.origin[it]:
            wall = t - prev_t  # prefix row: both times from the same origin run
        if run.src(it) == 'own' and wall is not None:
            cum += wall
        ac, sm = run.runmon_window(prev_t, t) if run.src(it) == 'own' else ('', '')
        r = {
            'iter': it,
            'src': run.src(it),
            'res_A': kv(mod, 'model_general', 'rlnCurrentResolution'),
            'img': kv(mod, 'model_general', 'rlnCurrentImageSize', int),
            'hp': hp,
            'ang_deg': (360.0 / (6 * 2 ** (hp + A))) if hp is not None else None,
            'local': {None: '', 0: 'no'}.get(kv(mod, 'model_general', 'rlnOrientationalPriorMode', int), 'yes'),
            'off_range': kv(smp, 'sampling_general', 'rlnOffsetRange'),
            'off_step': kv(smp, 'sampling_general', 'rlnOffsetStep'),
            'd_ang': kv(opt, 'optimiser_general', 'rlnChangesOptimalOrientations'),
            'd_off': kv(opt, 'optimiser_general', 'rlnChangesOptimalOffsets'),
            'ng_res': kv(opt, 'optimiser_general', 'rlnNumberOfIterWithoutResolutionGain', int),
            'ng_hid': kv(opt, 'optimiser_general', 'rlnNumberOfIterWithoutChangingAssignments', int),
            'acc_rot': kv(opt, 'optimiser_general', 'rlnOverallAccuracyRotations'),
            'pmax': kv(mod, 'model_general', 'rlnAveragePmax'),
            'wall_s': wall,
            'cum_s': cum if run.src(it) == 'own' else None,
            'ac': ac,
            'sm_mhz': sm,
        }
        st = kv(opt, 'optimiser_general', 'rlnD4LadderStage', int)
        if st is not None:
            r['stage'] = st
            # D4 ladder: global stage S searches A+S-2 levels finer than the fixed coarse order (S2 = native)
            if hp is not None and r['local'] == 'no' and st > 2:
                r['ang_deg'] = 360.0 / (6 * 2 ** (hp + A + st - 2))
        for k, v in extra.get(it, {}).items():
            r[k] = v
        rows.append(r)
        prev_t = t
    ft = run.final_time()
    if ft is not None:
        mod = {}
        for n in ('run_model.star', 'run_half1_model.star'):
            p = os.path.join(run.rundir, n)
            if os.path.exists(p):
                mod = read_star(p)
                break
        wall = ft - prev_t
        cum += wall
        ac, sm = run.runmon_window(prev_t, ft)
        rows.append({'iter': 'final', 'src': 'own (joined)', 'res_A': kv(mod, 'model_general', 'rlnCurrentResolution'),
                     'img': kv(mod, 'model_general', 'rlnCurrentImageSize', int), 'pmax': kv(mod, 'model_general', 'rlnAveragePmax'),
                     'wall_s': wall, 'cum_s': cum, 'ac': ac, 'sm_mhz': sm})
    return rows


COL_ORDER = ['iter', 'src', 'stage', 'res_A', 'img', 'hp', 'ang_deg', 'local', 'off_range', 'off_step', 'd_ang', 'd_off',
             'ng_res', 'ng_hid', 'acc_rot', 'pmax', 'wall_s', 'cum_s', 'ac', 'sm_mhz']
DIGITS = {'res_A': 3, 'ang_deg': 4, 'off_range': 3, 'off_step': 3, 'd_ang': 3, 'd_off': 3, 'acc_rot': 3, 'pmax': 4,
          'wall_s': 1, 'cum_s': 1}


def md_table(rows, cols):
    out = ['| ' + ' | '.join(cols) + ' |', '|' + '---|' * len(cols)]
    for r in rows:
        out.append('| ' + ' | '.join(fmt(r.get(c), DIGITS.get(c, 3)) for c in cols) + ' |')
    return '\n'.join(out)


def cmd_table(a):
    run = Run(a.run)
    rows = iteration_rows(run, a.log_kv or [])
    present = set().union(*[r.keys() for r in rows])
    cols = [c for c in COL_ORDER if c in present and any(r.get(c) not in (None, '') for r in rows)]
    cols += sorted(c for c in present if c not in COL_ORDER)
    own = [r for r in rows if r['src'].startswith('own')]
    head = [f'# Per-iteration table: {run.label}', '',
            f'- run dir: `{run.dir}`',
            f'- iterations: it{run.its[0]:03d}..it{run.its[-1]:03d}; own updates: {len(run.own)}'
            + (f'; forked from checkpoint it{run.ckpt:03d}' if run.ckpt is not None else ''),
            f'- wall of own updates (incl. final joined iteration): {sum(r["wall_s"] or 0 for r in own):.1f} s'
            + ('' if run.ckpt is None else ' (from the checkpoint rewrite; excludes the fork start-up'
                + (f' of {run.mtime(run.ckpt) - run.start_time():.1f} s' if run.start_time() else '') + ')'),
            '- res_A = half1 rlnCurrentResolution; hp = HEALPix order (itNNN_sampling.star); ang_deg = finest angular step;'
            ' wall_s = optimiser.star time minus the previous one (prefix rows: origin run\'s times)', '']
    if run.runmon is None:
        head.append('- no runmon.csv: AC/clock status unknown')
    elif 'ac_online' not in run.runmon[0]:
        head.append('- runmon.csv predates the ac_online column (ac = ?): check power_w/sm_mhz')
    text = '\n'.join(head) + '\n\n' + md_table(rows, cols) + '\n'
    print(text)
    if a.md:
        open(a.md, 'w').write(text)
    if a.json:
        json.dump(rows, open(a.json, 'w'), indent=1, default=str)


# ----------------------------------------------------------------------------------------------------------------
# FSC curves
# ----------------------------------------------------------------------------------------------------------------

PP_COLS = {'corrected': 'rlnFourierShellCorrelationCorrected', 'masked': 'rlnFourierShellCorrelationMaskedMaps',
           'unmasked': 'rlnFourierShellCorrelationUnmaskedMaps',
           'phase': 'rlnCorrectedFourierShellCorrelationPhaseRandomizedMaskedMaps'}


def gold_curve(fn):
    b = read_star(fn)
    s = column(b, 'model_class_1', 'rlnResolution')
    f = column(b, 'model_class_1', 'rlnGoldStandardFsc')
    if s is None or f is None:
        raise SystemExit(f'{fn}: no gold-standard FSC in data_model_class_1')
    return s, f


def load_curves(spec_arg):
    lab, rest = split_label(spec_arg)
    path, spec = (rest.rsplit('@', 1) if '@' in rest and not os.path.exists(rest) else (rest, 'final'))
    kind = spec.split(':', 1)[1] if spec.startswith('final:') else ('corrected' if spec == 'final' else None)
    rundir = os.path.join(path, 'run') if os.path.isdir(os.path.join(path, 'run')) else path
    pp = os.path.join(rundir, 'pp', 'postprocess.star')
    if kind and os.path.exists(pp):
        b = read_star(pp)
        s = column(b, 'fsc', 'rlnResolution')
        f = column(b, 'fsc', PP_COLS[kind])
        if f is None:
            raise SystemExit(f'{pp}: no {PP_COLS[kind]}')
        path = os.path.abspath(path)
        base = lab or os.path.relpath(path, os.path.dirname(os.path.dirname(path)))
        return [(base if kind == 'corrected' else f'{base} {kind}', s, f, f'pp:{kind}')]
    run = Run(path)
    base = lab or run.label
    out = []
    if spec == 'all':
        for it in run.its:
            fn = run.f(it, 'half1_model.star')
            if it > 0 and os.path.exists(fn):
                s, f = gold_curve(fn)
                out.append((f'{base} it{it}', s, f, 'gold'))
        return out
    m = re.fullmatch(r'it(\d+)', spec)
    if m:
        it = int(m.group(1))
        fn = run.f(it, 'half1_model.star')
        if not os.path.exists(fn):
            raise SystemExit(f'{fn} not found')
        s, f = gold_curve(fn)
        return [(lab or f'{base} it{it}', s, f, 'gold')]

    if spec in ('final', 'gold'):
        for n in ('run_model.star', 'run_half1_model.star'):
            p = os.path.join(run.rundir, n)
            if os.path.exists(p):
                s, f = gold_curve(p)
                return [(base if spec == 'gold' else f'{base} (gold)', s, f, 'gold-final')]
    raise SystemExit(f'{spec_arg}: cannot resolve curve spec {spec!r}')


def crossing(s, f, thr):
    """Resolution (A) where FSC first drops below thr (skipping shell 0), linear in 1/A; None if it never does."""
    for i in range(1, len(f)):
        if f[i] < thr:
            if i == 1 or f[i - 1] == f[i]:
                x = s[i]
            else:
                x = s[i - 1] + (thr - f[i - 1]) * (s[i] - s[i - 1]) / (f[i] - f[i - 1])
            return 1.0 / x if x > 0 else None
    return None


PALETTE = ['#1f77b4', '#d62728', '#2ca02c', '#ff7f0e', '#9467bd', '#8c564b', '#e377c2', '#17becf', '#7f7f7f', '#bcbd22']


def esc(t):
    return str(t).replace('&', '&amp;').replace('<', '&lt;').replace('>', '&gt;')


def svg_plot(curves, out, title='', diff=False, xmax=None):
    W, H1 = 900, 520
    H2 = 220 if diff else 0
    L, R, T, B = 70, 260, 50, 50
    H = H1 + H2 + (30 if diff else 0)
    pw, ph = W - L - R, H1 - T - B
    smax = xmax or max(float(s[-1]) for _, s, _, _ in curves)
    ymin, ymax = -0.05, 1.02
    X = lambda s: L + pw * s / smax
    Y = lambda y: T + ph * (ymax - y) / (ymax - ymin)
    o = [f'<svg xmlns="http://www.w3.org/2000/svg" width="{W}" height="{H}" viewBox="0 0 {W} {H}" '
         'font-family="Helvetica,Arial,sans-serif" font-size="12">',
         f'<rect width="{W}" height="{H}" fill="white"/>',
         f'<text x="{L}" y="22" font-size="15" font-weight="bold">{esc(title)}</text>']
    # grid and axes
    for y in (0, 0.2, 0.4, 0.6, 0.8, 1.0):
        o.append(f'<line x1="{L}" x2="{L + pw}" y1="{Y(y):.1f}" y2="{Y(y):.1f}" stroke="#eee"/>')
        o.append(f'<text x="{L - 8}" y="{Y(y) + 4:.1f}" text-anchor="end">{y:.1f}</text>')
    for thr, lab in ((0.143, '0.143'), (0.5, '0.5')):
        o.append(f'<line x1="{L}" x2="{L + pw}" y1="{Y(thr):.1f}" y2="{Y(thr):.1f}" stroke="#999" stroke-dasharray="5,4"/>')
        o.append(f'<text x="{L + pw - 4}" y="{Y(thr) - 4:.1f}" text-anchor="end" fill="#777">{lab}</text>')
    nt = 8
    for k in range(nt + 1):
        s = smax * k / nt
        o.append(f'<line x1="{X(s):.1f}" x2="{X(s):.1f}" y1="{T}" y2="{T + ph}" stroke="#f3f3f3"/>')
        o.append(f'<text x="{X(s):.1f}" y="{T + ph + 16}" text-anchor="middle">{s:.3f}</text>')
        if s > 0:
            o.append(f'<text x="{X(s):.1f}" y="{T - 6}" text-anchor="middle" fill="#555">{1 / s:.2f}</text>')
    o.append(f'<rect x="{L}" y="{T}" width="{pw}" height="{ph}" fill="none" stroke="#333"/>')
    o.append(f'<text x="{L + pw / 2}" y="{T + ph + 36}" text-anchor="middle">spatial frequency (1/Å)  ·  top axis: resolution (Å)</text>')
    o.append(f'<text x="18" y="{T + ph / 2}" text-anchor="middle" transform="rotate(-90 18 {T + ph / 2})">FSC</text>')
    # curves
    for k, (lab, s, f, kind) in enumerate(curves):
        c = PALETTE[k % len(PALETTE)]
        dash = '' if k < len(PALETTE) else ' stroke-dasharray="6,3"'
        pts = ' '.join(f'{X(x):.1f},{Y(max(ymin, min(ymax, y))):.1f}' for x, y in zip(s, f) if x <= smax)
        o.append(f'<polyline points="{pts}" fill="none" stroke="{c}" stroke-width="1.6"{dash}/>')
        r1, r2 = crossing(s, f, 0.143), crossing(s, f, 0.5)
        ly = T + 8 + 34 * k
        o.append(f'<line x1="{L + pw + 14}" x2="{L + pw + 40}" y1="{ly}" y2="{ly}" stroke="{c}" stroke-width="2.5"{dash}/>')
        o.append(f'<text x="{L + pw + 46}" y="{ly + 4}">{esc(lab)}</text>')
        o.append(f'<text x="{L + pw + 46}" y="{ly + 19}" fill="#555" font-size="11">0.143: {fmt(r1)} Å · 0.5: {fmt(r2)} Å</text>')
    if diff:
        T2 = H1 + 30
        ph2 = H2 - 40
        s0, f0 = curves[0][1], curves[0][2]
        ds = [np.interp(s0, s, f) - f0 for _, s, f, _ in curves[1:]]
        dm = max([0.02] + [float(np.max(np.abs(d[s0 <= smax]))) for d in ds])
        Y2 = lambda y: T2 + ph2 * (dm - y) / (2 * dm)
        o.append(f'<rect x="{L}" y="{T2}" width="{pw}" height="{ph2}" fill="none" stroke="#333"/>')
        o.append(f'<line x1="{L}" x2="{L + pw}" y1="{Y2(0):.1f}" y2="{Y2(0):.1f}" stroke="#999"/>')
        for y in (-dm, dm):
            o.append(f'<text x="{L - 8}" y="{Y2(y) + 4:.1f}" text-anchor="end">{y:+.3f}</text>')
        o.append(f'<text x="18" y="{T2 + ph2 / 2}" text-anchor="middle" transform="rotate(-90 18 {T2 + ph2 / 2})">ΔFSC vs {esc(curves[0][0])}</text>')
        for k, d in enumerate(ds, start=1):
            c = PALETTE[k % len(PALETTE)]
            pts = ' '.join(f'{X(x):.1f},{Y2(y):.1f}' for x, y in zip(s0, d) if x <= smax)
            o.append(f'<polyline points="{pts}" fill="none" stroke="{c}" stroke-width="1.3"/>')
    o.append('</svg>')
    open(out, 'w').write('\n'.join(o))


def cmd_fsc(a):
    curves = [c for arg in a.curves for c in load_curves(arg)]
    r0 = (crossing(curves[0][1], curves[0][2], 0.143), crossing(curves[0][1], curves[0][2], 0.5))
    lines = ['| curve | source | 0.143 (Å) | 0.5 (Å) | Δ0.143 vs first (Å) | Δ0.5 vs first (Å) |', '|---|---|---|---|---|---|']
    for lab, s, f, kind in curves:
        r1, r2 = crossing(s, f, 0.143), crossing(s, f, 0.5)
        d1 = f'{r1 - r0[0]:+.4f}' if r1 and r0[0] else ''
        d2 = f'{r2 - r0[1]:+.4f}' if r2 and r0[1] else ''
        lines.append(f'| {lab} | {kind} | {fmt(r1, 4)} | {fmt(r2, 4)} | {d1} | {d2} |')
    text = '\n'.join(lines)
    print(text)
    if a.svg:
        svg_plot(curves, a.svg, a.title or 'FSC', a.diff, a.xmax)
        print(f'\nSVG written: {a.svg}')
    if a.md:
        rel = os.path.relpath(a.svg, os.path.dirname(os.path.abspath(a.md))) if a.svg else None
        open(a.md, 'w').write((f'![FSC]({rel})\n\n' if rel else '') + text + '\n')


# ----------------------------------------------------------------------------------------------------------------
# compare
# ----------------------------------------------------------------------------------------------------------------


def cmd_compare(a):
    rows = []
    for arg in a.runs:
        run = Run(arg)
        sched = ''
        for it in run.its:
            if it == 0:
                continue
            p = run.f(it, 'sampling.star')
            hp = kv(read_star(p), 'sampling_general', 'rlnHealpixOrder', int) if os.path.exists(p) else None
            sched += str(hp) if hp is not None else '?'
        own = [run.mtime(i) for i in run.its if i in run.own or i == run.ckpt]
        ft = run.final_time()
        t_end = ft or run.mtime(run.its[-1])
        wall_own = (t_end - own[0]) if own else None
        wall_k = None
        if a.from_iter is not None and a.from_iter in run.its:
            # from iteration K to the end; time across the fork boundary is taken as K -> checkpoint rewrite = 0
            if run.ckpt is not None and a.from_iter < run.ckpt:
                # prefix part measured in the origin run, own part from the checkpoint rewrite at start-up
                wall_k = read_origin_gap(run, a.from_iter) + (t_end - run.mtime(run.ckpt))
            else:
                wall_k = t_end - run.mtime(a.from_iter)
        pp = os.path.join(run.rundir, 'pp', 'postprocess.star')
        fr = bf = r1 = r2 = None
        if os.path.exists(pp):
            b = read_star(pp)
            fr = kv(b, 'general', 'rlnFinalResolution')
            bf = kv(b, 'general', 'rlnBfactorUsedForSharpening')
            s, f = column(b, 'fsc', 'rlnResolution'), column(b, 'fsc', PP_COLS['corrected'])
            r1, r2 = crossing(s, f, 0.143), crossing(s, f, 0.5)
        ac, sm = run.runmon_window(run.start_time(), t_end) if run.runmon else ('', '')
        st = run.start_time()
        startup = (run.mtime(run.ckpt) - st) if (st is not None and run.ckpt is not None) else None
        rows.append({'run': run.label, 'fork_ckpt': f'it{run.ckpt:03d}' if run.ckpt is not None else '-', 'startup_s': startup,
                     'last_it': run.its[-1], 'own_updates': len(run.own), 'schedule': sched,
                     'wall_own_s': wall_own, 'wall_from_K_s': wall_k, 'final_res_A': fr, 'bfactor': bf,
                     'fsc0143_A': r1, 'fsc05_A': r2, 'ac': ac, 'sm_mhz': sm})
    for r in rows:
        r['d0143_A'] = (r['fsc0143_A'] - rows[0]['fsc0143_A']) if r['fsc0143_A'] and rows[0]['fsc0143_A'] else None
        r['d05_A'] = (r['fsc05_A'] - rows[0]['fsc05_A']) if r['fsc05_A'] and rows[0]['fsc05_A'] else None
        if r['wall_from_K_s'] and rows[0]['wall_from_K_s']:
            r['wall_from_K_vs_first'] = f"{100 * (r['wall_from_K_s'] / rows[0]['wall_from_K_s'] - 1):+.1f}%"
    cols = ['run', 'fork_ckpt', 'last_it', 'own_updates', 'schedule', 'startup_s', 'wall_own_s']
    if a.from_iter is not None:
        cols += ['wall_from_K_s', 'wall_from_K_vs_first']
    cols += ['final_res_A', 'fsc0143_A', 'fsc05_A', 'd0143_A', 'd05_A', 'bfactor', 'ac', 'sm_mhz']
    dig = dict(DIGITS, startup_s=1, wall_own_s=1, wall_from_K_s=1, final_res_A=3, fsc0143_A=4, fsc05_A=4, d0143_A=4, d05_A=4, bfactor=1)
    out = ['| ' + ' | '.join(cols) + ' |', '|' + '---|' * len(cols)]
    for r in rows:
        out.append('| ' + ' | '.join((f'{r[c]:+.{dig[c]}f}' if c.startswith('d0') and r.get(c) is not None
                                      else fmt(r.get(c), dig.get(c, 3))) for c in cols) + ' |')
    note = ['', '- schedule: HEALPix order per iteration it001..last (itNNN_sampling.star); own_updates excludes prefix and checkpoint',
            '- wall_own_s: from the checkpoint rewrite (fork) or it000 to the final joined model, EXCLUDING the fork start-up'
            ' (startup_s = launch -> checkpoint rewrite, from runmon.csv; an unforked run does not pay it)',
            '- fsc*: corrected post-processed FSC crossings (linear interpolation in 1/A)',
            '- gates (strict / 0.10 Å) are not recomputed here; use the campaign scoring']
    if a.from_iter is not None:
        note.insert(1, f'- wall_from_K_s: from it{a.from_iter:03d} to the end (prefix part from the origin run\'s file times)')
    text = '\n'.join(out + note)
    print(text)
    if a.md:
        open(a.md, 'w').write(text + '\n')
    if a.json:
        json.dump(rows, open(a.json, 'w'), indent=1, default=str)


def read_origin_gap(run, k):
    """Wall from iteration k to the fork checkpoint, measured in the origin run (prefix symlinks follow to it)."""
    if run.ckpt is None or k >= run.ckpt:
        return 0.0
    origin_ck = os.path.join(run.origin.get(k, ''), f'run_it{run.ckpt:03d}_optimiser.star')
    if os.path.exists(origin_ck):
        return os.path.getmtime(origin_ck) - run.mtime(k)
    return float('nan')


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sp = p.add_subparsers(dest='cmd', required=True)
    t = sp.add_parser('table', help='per-iteration table of one run')
    t.add_argument('run')
    t.add_argument('--md')
    t.add_argument('--json')
    t.add_argument('--log-kv', nargs='*', help="log tags with 'TAG iter=<n> key=value' lines (e.g. D4L)")
    t.set_defaults(fn=cmd_table)
    f = sp.add_parser('fsc', help='overlay FSC curves')
    f.add_argument('curves', nargs='+')
    f.add_argument('--svg')
    f.add_argument('--md')
    f.add_argument('--title')
    f.add_argument('--diff', action='store_true')
    f.add_argument('--xmax', type=float, help='max spatial frequency (1/A) shown')
    f.set_defaults(fn=cmd_fsc)
    c = sp.add_parser('compare', help='one-row-per-run summary')
    c.add_argument('runs', nargs='+')
    c.add_argument('--from-iter', type=int)
    c.add_argument('--md')
    c.add_argument('--json')
    c.set_defaults(fn=cmd_compare)
    a = p.parse_args()
    a.fn(a)


if __name__ == '__main__':
    main()
