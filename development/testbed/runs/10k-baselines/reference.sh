#!/usr/bin/env bash
set -euo pipefail
t=/opt/relion-opt-tools/testbed
id=$1
case "$id" in
  10028) emd=2660; px=1.34; lp=60; box=360;;
  10097) emd=8731; px=1.31; lp=30; box=256;;
  13510) emd=54253; px=1.16; lp=20; box=288;;
  *) exit 2;;
esac
cd "$t/datasets/EMPIAR-$id"
f=/opt/relion-opt-tools/relion-fixed/bin
export LD_LIBRARY_PATH="/opt/cuda/current/lib64:${LD_LIBRARY_PATH:-}" PYTHONPATH="$t/runs/A1/pydeps"
if [[ ! -s source-ref.mrc ]]; then
  for host in https://ftp.pdbj.org/pub/emdb/structures https://ftp.ebi.ac.uk/pub/databases/emdb/structures; do
    if curl -fLsS --connect-timeout 8 --max-time 160 --max-filesize 250000000 "$host/EMD-${emd}/map/emd_${emd}.map.gz" -o source-ref.gz.part && gzip -t source-ref.gz.part; then
      mv source-ref.gz.part source-ref.gz
      printf '%s\n' "$host/EMD-${emd}/map/emd_${emd}.map.gz" > reference-url.txt
      gzip -dc source-ref.gz > source-ref.mrc.part
      mv source-ref.mrc.part source-ref.mrc
      break
    fi
  done
fi
python3 - "$box" "$px" <<'PYREF'
import struct,sys,math
from pathlib import Path
p=Path('source-ref.mrc'); b=p.open('rb').read(1024); n=int(sys.argv[1]); a=float(sys.argv[2]); assert struct.unpack_from('<4i',b)==(n,n,n,2) and b[208:212]==b'MAP '
assert struct.unpack_from('<i',b,92)[0]==0 and p.stat().st_size==1024+4*n**3
assert all(math.isclose(x/n,a,abs_tol=.005) for x in struct.unpack_from('<3f',b,40))
PYREF
exec 8>/tmp/relion-opt-build-or-bench.lock
flock -x 8
"$f/relion_image_handler" --i source-ref.mrc --o reference.mrc --angpix "$px" --lowpass "$lp"
"$f/relion_image_handler" --i source-ref.mrc --o mask_input.mrc --angpix "$px" --lowpass 15
threshold=$(python3 - "$box" <<'PYTH'
import numpy as np,sys
n=int(sys.argv[1]);x=np.memmap('mask_input.mrc',mode='r',dtype='<f4',offset=1024,shape=(n,)*3);assert np.isfinite(x).all() and x.max()>0;print(float(x.max())*.08)
PYTH
)
"$f/relion_mask_create" --i mask_input.mrc --o mask.mrc --angpix "$px" --ini_threshold "$threshold" --extend_inimask 5 --width_soft_edge 8
python3 - "$box" <<'PYMASK'
import numpy as np,sys
n=int(sys.argv[1]);x=np.memmap('mask.mrc',mode='r',dtype='<f4',offset=1024,shape=(n,)*3);assert np.isfinite(x).all() and x.min()==0 and x.max()==1; frac=(x>.01).mean();print('mask fraction',frac);assert .002<frac<.52
PYMASK
printf 'EMD-%s apix=%s lowpass=%s mask-threshold=%s\n' "$emd" "$px" "$lp" "$threshold" > reference-settings.txt
sha256sum source-ref.gz source-ref.mrc reference.mrc mask.mrc > reference.sha256
