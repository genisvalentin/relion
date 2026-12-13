#!/usr/bin/env python3
"""Build and test the real order-7 selector (run under the build/bench lock)."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import re
from statistics import median
import subprocess as sp
from concurrent.futures import ThreadPoolExecutor

HERE = Path(__file__).resolve().parent
WORKTREE = HERE.parents[2] / 'src/wt/H5Order7'
POWER = Path('/sys/class/power_supply/AC/online')
POLICY = Path('/sys/devices/system/cpu/cpufreq/policy4/energy_performance_preference')


def power():
    assert POWER.read_text().strip() == '1' and POLICY.read_text().strip() == 'performance'


def build(path, sha):
    def check():
        assert sp.check_output(['git','rev-parse','HEAD'], cwd=WORKTREE, text=True).strip() == sha
        assert not sp.check_output(['git','status','--porcelain'], cwd=WORKTREE, text=True).strip()
    check()
    sources = [HERE.parent/'selector.cpp', *[WORKTREE / f'src/{n}.cpp' for n in (
        'healpix_sampling','euler','funcs','args','symmetries','matrix2d','filename','error',
        'numerical_recipes','matrix1d','transformations','strings')], *sorted((WORKTREE/'src/Healpix_2.15a').glob('*.cc'))]
    flags = ['-I'+str(WORKTREE), '-std=c++17','-O3','-march=x86-64-v3','-ffp-contract=off',
             '-DNDEBUG','-ffunction-sections','-fdata-sections','-pthread','-DH5_REAL_SELECTOR']
    def compile_one(src):
        obj = path/(src.stem+'.o')
        sp.run(['g++',*flags,'-c',str(src),'-o',str(obj)], check=True)
        return obj
    with ThreadPoolExecutor(max_workers=8) as pool:
        objects = list(pool.map(compile_one, sources))
    sp.run(['g++','-Wl,--gc-sections','-pthread',*map(str,objects),'-o',str(path/'selector')], check=True)
    for obj in objects:
        obj.unlink()
    check()
    (path/'source.sha').write_text(sha+'\n')


def run(path, candidate, parity_only=False):
    stock = HERE.parent/'host-stock/selector'
    def digest(p):
        return hashlib.file_digest(p.open('rb'), 'sha256').hexdigest()
    inputs = [stock, candidate, HERE.parent/'selector.cpp', Path(__file__)]
    receipts = {str(f):digest(f) for f in inputs}
    (path/'inputs.json').write_text(json.dumps(receipts, indent=2)+'\n')
    def probe(arm, sym, order, log):
        power()
        env = {'PATH':'/usr/bin:/bin'}
        if arm == 'check':
            env['RELION_BB1_CHECK'] = '1'
        if arm == 'off':
            env['RELION_H5_ORDER7'] = '0'
        if arm == 'check-off':
            env.update(RELION_BB1_CHECK='1', RELION_H5_ORDER7='0')
        text = sp.check_output(['taskset','-c','4',str(stock if arm == 'stock' else candidate),str(order),sym],
                               env=env,stderr=sp.STDOUT,text=True)
        (path/log).write_text(text)
        assert 'H5_REAL_SELECTOR_PASS' in text.splitlines(), log
        fp, = re.findall(r'^REAL_CALLS .+$', text, re.M)
        grid, = re.findall(r'^GRID .+$', text, re.M)
        times = [float(x) for x in re.findall(r'^REAL_TIME \d+ (\S+)$', text, re.M)]
        assert len(times) == (0 if arm.startswith('check') else 7), log
        return fp, 'H5_TREE_CHECK coarse_order='+str(order) in text, times, grid
    records = {}
    for sym in ('C1','D2'):
        fp, marker, _, grid = probe('check',sym,7,f'{sym}-7-check.txt')
        assert marker, f'{sym}: candidate tree did not engage at order 7 ({grid})'
        dis = probe('check-off',sym,7,f'{sym}-7-check-off.txt')
        assert (fp, False) == dis[:2]
        if parity_only:
            continue
        # A neighboring qualified case must still engage when order 7 is disabled.
        check8 = probe('check',sym,8,f'{sym}-8-check.txt')
        assert check8[1]
        per_block = []
        for i, arms in enumerate((('stock','off','on'),('off','on','stock'),('on','stock','off')), 1):
            d = {}
            for arm in arms:
                f, _, times, g = probe(arm,sym,7,f'{sym}-7-{i}-{arm}.txt')
                assert f == fp, (sym, arm)
                d[arm] = dict(median_us=median(times), cache_ms=float(g.split()[-1]), times_us=times)
            per_block.append(d)
        records[sym] = dict(fingerprint=fp, grid=grid, blocks=per_block,
            median_us={arm:median(b[arm]['median_us'] for b in per_block) for arm in ('stock','off','on')},
            gains_vs_flat_pct=[100*(1-b['on']['median_us']/b['off']['median_us']) for b in per_block],
            gains_vs_v11_pct=[100*(1-b['on']['median_us']/b['stock']['median_us']) for b in per_block])
        print(sym, records[sym]['median_us'], records[sym]['gains_vs_flat_pct'], flush=True)
    assert receipts == {str(f):digest(f) for f in inputs}
    if records:
        (path/'summary.json').write_text(json.dumps(records,indent=2)+'\n')
    print('H5_ORDER7_HOST_PASS', flush=True)


if __name__=='__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('output',type=Path)
    g=parser.add_mutually_exclusive_group(required=True)
    g.add_argument('--sha')
    g.add_argument('--existing-selector',type=Path)
    args=parser.parse_args()
    args.output.mkdir()
    candidate=args.existing_selector
    if args.sha:
        build(args.output.resolve(), args.sha)
        candidate=args.output/'selector'
    assert candidate is not None
    run(args.output, candidate.resolve(), parity_only=bool(args.existing_selector))
