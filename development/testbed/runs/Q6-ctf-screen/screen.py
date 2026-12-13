"""Offline exact-grid CTF reuse screen on saved RELION checkpoints (not a live trace)."""
import json
import math
import re
import sys
from collections import Counter
from pathlib import Path
sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "tools"))
from starfile_np import read_star

FIELDS = ("rlnDefocusU", "rlnDefocusV", "rlnDefocusAngle", "rlnCtfBfactor", "rlnCtfScalefactor", "rlnPhaseShift")

def model_info(path):
    s = path.read_text()
    def val(key, cast):
        return cast(re.search(r"^_" + key + r"\s+(\S+)", s, re.M)[1])
    return val("rlnCurrentImageSize", int), val("rlnOriginalImageSize", int), val("rlnPixelSize", float)

def measure(run):
    indices = sorted(int(p.name[6:9]) for p in run.glob("run_it???_data.star") if "it000" not in p.name)
    assert indices and indices == list(range(1, indices[-1] + 1))
    last, all_keys, all_bytes, peak = {}, set(), Counter(), Counter()
    stats, previous_metadata, original_optics = [], {}, None
    for index in indices:
        stem = run / f"run_it{index:03d}"
        sf = read_star(str(stem) + "_data.star")
        optics = sf.block("optics").first_loop
        snapshot = tuple(tuple(row) for row in optics.rows())
        if original_optics is None:
            original_optics = snapshot
        assert snapshot == original_optics, "varying optics unsupported by this checkpoint screen"
        box_by_group = {int(g): (int(b), float(p)) for g,b,p in zip(optics["rlnOpticsGroup"], optics["rlnImageSize"], optics["rlnImagePixelSize"])}
        models = {h: model_info(Path(str(stem) + f"_half{h}_model.star")) for h in (1,2)}
        table = sf.block("particles").first_loop
        row_bytes, full_bytes, grids = Counter(), Counter(), Counter()
        num = recent = unlimited = changed = 0
        present = set()
        for name,h,g,*ctf in zip(*(table[k] for k in ("rlnImageName", "rlnRandomSubset", "rlnOpticsGroup", *FIELDS))):
            h,g = int(h),int(g)
            size, ori, model_pixel = models[h]
            box, pixel = box_by_group[g]
            grid = min(box, 2*math.ceil(0.5*(box*pixel)/(ori*model_pixel)*size))
            ident = (h,str(name))
            assert ident not in present
            present.add(ident)
            assert all(math.isfinite(float(x)) for x in ctf)
            meta = (g,*map(float,ctf))
            changed += ident in previous_metadata and previous_metadata[ident] != meta
            previous_metadata[ident] = meta
            key = (ident,grid,meta)
            recent += last.get(ident) == key
            unlimited += key in all_keys
            last[ident] = key
            nbytes = 8*grid*(grid//2+1)  # native RFLOAT is double in this build
            if key not in all_keys:
                all_keys.add(key)
                all_bytes[h] += nbytes
            row_bytes[h] += nbytes
            full_bytes[h] += 8*box*(box//2+1)
            grids[grid] += 1
            num += 1
        assert num == len(present) == 4501
        for h in row_bytes:
            peak[h] = max(peak[h], row_bytes[h])
        stats.append(dict(checkpoint=index, grids=grids, records=num, changed_ctf_metadata=changed,
                          one_grid_hits=recent, all_grid_hits=unlimited, active_bytes_per_half=row_bytes,
                          full_grid_bytes_per_half=full_bytes))
    return dict(assumption="Checkpoint grids and serialized metadata proxy; fixed optics, every checkpoint particle visited; not measured cache hits", peak_one_grid_bytes_per_half=peak, all_grid_bytes_per_half=all_bytes, checkpoints=stats)

if __name__ == "__main__":
    print(json.dumps(measure(Path(sys.argv[1])), indent=2))
