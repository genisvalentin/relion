#!/usr/bin/env bash
# Standalone and G3/L5/RE2 exact-path gates for fine scoring. No timing claims from these runs.
set -euo pipefail
T=/opt/relion-opt-tools/testbed
D=$(realpath -m "${1:?fresh result directory required}")
B=${2:?build name required}
EXPECTED=${3:?source SHA required}
[[ ! -e $D && $(< "$T/builds/$B/source.sha") == "$EXPECTED" ]]
for input in "$T/fixtures/"{sub1000.star,rib_sub1000.star,rib_it001_half1_v2.mrc}; do test -s "$input"; done
mkdir -p "$D"
(cd "$T/builds/$B" && cat source.sha && sha256sum -c executables.sha256) > "$D/build.txt"
export LD_LIBRARY_PATH=/opt/cuda/current/lib64:${LD_LIBRARY_PATH:-}
export OPENBLAS_NUM_THREADS=1 NTHREADS=4
unset LAUNCH EXTRA_FLAGS GPU_LOCK_ALLOW_BUSY SUBSET
for v in ${!RELION_@}; do unset "$v"; done
for r in L5 G3 RE2; do
  for arm in base repeat cand; do
    dir=$D/$r/$arm; mkdir -p "$dir"
    elide=0; [[ $arm != cand ]] || elide=1
    opts=("RELION_H7_FINE_ELIDE_BARRIERS=$elide")
    if [[ $arm == cand && ${FINE_CAND_DEFAULT:-0} == 1 ]]; then
      elide=unset; opts=()
    fi
    fd3=2  # compare grouped scores to the unmodified contiguous kernel on the very same input
    [[ $r != L5 ]] || fd3=0  # exercise the contiguous dispatch separately
    printf '%s\n' "RELION_H7_FINE_ELIDE_BARRIERS=$elide" "RELION_H13_FD3=$fd3" > "$dir/arm.txt"
    flock /tmp/relion-opt-build-or-bench.lock "$T/gpu_lock.sh" env "${opts[@]}" \
      RELION_H13_FD3="$fd3" RELION_BIN="$T/builds/$B/bin" OUTDIR="$dir/run" \
      bash "$T/fixtures/regimes/$r.sh" > "$dir/run.log" 2>&1
    grep -qx 'EXIT_CODE 0' "$dir/run.log"
  done
  for arm in repeat cand; do
    dir=$D/$r
    a=$dir/base/run/run_it001; b=$dir/$arm/run/run_it001
    python3 "$T/runs/H7/s6/pose_ident.py" "${a}_data.star" "${b}_data.star" > "$dir/poses-$arm.txt"
    python3 "$T/tools/compare_runs.py" "${a}_data.star" "${b}_data.star" --mapA "${a}_class001.mrc" \
      --mapB "${b}_class001.mrc" --json "$dir/compare-$arm.json" > "$dir/maps-$arm.txt"
  done
  printf 'FINISHED %s\n' "$r"
done
python3 - "$D" "$T" <<'PY'
import json, re, sys
from pathlib import Path
p, t = map(Path, sys.argv[1:])
gates = json.loads((t / 'fixtures/thresholds_pad1.json').read_text())['regimes']
manifest = []
for r in ('L5', 'G3', 'RE2'):
    q = p/r
    floor = json.loads((q/'compare-repeat.json').read_text())
    cand = json.loads((q/'compare-cand.json').read_text())
    counts = []
    for arm, result in [('repeat', floor), ('cand', cand)]:
        maps = result['maps']; a = result['A_vs_B']
        assert a['n_A'] == a['n_B'] == a['n_matched'] == 1000, (r, arm, a['n_matched'])
        assert len(maps['fsc']) == min(maps['shape']) // 2 + 1, (r, arm)
        assert min(maps['fsc']) >= 0.9999, (r, arm, min(maps['fsc']))
        pose = (q/f'poses-{arm}.txt').read_text()
        if r in gates:
            threshold = gates[r]['exact_thresholds']
            assert a['angdist_geodesic_deg']['p95'] <= threshold['ang_p95_deg'], (r, arm, pose)
            assert a['angdist_geodesic_deg']['frac_gt_1deg'] <= threshold['frac_gt_1deg'], (r, arm, pose)
            assert a['shift_diff_angst']['max'] <= threshold['shift_max_A'], (r, arm, pose)
            for metric, key in [('delta_maxValueProbDistribution','dpmax_absmax'),
                                ('delta_LogLikeliContribution','dloglik_absmax')]:
                assert max(abs(a[metric]['max']), abs(a[metric]['min'])) <= threshold[key]+1e-10, (r, arm, pose)
        nsig = re.search(r'rlnNrOfSignificantSamples\s+differ\s+(\d+)',pose)
        assert nsig is not None, (r, arm, pose)
        counts.append(int(nsig[1]))
        manifest.append(f'{r} {arm}: FSC_min={min(maps["fsc"]):.10f} nsig_differences={nsig[1]}')
    assert counts[1] <= counts[0], (r, counts, 'significant-count difference exceeds current repeat')
print('\n'.join(manifest))
(p/'deleted_files.txt').write_text(''.join(f'{f}\n' for f in sorted(p.rglob('run_it*.mrc'))))
PY
bash "$T/tools/clean_run.sh" "$D"
echo FINE_BARRIER_L2_SCREEN_COMPLETE
