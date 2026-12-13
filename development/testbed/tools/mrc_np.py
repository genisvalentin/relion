#!/usr/bin/env python3
"""
mrc_np.py -- minimal MRC/CCP4 volume reader and writer (Python 3 + NumPy only).

The 1024-byte header layout follows RELION's own ``MRChead`` struct
(``src/rwMRC.h``), which is byte-compatible with the CCP4/MRC2014 map header:

    off  size  field
    0    4*3   nx, ny, nz
    12   4     mode
    16   4*3   nxstart, nystart, nzstart
    28   4*3   mx, my, mz            (grid size)
    40   4*3   cella  a, b, c        (cell dimensions in Angstrom)
    52   4*3   cellb  alpha,beta,gamma
    64   4*3   mapc, mapr, maps
    76   4     amin (float)
    80   4     amax (float)
    84   4     amean (float)
    88   4     ispg (int)
    92   4     nsymbt (int)         (bytes of extended header)
    96   100   extra[25] (float)
    196  4*3   xOrigin, yOrigin, zOrigin
    208  4     "MAP "
    212  4     machst
    216  4     arms (float)
    220  4     nlabl (int)
    224  800   labels[10][80]

Supported modes: 0 (int8), 1 (int16), 2 (float32), 6 (uint16), 12 (float16).
Reading returns the native NumPy dtype; ``pixel_size`` is ``cella / mx``.
Writing produces a float32 (or requested mode) volume with a correct header.
"""

import os
import struct
import numpy as np

__all__ = ["MRCHeader", "read_mrc", "write_mrc", "read_mrc_header",
           "mrc_pixel_size", "MRC_MODE_DTYPE", "MRC_DTYPE_MODE"]

MRCSIZE = 1024

# MRC mode <-> numpy dtype
MRC_MODE_DTYPE = {
    0: np.dtype("<i1"),
    1: np.dtype("<i2"),
    2: np.dtype("<f4"),
    3: np.dtype("<c8"),    # complex int16 (not supported for reads)
    4: np.dtype("<c16"),   # complex float32 (not supported for reads)
    6: np.dtype("<u2"),
    12: np.dtype("<f2"),
}
MRC_SUPPORTED_MODES = (0, 1, 2, 6, 12)
MRC_DTYPE_MODE = {v.str: k for k, v in MRC_MODE_DTYPE.items()}


class MRCHeader(object):
    def __init__(self):
        self.nx = self.ny = self.nz = 0
        self.mode = 2
        self.nxstart = self.nystart = self.nzstart = 0
        self.mx = self.my = self.mz = 0
        self.cella = (0.0, 0.0, 0.0)
        self.cellb = (90.0, 90.0, 90.0)
        self.mapc, self.mapr, self.maps = 1, 2, 3
        self.amin = self.amax = self.amean = 0.0
        self.ispg = 0
        self.nsymbt = 0
        self.xOrigin = self.yOrigin = self.zOrigin = 0.0
        self.machst = b"DA\x00\x00"
        self.arms = 0.0
        self.nlabl = 0
        self.labels = [""] * 10
        self.map = b"MAP "
        self.byteorder = "<"

    @property
    def shape(self):
        return (self.nz, self.ny, self.nx)

    @property
    def pixel_size(self):
        if self.mx:
            return self.cella[0] / self.mx
        return 1.0

    @property
    def pixel_size_y(self):
        if self.my:
            return self.cella[1] / self.my
        return self.pixel_size

    @property
    def pixel_size_z(self):
        if self.mz:
            return self.cella[2] / self.mz
        return self.pixel_size

    def to_dict(self):
        return {
            "nx": self.nx, "ny": self.ny, "nz": self.nz, "mode": self.mode,
            "mx": self.mx, "my": self.my, "mz": self.mz,
            "cella": list(self.cella), "cellb": list(self.cellb),
            "mapc": self.mapc, "mapr": self.mapr, "maps": self.maps,
            "amin": self.amin, "amax": self.amax, "amean": self.amean,
            "ispg": self.ispg, "nsymbt": self.nsymbt,
            "origin": [self.xOrigin, self.yOrigin, self.zOrigin],
            "arms": self.arms, "nlabl": self.nlabl,
            "labels": list(self.labels),
            "pixel_size": self.pixel_size,
            "byteorder": self.byteorder,
        }

    def __repr__(self):
        return ("MRCHeader(mode=%d, shape=%s, pixel_size=%.6f, nsymbt=%d)"
                % (self.mode, self.shape, self.pixel_size, self.nsymbt))


def _unpack_header(buf, endian="<"):
    h = MRCHeader()
    h.byteorder = endian
    (h.nx, h.ny, h.nz, h.mode) = struct.unpack_from(endian + "4i", buf, 0)
    (h.nxstart, h.nystart, h.nzstart) = struct.unpack_from(endian + "3i", buf, 16)
    (h.mx, h.my, h.mz) = struct.unpack_from(endian + "3i", buf, 28)
    h.cella = struct.unpack_from(endian + "3f", buf, 40)
    h.cellb = struct.unpack_from(endian + "3f", buf, 52)
    (h.mapc, h.mapr, h.maps) = struct.unpack_from(endian + "3i", buf, 64)
    (h.amin, h.amax, h.amean) = struct.unpack_from(endian + "3f", buf, 76)
    (h.ispg, h.nsymbt) = struct.unpack_from(endian + "2i", buf, 88)
    (h.xOrigin, h.yOrigin, h.zOrigin) = struct.unpack_from(endian + "3f", buf, 196)
    h.map = buf[208:212]
    h.machst = buf[212:216]
    (h.arms,) = struct.unpack_from(endian + "f", buf, 216)
    (h.nlabl,) = struct.unpack_from(endian + "i", buf, 220)
    labels = buf[224:1024]
    h.labels = []
    for i in range(10):
        raw = labels[i * 80:(i + 1) * 80]
        h.labels.append(raw.split(b"\x00", 1)[0].decode("latin-1").rstrip())
    return h


def _pack_header(h):
    e = "<"
    buf = bytearray(MRCSIZE)
    struct.pack_into(e + "4i", buf, 0, h.nx, h.ny, h.nz, h.mode)
    struct.pack_into(e + "3i", buf, 16, h.nxstart, h.nystart, h.nzstart)
    struct.pack_into(e + "3i", buf, 28, h.mx, h.my, h.mz)
    struct.pack_into(e + "3f", buf, 40, *h.cella)
    struct.pack_into(e + "3f", buf, 52, *h.cellb)
    struct.pack_into(e + "3i", buf, 64, h.mapc, h.mapr, h.maps)
    struct.pack_into(e + "3f", buf, 76, h.amin, h.amax, h.amean)
    struct.pack_into(e + "2i", buf, 88, h.ispg, h.nsymbt)
    struct.pack_into(e + "3f", buf, 196, h.xOrigin, h.yOrigin, h.zOrigin)
    buf[208:212] = (h.map if isinstance(h.map, bytes) else h.map.encode())[:4].ljust(4, b"\x00")
    buf[212:216] = (h.machst if isinstance(h.machst, bytes) else h.machst.encode())[:4].ljust(4, b"\x00")
    struct.pack_into(e + "f", buf, 216, h.arms)
    struct.pack_into(e + "i", buf, 220, h.nlabl)
    labels = bytearray(800)
    for i, lab in enumerate(h.labels[:10]):
        b = lab.encode("latin-1")[:80]
        labels[i * 80:i * 80 + len(b)] = b
    buf[224:1024] = labels
    return bytes(buf)


def read_mrc_header(path):
    """Return an :class:`MRCHeader` without reading the data."""
    with open(path, "rb") as fh:
        buf = fh.read(MRCSIZE)
    if len(buf) < MRCSIZE:
        raise ValueError("file too short to be MRC: %s" % path)
    h = _unpack_header(buf, "<")
    # byte-order sanity: bogus/negative sizes -> try big-endian
    if h.nx <= 0 or h.nx > 200000 or h.mode < 0 or h.mode > 200:
        h2 = _unpack_header(buf, ">")
        if 0 < h2.nx <= 200000 and 0 <= h2.mode <= 200:
            h = h2
    return h


def _swap_if_needed(h, buf):
    if h.byteorder == ">":
        return buf
    return buf


def read_mrc(path, dtype_out=None):
    """Read an MRC file.

    Returns ``(data, header)`` where data has shape ``(nz, ny, nx)`` (a 2-D map
    with nz==1 is still returned as ``(1, ny, nx)`` -- use ``data[0]`` for 2-D).
    """
    with open(path, "rb") as fh:
        raw = fh.read()
    if len(raw) < MRCSIZE:
        raise ValueError("file too short to be MRC: %s" % path)
    h = _unpack_header(raw[:MRCSIZE], "<")
    if h.nx <= 0 or h.nx > 200000 or h.mode < 0 or h.mode > 200:
        h = _unpack_header(raw[:MRCSIZE], ">")
    if h.mode not in MRC_SUPPORTED_MODES:
        raise ValueError("unsupported MRC mode %d in %s" % (h.mode, path))
    dt = MRC_MODE_DTYPE[h.mode]
    if h.byteorder == ">":
        dt = dt.newbyteorder(">")
    count = h.nx * h.ny * h.nz
    offset = MRCSIZE + h.nsymbt
    need = count * dt.itemsize
    avail = len(raw) - offset
    if avail < need:
        raise ValueError("MRC data truncated: need %d bytes, have %d" % (need, avail))
    data = np.frombuffer(raw, dtype=dt, count=count, offset=offset)
    data = data.reshape(h.nz, h.ny, h.nx)
    if dtype_out is not None:
        data = data.astype(dtype_out)
    else:
        data = data.copy()
    return data, h


def read_mrc_raw(path):
    """Return (data, header, extended_header_bytes)."""
    with open(path, "rb") as fh:
        raw = fh.read()
    h = _unpack_header(raw[:MRCSIZE], "<")
    if h.nx <= 0 or h.nx > 200000 or h.mode < 0 or h.mode > 200:
        h = _unpack_header(raw[:MRCSIZE], ">")
    ext = raw[MRCSIZE:MRCSIZE + h.nsymbt]
    dt = MRC_MODE_DTYPE[h.mode]
    if h.byteorder == ">":
        dt = dt.newbyteorder(">")
    count = h.nx * h.ny * h.nz
    data = np.frombuffer(raw, dtype=dt, count=count, offset=MRCSIZE + h.nsymbt)
    return data.reshape(h.nz, h.ny, h.nx), h, ext


def mrc_pixel_size(path):
    return read_mrc_header(path).pixel_size


def write_mrc(path, data, pixel_size=1.0, mode=2, extended_header=b"",
              labels=None, ispg=None, overwrite=True):
    """Write a volume to an MRC file with a correct header.

    ``data`` shape ``(nz, ny, nx)`` or ``(ny, nx)``.  ``mode`` defaults to 2
    (float32); other supported modes are 0, 1, 6, 12.  ``pixel_size`` (Angstrom)
    is written into ``cella`` so ``cella[0]/mx`` recovers it.
    """
    if not overwrite and os.path.exists(path):
        raise IOError("refusing to overwrite %s" % path)
    data = np.asarray(data)
    if data.ndim == 2:
        data = data[np.newaxis, :, :]
    if data.ndim != 3:
        raise ValueError("data must be 2-D or 3-D")
    if mode not in MRC_SUPPORTED_MODES:
        raise ValueError("unsupported output mode %d" % mode)
    nz, ny, nx = data.shape
    dt = MRC_MODE_DTYPE[mode]
    if np.issubdtype(dt, np.floating):
        out = data.astype(dt.newbyteorder("<"), copy=False)
    else:
        out = np.round(data).astype(dt.newbyteorder("<"), copy=False)

    h = MRCHeader()
    h.nx, h.ny, h.nz = nx, ny, nz
    h.mode = mode
    h.mx, h.my, h.mz = nx, ny, nz
    h.cella = (pixel_size * nx, pixel_size * ny, pixel_size * nz)
    h.cellb = (90.0, 90.0, 90.0)
    h.mapc, h.mapr, h.maps = 1, 2, 3
    h.amin = float(np.min(data))
    h.amax = float(np.max(data))
    h.amean = float(np.mean(data))
    h.arms = float(np.std(data))
    h.ispg = (1 if nz > 1 else 0) if ispg is None else ispg
    h.nsymbt = len(extended_header)
    h.machst = b"DA\x00\x00"          # little-endian IEEE
    h.labels = list(labels) if labels else ["Relion (written by mrc_np.py)"]
    h.nlabl = len(h.labels)
    h.map = b"MAP "

    with open(path, "wb") as fh:
        fh.write(_pack_header(h))
        if extended_header:
            fh.write(extended_header)
        fh.write(np.ascontiguousarray(out).tobytes(order="C"))
    return h


# --------------------------------------------------------------------------- #
# smoke test
# --------------------------------------------------------------------------- #
if __name__ == "__main__":
    import sys
    for p in sys.argv[1:]:
        d, h = read_mrc(p)
        print(p, "->", h, "dtype", d.dtype,
              "min %.4g max %.4g" % (d.min(), d.max()))
