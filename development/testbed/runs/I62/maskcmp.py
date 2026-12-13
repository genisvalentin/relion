#!/usr/bin/env python3
"""Cross-score the v2 (old masks) and v3 (user's new masks, 2026-12-09) native-a final half maps with BOTH mask sets.

usage: maskcmp.py   (CPU only; relion_postprocess + tools/fsc_metrics via baseline.measure, the pinned I62 scorer)

Each run's own body_fsc.json scores its maps with its own masks, so v2 vs v3 numbers mix the map change with the scoring
mask change. Here every (maps, masks) combination is scored with the same pinned command (--angpix 1.675 --force_mask
--random_seed 62006). Output: runs/I62/maskcmp-r1/<maps>_<masks>/bodyNNN/pp and maskcmp-r1/summary.json; the
postprocess maps are deleted after measuring (the FSC STARs stay).
"""
import json, subprocess, sys
from pathlib import Path

sys.path.insert(0, '/opt/relion-opt-tools/testbed/runs/I62')
import baseline as b  # noqa: E402

ROOT = b.T / 'runs/I62'
OUT = ROOT / 'maskcmp-r1'
MAPS = {'v2maps': ROOT / 'baseline-288-r2/native-a', 'v3maps': ROOT / 'baseline-288-r3/native-a'}
MASKS = {'v2masks': ROOT / 'fixture-288-r1', 'v3masks': ROOT / 'fixture-288-r2'}


def main():
    OUT.mkdir(exist_ok=False)
    (OUT / 'tmp').mkdir()
    res = {}
    for mn, md in MAPS.items():
        own = json.loads((md / 'body_fsc.json').read_text())
        for kn, kd in MASKS.items():
            tag = f'{mn}_{kn}'
            for k, (body, mask) in enumerate(zip(b.BODY_NAMES, b.MASK_NAMES), 1):
                halves = own[body]['halfmaps']
                assert [b.h(Path(p)) for p in halves] == own[body]['halfmap_shas'], (tag, body)
                root = OUT / tag / f'body{k:03d}'
                pp = root / 'pp'
                pp.mkdir(parents=True)
                argv = [str(b.P), '--i', halves[0], '--i2', halves[1], '--o', str(pp / 'postprocess'),
                        '--angpix', '1.675', '--mask', str(kd / mask), '--force_mask', '--random_seed', '62006']
                b.save(pp / 'argv.json', argv)
                with (pp / 'run.log').open('wb') as f:
                    subprocess.run(argv, cwd=kd, stdout=f, stderr=subprocess.STDOUT, check=True, timeout=300,
                                   env=dict(b.os.environ, TMPDIR=str(OUT / 'tmp')))
                values, grid = b.measure(str(root))
                res.setdefault(tag, {})[body] = dict(fsc143=float(values[0]), fsc50=float(values[1]),
                                                     unmasked143=float(values[2]), mask_sha=b.h(kd / mask))
                for p in pp.glob('postprocess*.mrc'):
                    p.unlink()
                print(tag, body, [round(float(v), 3) for v in values[:3]], flush=True)
    b.save(OUT / 'summary.json', res)
    print('MASKCMP_DONE', OUT, flush=True)


if __name__ == '__main__':
    main()
