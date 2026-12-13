#!/usr/bin/env python3
"""memhog.py GB - hold GB of anonymous memory and keep touching every page (one write per 4 KiB page per pass, then a
short sleep), so the kernel keeps it hot and reclaims page cache instead. Sustained memory pressure for the I93 test.
Runs until killed. Prints HOG_READY when allocated."""
import sys, time
gb = float(sys.argv[1])
n = int(gb * (1 << 30))
buf = bytearray(n)
mv = memoryview(buf)
step = 4096
for i in range(0, n, step):
    mv[i] = 1
print(f"HOG_READY {gb} GB", flush=True)
v = 2
while True:
    for i in range(0, n, step):
        mv[i] = v & 255
    v += 1
    time.sleep(1.0)
