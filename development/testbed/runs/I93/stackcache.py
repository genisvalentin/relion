#!/usr/bin/env python3
"""stackcache.py warm STACK            - read the whole stack into page cache
   stackcache.py evict STACK FRACTION  - drop FRACTION of the stack's pages, spread evenly (64 MiB blocks), with
                                         posix_fadvise(DONTNEED); reproduces a partly evicted stack deliberately."""
import os, sys
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), '../../tools'))
from mincore import resident  # noqa: E402

mode, path = sys.argv[1], sys.argv[2]
sz = os.path.getsize(path)
fd = os.open(path, os.O_RDONLY)
if mode == 'warm':
    while os.read(fd, 1 << 24):
        pass
elif mode == 'evict':
    frac = float(sys.argv[3])
    blk = 64 << 20
    nb = (sz + blk - 1) // blk
    acc = 0.0
    for b in range(nb):
        acc += frac
        if acc >= 1.0:  # evenly spaced selection of round(frac * nb) blocks
            acc -= 1.0
            os.posix_fadvise(fd, b * blk, min(blk, sz - b * blk), os.POSIX_FADV_DONTNEED)
os.close(fd)
r, t = resident(path)
print(f"STACK_RESIDENT {os.path.basename(path)} {r/1e9:.2f} of {t/1e9:.2f} GB ({100*r/t:.0f}%) after {mode}")
