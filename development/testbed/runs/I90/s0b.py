#!/usr/bin/env python3
"""I90 S0b: controls for S0 (runs/I90/s0-r1), where the smaller boxes gave ~1 A better head FSC 0.143 than 288.

usage: s0b.py OUT   (testbed root, under the bench and GPU locks; runs/I90/queue-s0b.sh)
1. Scorer control: is the FSC gain a property of the box the maps are scored in? A 288 refinement (seed 90, as S0
   288a) keeps its half maps; they are windowed to 232 and 208 (centred on the head COM already) and postprocessed with
   the same windowed masks as the S0 boxes.
2. Seed spread: 288, 232 and 208 again with --random_seed 91 (S0 used 90; 288a/288b with one seed were nearly
   deterministic, so they gave no usable floor).
Configuration as S0 (mpirun -n 3, two followers on the GPU). Attempts r1/r2 lost the 288 runs to
CudaCustomAllocator out of memory in the final iteration (the allocator keeps 99 MB after initialisation); -n 2 (r3) and
non-MPI (r4) are rejected by RELION for split halves. r5 retried with the user's other programs closed (2026-12-10): same OOM. r6 sets I90_RELION_ENV=RELION_D2C_TEX2=0 for
every arm (drops the K1 interleaved projector copy, 0.78 GB per rank at 288 px; bitwise-neutral, see I91).
Pose comparisons: every seed-91 run against the seed-90 run of the same box (S0 r1 data STARs) and against 288 seed 91.
Large intermediates are deleted after scoring (OUT/summary.json keeps the numbers).
"""
import json, os, re, subprocess, sys
from pathlib import Path
sys.path.insert(0, '/opt/relion-opt-tools/testbed/runs/I90')
import s0  # noqa: E402

S0 = s0.T / 'runs/I90/s0-r1'


def crop_score(out, src_dir, n, mask):
    d = out / f'crop-{Path(src_dir).name}-{n}'
    d.mkdir()
    ih = str(s0.TOOLS / 'relion_image_handler')
    for h in (1, 2):
        src = Path(src_dir) / f'run_half{h}_class001_unfil.mrc'
        dst = d / f'run_half{h}_class001_unfil.mrc'
        if n == 288:
            dst.symlink_to(src)
        else:
            s0.run([ih, '--i', str(src), '--o', str(dst), '--new_box', str(n)], d / f'box{h}.log', d, 600)
    pp = d / 'pp'
    pp.mkdir()
    s0.run([str(s0.TOOLS / 'relion_postprocess'), '--i', str(d / 'run_half1_class001_unfil.mrc'),
            '--i2', str(d / 'run_half2_class001_unfil.mrc'), '--o', str(pp / 'postprocess'), '--angpix', s0.ANGPIX,
            '--mask', mask, '--force_mask', '--random_seed', '62006'], pp / 'run.log', d, 900)
    vals, _ = s0.measure(str(d))
    return dict(fsc143=vals[0], fsc50=vals[1], unmasked143=vals[2])


def main():
    out = Path(sys.argv[1]).resolve()
    out.mkdir(exist_ok=False)
    res = dict(sub={}, prep={}, refine={}, crop={}, posecmp={}, relion_env=os.environ.get('I90_RELION_ENV', ''))
    for n in (288, 232, 208):
        res['sub'][n] = s0.subtract(out, n, 3)
        res['prep'][n] = s0.prep(out, n, res['sub'][n]['com_px'])
        s0.save(out / 'summary.json', res)
    for label, n, seed in (('288s90', 288, '90'), ('288s91', 288, '91'), ('232s91', 232, '91'), ('208s91', 208, '91')):
        try:
            res['refine'][label] = s0.refine(out, label, n, res['sub'][n], res['prep'][n], seed=seed, nmpi=3)
        except subprocess.CalledProcessError as e:   # e.g. GPU allocator OOM in the final iteration: record, go on
            res['refine'][label] = dict(failed=f'rc {e.returncode}', dir=str(out / f'ref-{label}'))
            print('FAILED', label, e.returncode, flush=True)
        s0.save(out / 'summary.json', res)
    for src in ('288s90', '288s91'):
        if 'failed' in res['refine'][src]:
            continue
        for n in (232, 208):
            res['crop'][f'{src}->{n}'] = crop_score(out, res['refine'][src]['dir'], n, res['prep'][n]['mask'])
            print('CROP', src, n, {k: round(v, 3) for k, v in res['crop'][f'{src}->{n}'].items()}, flush=True)
            s0.save(out / 'summary.json', res)
    pairs = {'288s90 vs S0 288a': (res['refine']['288s90']['dir'], S0 / 'ref-288a'),
             '288s91 vs S0 288a': (res['refine']['288s91']['dir'], S0 / 'ref-288a'),
             '232s91 vs S0 232': (res['refine']['232s91']['dir'], S0 / 'ref-232'),
             '208s91 vs S0 208': (res['refine']['208s91']['dir'], S0 / 'ref-208'),
             '232s91 vs 288s91': (res['refine']['232s91']['dir'], res['refine']['288s91']['dir']),
             '208s91 vs 288s91': (res['refine']['208s91']['dir'], res['refine']['288s91']['dir'])}
    for k, (a, b) in pairs.items():
        if (Path(a) / 'run_data.star').exists() and (Path(b) / 'run_data.star').exists():
            res['posecmp'][k] = s0.posecmp(str(b), str(a))
    res['deleted_bytes'] = s0.cleanup(out)
    s0.save(out / 'summary.json', res)
    print(json.dumps(res['posecmp'], indent=1))
    print('I90_S0B_DONE', out, flush=True)


if __name__ == '__main__':
    main()
