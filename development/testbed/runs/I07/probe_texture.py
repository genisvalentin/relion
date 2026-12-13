"""Compare GPU and CPU texture interpolation; test captured fine-score error attribution."""
import json
from pathlib import Path
import subprocess
import sys
import numpy as np
import replay_diff2 as d

root, probe, output = map(Path, sys.argv[1:])
output.mkdir(exist_ok=False)
original_texture = d.texture
for regime in ('G3', 'L5'):
    fine = root / regime / 'fine'
    f = next(iter(sorted(fine.glob('*_p250.json'))))
    p = f.with_suffix('')
    _, _, _, _, _, x, y, z, *_ = p.with_suffix('.geometry').read_text().split()
    grid_path = p.with_suffix('.packed.f32').resolve()
    # Reuse scratch files for each orientation. The GPU texture is used only
    # in the diagnostic arm to isolate any software interpolation error.
    counts = []

    def compare_texture(grid, pts):
        inputs = output / f'{regime}-pos.f32'
        gpu = output / f'{regime}-values.f32'
        pts.astype('<f4').tofile(inputs)
        subprocess.run([probe.resolve(), x, y, z, str(len(pts)), grid_path, inputs, gpu], check=True)
        values = np.fromfile(gpu, dtype='<f4').reshape(-1, 2).astype(np.float64)
        pred = original_texture(grid, pts)
        errors = np.max(np.abs(values-pred), axis=1)
        counts.append((float(errors.max()), int(np.count_nonzero(errors > 1e-3)), len(pts)))
        return values

    d.texture = original_texture
    cpu = d.compare(f, root / regime / 'coarse')
    d.texture = compare_texture
    gpu = d.compare(f, root / regime / 'coarse')
    print(json.dumps(dict(regime=regime, cpu=cpu, gpu_texture=gpu, max_error=max(q[0] for q in counts),
                          differing=sum(q[1] for q in counts), sampled=sum(q[2] for q in counts))), flush=True)
