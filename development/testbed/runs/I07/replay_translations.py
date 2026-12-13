"""Ordered 2D non-helical RELION translation ramps from saved sampling state."""
import math
import re

import numpy as np


def sample_args(folder):
    run = folder / 'run'
    star = run / 'run_it001_sampling.star'
    optics = (run / 'run_it001_data.star').read_text().split('data_optics', 1)[1].split('data_particles', 1)[0]
    optics = [line.strip().split() for line in optics.splitlines() if line.strip() and not line.startswith('#')]
    columns = [line[0] for line in optics if line[0].startswith('_rln')]
    rows = [line for line in optics if not line[0].startswith('_rln') and line[0] != 'loop_']
    if len(rows) != 1 or len(columns) != len(rows[0]):
        raise ValueError(f'{folder}: expected a single optics group')
    fields = dict(zip(columns, rows[0]))
    if fields['_rlnImageDimensionality'] != '2' or any(n.startswith('_rlnMagMat') for n in fields):
        raise ValueError(f'{folder}: expected 2D images without anisotropic magnification')
    optimiser = (run / 'run_it001_optimiser.star').read_text()
    order, = re.findall(r'^_rlnAdaptiveOversampleOrder\s+(\d+)\s*$', optimiser, re.M)
    return ['--sampling-star', str(star), '--pixel-size', fields['_rlnImagePixelSize'],
            '--full-box', fields['_rlnImageSize'], '--oversampling', order]


def phase_grid(step, radius, perturb, pixel_size, box, oversampling):
    if (not all(map(math.isfinite, (step, radius, perturb, pixel_size))) or
            step <= 0 or radius < 0 or pixel_size <= 0 or box <= 0 or oversampling < 0):
        raise ValueError('invalid translation sampling parameters')
    extent = math.ceil(radius / step)
    count = 1 << oversampling
    offsets = [((i + .5) / count - .5) * step for i in range(count)]
    shift = perturb * step / pixel_size
    scale = -2 * math.pi / box
    grid = []
    for ix in range(-extent, extent + 1):
        x = ix * step
        for iy in range(-extent, extent + 1):
            y = iy * step
            # Match the 2D roundoff guard in HealpixSampling::setTranslations.
            if x*x + y*y < radius*radius + .001:
                grid.extend((scale*((x + dx) / pixel_size + shift), scale*((y + dy) / pixel_size + shift))
                            for dx in offsets for dy in offsets)
    return np.asarray(grid, dtype='<f4')


def from_sampling_star(path, pixel_size, box, oversampling):
    # A single named STAR block of scalar numeric fields; do not read the
    # direction loop, the GPU phase arrays or the selected-pose table.
    fields = {}
    sampling = False
    for line in path.read_text().splitlines():
        line = line.strip()
        if line.startswith('data_'):
            if sampling:
                break
            sampling = line == 'data_sampling_general'
        if sampling and line.startswith('_rln'):
            key, value = line.split()[:2]
            fields[key] = value
    if fields.get('_rlnIs3DTranslationalSampling') != '0' or float(fields['_rlnHelicalOffsetStep']) > 0:
        raise ValueError('only 2D non-helical translation sampling is supported')
    return phase_grid(float(fields['_rlnOffsetStep']), float(fields['_rlnOffsetRange']),
                      float(fields['_rlnSamplingPerturbInstance']), pixel_size, box, oversampling)
