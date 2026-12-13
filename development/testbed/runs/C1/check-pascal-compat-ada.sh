#!/usr/bin/env bash
# Ada smoke only: the Pascal-only image runs via PTX JIT, not native Pascal.
set -euo pipefail
T=/opt/relion-opt-tools/testbed
D=$(realpath -m "${1:?fresh report directory required}")
TK=$T/toolchains/cuda-12.9.1-glibc241
L=/tmp/relion-opt-build-or-bench.lock
P=$T/builds/C1-Pascal60
M=$T/builds/C1-Mixed60-89
[[ ! -e $D && $(</sys/class/power_supply/AC/online) == 1 && $(<"$P/source.tree") == $(<"$M/source.tree") ]]
mkdir -p "$D"
for base in "$P" "$M"; do (cd "$base" && sha256sum -c executables.sha256); done
export OPENBLAS_NUM_THREADS=1 NTHREADS=4 LD_LIBRARY_PATH="$TK/lib"
unset LAUNCH SUBSET EXTRA_FLAGS GPU_LOCK_ALLOW_BUSY CUDA_FORCE_PTX_JIT CUDA_DISABLE_PTX_JIT CUDA_MPS_PIPE_DIRECTORY CUDA_MPS_LOG_DIRECTORY
for v in ${!RELION_@}; do unset "$v"; done
flock "$L" python3 "$T/runs/C1/check-bb7-codegen.py" "$TK/bin/cuobjdump" "$P" 60 > "$D/pascal-sass.txt"
flock "$L" python3 "$T/runs/C1/check-bb7-codegen.py" "$TK/bin/cuobjdump" "$M" 60 89 > "$D/mixed-sass.txt"
for regime in G3 L5; do
  for arm in scalar requested mixed; do
    p=$D/$regime/$arm
    mkdir -p "$p"
    b=$P; on=1; native=0
    case "$arm" in scalar) on=0 ;; mixed) b=$M; native=1 ;; esac
    ldd "$b/bin/relion_refine" > "$p/ldd.txt"
    if grep -q 'not found' "$p/ldd.txt"; then exit 1; fi
    flock "$L" "$T/gpu_lock.sh" env RELION_BIN="$b/bin" OUTDIR="$p/run" CUDA_DISABLE_PTX_JIT="$native" \
      RELION_A0_TF32="$on" RELION_A9_CC_TF32="$on" RELION_A7_LT="$on" RELION_A7_LT_LOG=1 \
      RELION_BP8="$on" RELION_BB7_BPAGG="$on" bash "$T/fixtures/regimes/$regime.sh" > "$p/run.log" 2>&1
    grep -qx 'EXIT_CODE 0' "$p/run.log"
    if [[ $arm != mixed ]] && grep -E '^A0_TF32 |^A7_LT ' "$p/run.log"; then exit 1; fi
    if [[ $regime == G3 ]]; then
      grep -E '^A2_STATS .*gemm_calls=[1-9][0-9]* ' "$p/run.log"
      if [[ $arm == mixed ]]; then grep -E '^A0_TF32 gemms=[1-9][0-9]* ' "$p/run.log"; fi
    fi
  done
  a=$D/$regime/scalar/run/run_it001; b=$D/$regime/requested/run/run_it001
  flock "$L" python3 "$T/runs/H7/s6/pose_ident.py" "${a}_data.star" "${b}_data.star" > "$D/$regime/poses.txt"
  flock "$L" python3 "$T/tools/compare_runs.py" "${a}_data.star" "${b}_data.star" \
    --mapA "${a}_class001.mrc" --mapB "${b}_class001.mrc" --json "$D/$regime/compare.json" > "$D/$regime/maps.txt"
done
flock "$L" python3 - "$D" "$T" <<'PY' | tee "$D/summary.txt"
from pathlib import Path
import json, re, sys
root,t=map(Path,sys.argv[1:]); gates=json.loads((t/'fixtures/thresholds_pad1.json').read_text())['regimes']
for r in ('G3', 'L5'):
    p=root/r; pose=(p/'poses.txt').read_text(); result=json.loads((p/'compare.json').read_text())
    a,m=result['A_vs_B'],result['maps']; fsc=min(m['fsc']); g=gates[r]['exact_thresholds']
    assert a['n_A'] == a['n_B'] == a['n_matched'] == 1000
    assert 'POSE_IDENTICAL=1' in pose and re.search(r'rlnNrOfSignificantSamples\s+differ\s+0\b',pose), (r,pose)
    assert len(m['fsc']) == min(m['shape'])//2 + 1 and fsc >= g['map_fsc_min']
    dp,dl=(max(abs(a[key]['min']),abs(a[key]['max'])) for key in ('delta_maxValueProbDistribution','delta_LogLikeliContribution'))
    assert dp <= g['dpmax_absmax']+1e-10 and dl <= g['dloglik_absmax']+1e-10, (r,dp,dl,g)
    print(f'{r}: 1000 matches, identical poses/significant counts, min FSC {fsc:.12f}, max pmax {dp:.6g}, max LL {dl:.6g}')
print('C1_PASCAL_COMPAT_ADA_SMOKE_PASS')
PY
