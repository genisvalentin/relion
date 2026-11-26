import os, sys
p = sys.argv[2]
if sys.argv[1] == 'cold':
    fd = os.open(p, os.O_RDONLY); os.fsync(fd) if False else None
    os.posix_fadvise(fd, 0, 0, os.POSIX_FADV_DONTNEED); os.close(fd)
else:
    with open(p, 'rb', buffering=0) as f:
        while f.read(64 << 20): pass
