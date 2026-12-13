#!/usr/bin/env bash
# Delete intermediate files under one or more run directories after a run has been scored.
# Removes: per-iteration maps (run_it*.mrc), post-processed maps (pp/*.mrc), angdist .bild files,
# profiler intermediates (*.sqlite, *.qdstrm), nsys temp dirs. Keeps final half maps/class map, all STARs,
# logs, runmon.csv, pp/postprocess.star (the FSC gate input). Usage: clean_run.sh DIR [DIR...]
# Never point it at fixtures/, datasets/ or frozen reference runs (runs/EMPIAR-*, gate REF runs, fork trunks).
set -u
for D in "$@"; do
  case "$(realpath "$D")" in
    */fixtures*|*/datasets*|*/runs/EMPIAR-*|*/runs/I56/l3/j4off-r1*) echo "clean_run: refusing protected path $D"; continue;;
  esac
  python3 - "$D" <<'E'
import pathlib, sys, shutil
root = pathlib.Path(sys.argv[1]); n = 0; b = 0
for p in root.rglob('*'):
    if not p.is_file() or p.is_symlink(): continue
    if (p.name.startswith('run_it') and p.suffix == '.mrc') or (p.parent.name == 'pp' and p.suffix == '.mrc') \
       or p.suffix in ('.bild', '.sqlite', '.qdstrm'):
        b += p.stat().st_size; n += 1; p.unlink()
for t in root.rglob('tmp'):
    if t.is_dir(): shutil.rmtree(t, ignore_errors=True)
print(f'clean_run {root}: {n} files, {b/1e9:.2f} GB')
E
done
