#!/usr/bin/env python3
"""Stage immutable copies and geometry/payload receipts for user-provided I62 masks (r2: the *_mask_hermes.mrc set,
delivered 2026-12-09 for future jobs; staged under the canonical names, compared with the r1 set)."""
import hashlib
import itertools
import json
import shutil
import struct
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

ROOT = Path('/opt/relion-opt-tools/testbed')
SOURCE = Path('/workspace/projects/RELION-opt')
REFERENCE = ROOT / 'runs/D4/global/trunk/rib/run/run_class001.mrc'
OUT = ROOT / 'runs/I62/mask-intake-r2'
OLD = ROOT / 'runs/I62/mask-intake-r1'
SRCNAMES = {'mask_lsu.mrc': 'LSU_mask_hermes.mrc', 'mask_ssu_body.mrc': 'SSU_body_mask_hermes.mrc',
            'mask_ssu_head.mrc': 'SSU_head_mask_hermes.mrc'}
NAMES = ('mask_lsu.mrc', 'mask_ssu_body.mrc', 'mask_ssu_head.mrc')
COLORS = np.array([[53, 184, 255], [100, 230, 88], [255, 130, 64]], dtype=np.float32)


def read_mrc(path):
    with path.open('rb') as src:
        header = src.read(1024)
    assert header[208:212] == b'MAP ', path
    g = struct.unpack_from('<10i6f3i', header)
    extended = struct.unpack_from('<i', header, 92)[0]
    origin = struct.unpack_from('<3f', header, 196)
    nx, ny, nz, mode = g[:4]
    assert mode == 2 and min(nx, ny, nz) > 0 and extended >= 0, (path, g, extended)
    assert path.stat().st_size == 1024 + extended + 4 * nx * ny * nz, path
    vol = np.memmap(path, '<f4', 'r', offset=1024 + extended, shape=(nz, ny, nx))
    return (g, origin), vol


def sha(path):
    with path.open('rb') as f:
        return hashlib.file_digest(f, 'sha256').hexdigest()


def main():
    geom, ref = read_mrc(REFERENCE)
    arrays, stats = [], {}
    for name in NAMES:
        path = SOURCE / SRCNAMES[name]
        geometry, array = read_mrc(path)
        assert geom == geometry, (name, geometry, geom)
        assert np.isfinite(array).all(), (name, 'nonfinite')
        lo, hi = float(array.min()), float(array.max())
        assert lo == 0 and 0 < hi <= 1, (name, lo, hi)
        idx = np.arange(array.shape[0], dtype=np.float64)
        weight = float(array.sum(dtype=np.float64))
        center = [float(idx @ array.sum(axis=tuple(i for i in range(3) if i != axis), dtype=np.float64) / weight) for axis in (2, 1, 0)]
        stats[name] = {'range': [lo, hi], 'support_voxels': int(np.count_nonzero(array)),
                       'soft_voxels': int(np.count_nonzero((array > 0) & (array < 1))),
                       'effective_voxels': weight, 'center_of_mass_voxel_xyz': center, 'sha256': sha(path)}
        arrays.append(array)
    overlap = {}
    for i, j in itertools.combinations(range(len(arrays)), 2):
        a, b = arrays[i], arrays[j]
        overlap[f'{NAMES[i]} / {NAMES[j]}'] = {
            'nonzero_both_voxels': int(np.count_nonzero((a > 0) & (b > 0))),
            'above_half_both_voxels': int(np.count_nonzero((a > .5) & (b > .5))),
            'sum_product': float(np.multiply(a, b).sum(dtype=np.float64))}
    assert any(v['nonzero_both_voxels'] for v in overlap.values()), 'expected overlap'
    OUT.mkdir(exist_ok=False)
    for name in NAMES:
        dest = OUT / name
        shutil.copyfile(SOURCE / SRCNAMES[name], dest)
        assert sha(dest) == stats[name]['sha256'], dest
    rows = ('2', '1', '2')
    body = OUT / 'bodies.star'
    body.write_text('data_\n\nloop_\n_rlnBodyMaskName #1\n_rlnBodyRotateRelativeTo #2\n'
                    '_rlnBodySigmaAngles #3\n_rlnBodySigmaOffsetAngst #4\n' +
                    ''.join(f'{OUT / name} {relative} 10 2.7\n' for name, relative in zip(NAMES, rows)))
    ref_hash = sha(REFERENCE)
    (OUT / 'inputs.sha256').write_text(''.join(f"{v['sha256']}  {k}\n" for k, v in stats.items()) +
                                       f'{sha(body)}  {body.name}\n{ref_hash}  {REFERENCE}\n')
    versus_r1 = {}
    for name, new in zip(NAMES, arrays):
        _, old = read_mrc(OLD / name)
        inter = float(np.minimum(old, new).sum(dtype=np.float64)); union = float(np.maximum(old, new).sum(dtype=np.float64))
        o = json.loads((OLD / 'intake.json').read_text())['masks'][name]
        versus_r1[name] = {'soft_jaccard': inter / union, 'effective_voxels_ratio': stats[name]['effective_voxels'] / o['effective_voxels'],
                           'center_shift_voxels': float(np.linalg.norm(np.subtract(stats[name]['center_of_mass_voxel_xyz'], o['center_of_mass_voxel_xyz']))),
                           'old_sha256': o['sha256']}
    receipt = {'reference': str(REFERENCE), 'reference_sha256': ref_hash,
               'geometry': {'xyz': geom[0][:3], 'pixel_size_angstrom': [geom[0][10+i]/geom[0][7+i] for i in range(3)],
                            'starts': geom[0][4:7], 'map_axes': geom[0][16:19], 'origin': geom[1]},
               'masks': stats, 'overlap': overlap, 'versus_r1': versus_r1, 'body_star': str(body), 'source_names': SRCNAMES}
    (OUT / 'intake.json').write_text(json.dumps(receipt, indent=2) + '\n')
    sheet = Image.new('RGB', (1080, 780), '#151b22')
    draw = ImageDraw.Draw(sheet)
    lo, hi = np.percentile(ref[::4, ::4, ::4], [5, 99.8])
    for column, (name, values) in enumerate(stats.items()):
        xyz = np.rint(values['center_of_mass_voxel_xyz']).astype(int)
        draw.text((column*360+6, 5), name, fill='white')
        for row, (axis, symbol) in enumerate(((0, 'Z'), (1, 'Y'))):
            coord = int(xyz[2-axis])
            density = np.clip((np.take(ref, coord, axis=axis) - lo) / (hi-lo), 0, 1) * 255
            planes = np.stack([np.take(a, coord, axis=axis) for a in arrays], axis=-1)
            rgb = np.clip(density[..., None] * (1 - 0.40*planes.max(axis=-1, keepdims=True)) + 0.42*(planes @ COLORS), 0, 255).astype('uint8')
            top = 25 + row*370
            sheet.paste(Image.fromarray(rgb), (column*360, top))
            draw.text((column*360+6, top+5), f'{symbol} slice {coord}', fill='white')
    draw.text((6, 764), 'Blue: LSU     Green: SSU body     Orange: SSU head', fill='white')
    sheet.save(OUT / 'overlay.png')
    print(json.dumps(receipt, indent=2))


if __name__ == '__main__':
    main()
