#!/usr/bin/env bash
# Ada native non-regression for CUDA 13; separate CUDA 12 images tested via PTX JIT on Ada.
set -euo pipefail
T=/opt/relion-opt-tools/testbed
H=$T/runs/C1
D=$(realpath -m "${1:?fresh result directory required}")
S=${2:?source SHA required}
lock=/tmp/relion-opt-build-or-bench.lock
modern=C1Arch-CUDA13
legacy=${3:?CUDA 12 build name required}
legacyRoot=$(realpath -e "${4:?CUDA 12 toolkit root required}")
[[ ! -e $D && $(< "$T/builds/$modern/source.sha") == "$S" && $(< "$T/builds/$legacy/source.sha") == "$S" ]]
mkdir -p "$D"
for b in H15Lifetime "$modern" "$legacy"; do
  (cd "$T/builds/$b" && cat source.sha && sha256sum -c executables.sha256) > "$D/$b.receipt"
done
flock "$lock" python3 "$H/check-bb7-codegen.py" /opt/cuda/current/bin/cuobjdump "$T/builds/$modern" 75 86 89 > "$D/bb7-cuda13.txt"
flock "$lock" python3 "$H/check-bb7-codegen.py" "$legacyRoot/bin/cuobjdump" "$T/builds/$legacy" 60 61 75 > "$D/bb7-cuda12.txt"
grep -qx 'C1_BB7_CODEGEN_PASS' "$D/bb7-cuda13.txt"
grep -qx 'C1_BB7_CODEGEN_PASS' "$D/bb7-cuda12.txt"
export OPENBLAS_NUM_THREADS=1 NTHREADS=4
unset EXTRA_FLAGS LAUNCH GPU_LOCK_ALLOW_BUSY CUDA_FORCE_PTX_JIT CUDA_DISABLE_PTX_JIT
for v in ${!RELION_@}; do unset "$v"; done
for r in G3 L5; do
  for arm in base modern legacy; do
    case "$arm" in
      base)   b=H15Lifetime; libs=/opt/cuda/current/lib64; native=1;;
      modern) b=$modern; libs=/opt/cuda/current/lib64; native=1;;
      legacy) b=$legacy; libs=$legacyRoot/lib; native=0;;
    esac
    dir=$D/$r/$arm; mkdir -p "$dir"
    opts=(CUDA_DISABLE_PTX_JIT="$native"); [[ $r != L5 ]] || opts+=(RELION_BP8=0 RELION_BB7_BPAGG=1)
    LD_LIBRARY_PATH="$libs" ldd "$T/builds/$b/bin/relion_refine" > "$dir/ldd.txt"
    ! grep -q 'not found' "$dir/ldd.txt"
    flock "$lock" "$T/gpu_lock.sh" env "${opts[@]}" LD_LIBRARY_PATH="$libs" RELION_BIN="$T/builds/$b/bin" OUTDIR="$dir/run" bash "$T/fixtures/regimes/$r.sh" > "$dir/run.log" 2>&1
    grep -qx 'EXIT_CODE 0' "$dir/run.log"
    if [[ $r == G3 ]]; then grep -E '^A0_TF32 gemms=[1-9][0-9]* ' "$dir/run.log"; fi
  done
  for arm in modern legacy; do
    dir=$D/$r
    a=$dir/base/run/run_it001; b=$dir/$arm/run/run_it001
    flock "$lock" python3 "$T/runs/H7/s6/pose_ident.py" "${a}_data.star" "${b}_data.star" > "$dir/$arm/poses.txt"
    flock "$lock" python3 "$T/tools/compare_runs.py" "${a}_data.star" "${b}_data.star" --mapA "${a}_class001.mrc" --mapB "${b}_class001.mrc" --json "$dir/$arm/compare.json" > "$dir/$arm/maps.txt"
  done
done
python3 - "$D" "$T" <<'PY' | tee "$D/summary.txt"
from pathlib import Path
import json,re,sys
root,t=map(Path,sys.argv[1:]); gates=json.loads((t/'fixtures/thresholds_pad1.json').read_text())['regimes']
for r in ('G3','L5'):
    for arm in ('modern','legacy'):
        p=root/r/arm; pose=(p/'poses.txt').read_text(); result=json.loads((p/'compare.json').read_text())
        a,m=result['A_vs_B'],result['maps']; fsc=min(m['fsc']); g=gates[r]['exact_thresholds']
        assert a['n_A'] == a['n_B'] == a['n_matched'] == 1000
        assert 'POSE_IDENTICAL=1' in pose and re.search(r'rlnNrOfSignificantSamples\s+differ\s+0\b',pose), (r,arm,pose)
        assert len(m['fsc']) == min(m['shape'])//2+1 and fsc >= g['map_fsc_min']
        dp,dl=(max(abs(a[key]['min']),abs(a[key]['max'])) for key in ('delta_maxValueProbDistribution','delta_LogLikeliContribution'))
        assert dp <= g['dpmax_absmax']+1e-10 and dl <= g['dloglik_absmax']+1e-10, (r,arm,dp,dl,g)
        print(f'{r} {arm}: 1000 matches; poses/significant counts identical; FSC min {fsc:.12f}; max pmax {dp:.6g}; max LL {dl:.6g}')
print('C1_ADA_SCREEN_PASS')
PY
