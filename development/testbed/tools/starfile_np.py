#!/usr/bin/env python3
"""
starfile_np.py -- minimal RELION/STAR reader and writer using only Python 3 + NumPy.

Supports:
  * multiple data blocks (``data_name``)
  * ``loop_`` blocks with ``_column`` definitions (optionally followed by ``#N``)
  * key-value blocks (``_key value ...``)
  * single/double quoted values containing whitespace
  * numeric loop columns exposed as NumPy arrays (int64 / float64), everything
    else kept as an object array of Python ``str`` (exact text preserved)

The raw whitespace-delimited tokens of every loop row are retained, so a file can
be written back byte-for-byte-equivalent in *content* (column order + values).

Typical use::

    sf = read_star("run_data.star")
    part = sf.block("data_particles").loops[0]
    rot = part["rlnAngleRot"]            # np.ndarray, float64
    names = part["rlnImageName"]         # object array of str
    sf.write_subset(list_of_row_indices, "sub.star")

Only NumPy is imported.  No mrcfile / starfile / pandas.
"""

import re
import numpy as np

__all__ = [
    "StarLoop", "StarBlock", "StarFile",
    "read_star", "read_star_text", "write_star", "write_star_text",
    "tokenize",
]

_INT_RE = re.compile(r"^[+-]?\d+$")


# --------------------------------------------------------------------------- #
# tokenising
# --------------------------------------------------------------------------- #
def tokenize(line):
    """Split a STAR line into tokens, honouring 'single' and "double" quotes."""
    toks = []
    i = 0
    n = len(line)
    while i < n:
        c = line[i]
        if c in " \t\r\n":
            i += 1
            continue
        if c in "'\"":
            quote = c
            i += 1
            buf = []
            while i < n and line[i] != quote:
                buf.append(line[i])
                i += 1
            i += 1  # skip closing quote
            toks.append("".join(buf))
        else:
            j = i
            while j < n and line[j] not in " \t\r\n":
                j += 1
            toks.append(line[i:j])
            i = j
    return toks


def _parse_column(values):
    """Return a NumPy array for a column of string tokens.

    int64 if every token is an integer, else float64 if every token parses as a
    float, else an object array of the original strings.
    """
    if all(_INT_RE.match(v) for v in values):
        try:
            return np.array([int(v) for v in values], dtype=np.int64)
        except ValueError:
            pass
    try:
        return np.array([float(v) for v in values], dtype=np.float64)
    except (ValueError, TypeError):
        pass
    arr = np.empty(len(values), dtype=object)
    for i, v in enumerate(values):
        arr[i] = v
    return arr


def _looks_numeric(name, values):
    """Numeric if int-regex/full-float parse succeeds on *all* tokens."""
    if all(_INT_RE.match(v) for v in values):
        return True
    for v in values:
        try:
            float(v)
        except (ValueError, TypeError):
            return False
    return True


# --------------------------------------------------------------------------- #
# containers
# --------------------------------------------------------------------------- #
class StarLoop:
    """A single ``loop_`` block."""

    def __init__(self, columns=None, tokens=None):
        self.columns = list(columns or [])
        self.tokens = list(tokens or [])          # list[list[str]] raw text
        self.data = {}                            # column -> np.ndarray
        self._build_arrays()

    def _build_arrays(self):
        self.data = {}
        if not self.columns:
            return
        ncol = len(self.columns)
        for c in range(ncol):
            vals = [row[c] for row in self.tokens]
            self.data[self.columns[c]] = _parse_column(vals)

    # -- access --------------------------------------------------------------
    @property
    def nrows(self):
        return len(self.tokens)

    def _canon(self, col):
        """Accept a column name with or without the leading '_'."""
        if col in self.data:
            return col
        alt = "_" + col
        if alt in self.data:
            return alt
        alt = col[1:] if col.startswith("_") else col
        if alt in self.data:
            return alt
        return col

    def names(self):
        """Column names without the leading '_' (RELION EMDL style)."""
        return [c[1:] if c.startswith("_") else c for c in self.columns]

    def __contains__(self, col):
        return self._canon(col) in self.data

    def __getitem__(self, col):
        return self.data[self._canon(col)]

    def column(self, col, default=None):
        key = self._canon(col)
        return self.data.get(key, default)

    def numeric_columns(self):
        return [c for c in self.columns if self.data[c].dtype != object]

    def rows(self):
        """Yield each row as a list of raw tokens."""
        return list(self.tokens)

    # -- construction --------------------------------------------------------
    @classmethod
    def from_arrays(cls, columns, data, fmt="{:.6f}"):
        """Build a loop from a dict of column -> sequence (numeric or str).

        Numeric arrays/sequences are formatted with ``fmt`` (ints are printed as
        ints).  Strings are written verbatim.
        """
        orig = list(columns)
        labels = [c if c.startswith("_") else "_" + c for c in orig]
        cols = []
        nrow = None
        for key in orig:
            v = data[key]
            if isinstance(v, np.ndarray) and v.ndim == 0:
                v = v.reshape(1)
            seq = list(v)
            nrow = len(seq) if nrow is None else nrow
            assert len(seq) == nrow, "column length mismatch for %s" % key
            cols.append(seq)
        tokens = []
        for r in range(nrow):
            row = []
            for seq in cols:
                v = seq[r]
                if isinstance(v, (float, np.floating)):
                    row.append(fmt.format(float(v)))
                elif isinstance(v, (int, np.integer)):
                    row.append(str(int(v)))
                else:
                    row.append(str(v))
            tokens.append(row)
        return cls(labels, tokens)

    def subset(self, indices):
        """Return a new StarLoop containing only ``indices`` rows."""
        idx = list(indices)
        return StarLoop(self.columns, [self.tokens[i] for i in idx])


class StarBlock:
    """A ``data_<name>`` block: an ordered sequence of loops and key-values."""

    def __init__(self, name):
        self.name = name
        self.entries = []                         # ('loop', StarLoop) | ('kv', (k, v))

    # -- convenience views ---------------------------------------------------
    @property
    def loops(self):
        return [e[1] for e in self.entries if e[0] == "loop"]

    @property
    def keyvalues(self):
        return [e[1] for e in self.entries if e[0] == "kv"]

    @property
    def first_loop(self):
        ls = self.loops
        return ls[0] if ls else None

    def get(self, key, default=None):
        for e in self.entries:
            if e[0] == "kv" and e[1][0] == key:
                return e[1][1]
        return default

    def has(self, key):
        return self.get(key, None) is not None

    def keys(self):
        return [e[1][0] for e in self.entries if e[0] == "kv"]

    def __repr__(self):
        return "StarBlock(%r, loops=%d, kv=%d)" % (
            self.name, len(self.loops), len(self.keyvalues))


class StarFile:
    """An ordered collection of :class:`StarBlock` objects."""

    def __init__(self, blocks=None):
        self.blocks = list(blocks or [])

    def block(self, name):
        if name.startswith("data_"):
            name = name[5:]
        for b in self.blocks:
            if b.name == name:
                return b
        return None

    def __getitem__(self, name):
        b = self.block(name)
        if b is None:
            raise KeyError(name)
        return b

    def __contains__(self, name):
        return self.block(name) is not None

    def summarize(self):
        lines = []
        for b in self.blocks:
            for lp in b.loops:
                lines.append("data_%s loop: %d rows x %d cols" % (
                    b.name, lp.nrows, len(lp.columns)))
            for k, v in b.keyvalues:
                lines.append("data_%s key: %s = %s" % (b.name, k, v))
        return "\n".join(lines)

    # -- subset helper -------------------------------------------------------
    def write_subset(self, indices, path, particles_block="data_particles",
                     fmt="{:.6f}"):
        """Write a copy of this star file with only ``indices`` rows of the
        particle loop kept; all other blocks (e.g. ``data_optics``) unchanged."""
        out = StarFile()
        if particles_block.startswith("data_"):
            particles_block = particles_block[5:]
        for b in self.blocks:
            nb = StarBlock(b.name)
            for entry in b.entries:
                kind, obj = entry
                if kind == "loop" and b.name == particles_block:
                    nb.entries.append(("loop", obj.subset(indices)))
                elif kind == "loop":
                    nb.entries.append(("loop", StarLoop(obj.columns, list(obj.tokens))))
                else:
                    nb.entries.append(("kv", tuple(obj)))
            out.blocks.append(nb)
        write_star(out, path)
        return out


# --------------------------------------------------------------------------- #
# reader
# --------------------------------------------------------------------------- #
def read_star_text(text):
    """Parse STAR text into a :class:`StarFile`."""
    sf = StarFile()
    cur_block = None
    cur_loop = None
    pending = []          # tokens accumulated for the current loop
    mode = "top"          # top | loop_cols | loop_data | kv

    def _finalize_loop():
        if cur_loop is None:
            return
        ncol = len(cur_loop.columns)
        if ncol and pending:
            extra = len(pending) % ncol
            if extra:
                # tolerant: drop trailing partial row tokens
                del pending[len(pending) - extra:]
            rows = [pending[i:i + ncol] for i in range(0, len(pending), ncol)]
            cur_loop.tokens = rows
            cur_loop._build_arrays()

    for raw in text.splitlines():
        line = raw.strip()
        if not line:
            continue
        if line.startswith("#"):
            continue

        if line.startswith("data_"):
            _finalize_loop()
            pending = []
            cur_loop = None
            cur_block = StarBlock(line[5:].strip())
            sf.blocks.append(cur_block)
            mode = "block"
            continue

        if line.startswith("loop_"):
            _finalize_loop()
            pending = []
            if cur_block is None:
                cur_block = StarBlock("")
                sf.blocks.append(cur_block)
            cur_loop = StarLoop([], [])
            cur_block.entries.append(("loop", cur_loop))
            mode = "loop_cols"
            continue

        if line.startswith("_"):
            if mode == "loop_cols":
                cur_loop.columns.append(line.split()[0])
                continue
            # key-value pair (or a key-value after a finished loop)
            _finalize_loop()
            pending = []
            cur_loop = None
            if cur_block is None:
                cur_block = StarBlock("")
                sf.blocks.append(cur_block)
            toks = tokenize(line)
            key = toks[0]
            val = " ".join(toks[1:]) if len(toks) > 1 else ""
            cur_block.entries.append(("kv", (key, val)))
            mode = "kv"
            continue

        # ---- data tokens ----------------------------------------------------
        if cur_loop is not None and cur_loop.columns:
            pending.extend(tokenize(line))
            mode = "loop_data"
        # otherwise stray tokens outside a loop are ignored

    _finalize_loop()
    return sf


def read_star(path):
    with open(path, "r") as fh:
        return read_star_text(fh.read())


# --------------------------------------------------------------------------- #
# writer
# --------------------------------------------------------------------------- #
def write_star_text(sf):
    out = []
    for b in sf.blocks:
        out.append("")
        out.append("# version 30001")
        out.append("")
        out.append("data_%s" % b.name)
        out.append("")
        for kind, obj in b.entries:
            if kind == "loop":
                out.append("loop_ ")
                for i, c in enumerate(obj.columns):
                    out.append("%s #%d " % (c, i + 1))
                for row in obj.tokens:
                    out.append(" ".join(row) + " ")
                out.append(" ")
            else:
                k, v = obj
                if isinstance(v, str) and (v == "" or any(c in v for c in " \t")):
                    v = "'%s'" % v
                out.append("%s %s" % (k, v))
        out.append("")
    return "\n".join(out) + "\n"


def write_star(sf, path):
    with open(path, "w") as fh:
        fh.write(write_star_text(sf))


# --------------------------------------------------------------------------- #
# tiny CLI for smoke tests
# --------------------------------------------------------------------------- #
if __name__ == "__main__":
    import sys
    if len(sys.argv) < 2:
        print("usage: starfile_np.py FILE.star [--roundtrip OUT.star]")
        sys.exit(1)
    path = sys.argv[1]
    sf = read_star(path)
    print(sf.summarize())
    if "--roundtrip" in sys.argv:
        out = sys.argv[sys.argv.index("--roundtrip") + 1]
        write_star(sf, out)
        print("wrote", out)
