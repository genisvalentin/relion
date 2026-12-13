import ctypes, os, sys
libc = ctypes.CDLL("libc.so.6", use_errno=True)
libc.mmap.restype = ctypes.c_void_p
libc.mmap.argtypes = [ctypes.c_void_p, ctypes.c_size_t, ctypes.c_int, ctypes.c_int, ctypes.c_int, ctypes.c_long]
libc.munmap.argtypes = [ctypes.c_void_p, ctypes.c_size_t]
libc.mincore.argtypes = [ctypes.c_void_p, ctypes.c_size_t, ctypes.c_void_p]
PAGE = os.sysconf("SC_PAGE_SIZE"); PROT_READ = 1; MAP_SHARED = 1
def resident(path):
    sz = os.path.getsize(path); fd = os.open(path, os.O_RDONLY); res = tot = 0; off = 0; chunk = 1 << 30
    try:
        while off < sz:
            ln = min(chunk, sz - off)
            a = libc.mmap(None, ln, PROT_READ, MAP_SHARED, fd, off)
            if a in (None, ctypes.c_void_p(-1).value): raise OSError(ctypes.get_errno(), 'mmap')
            n = (ln + PAGE - 1) // PAGE; vec = (ctypes.c_ubyte * n)()
            if libc.mincore(a, ln, vec) != 0: raise OSError(ctypes.get_errno(), 'mincore')
            res += sum(v & 1 for v in bytes(vec)); tot += n
            libc.munmap(a, ln); off += ln
    finally: os.close(fd)
    return res * PAGE, tot * PAGE
if __name__ == '__main__':
    for p in sys.argv[1:]:
        r, t = resident(p); print(f"{os.path.basename(p)}: {r/1e9:.2f} of {t/1e9:.2f} GB resident ({100*r/t:.0f}%)")
