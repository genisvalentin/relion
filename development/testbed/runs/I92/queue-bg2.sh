#!/usr/bin/env bash
# I92 step 2: same-session control for opt/int20 on FIX-BG-L3 (n3/j8): build release/relion-opt-v13 (V13-Ada), then
# interleaved V13, N20 (opt/int20 default), V11 (V11-Ada, v11 default candidate), twice; postprocess every run (job020
# mask) and gate against the pinned baseline (runs/L3/baseline_pad1) and against V13.1 (fsc_metrics.py --gate).
set -uo pipefail
cd /opt/relion-opt-tools/testbed
for v in ${!RELION_@}; do unset "$v"; done
unset CUDA_LAUNCH_BLOCKING CUDA_CACHE_PATH CUDA_FORCE_PTX_JIT CUDA_DISABLE_PTX_JIT
D=$(realpath -m runs/I92/bg-r2)
[[ ! -e $D ]] || { echo "exists: $D"; exit 2; }
[[ -x builds/V13-Ada/bin/relion_refine_mpi ]] || bash runs/I92/build.sh 5119645236dad3e59ba3e5432452261801a40655 V13-Ada || { echo V13_BUILD_FAIL; exit 1; }
mkdir -p "$D"
exec 8<>/tmp/relion-opt-build-or-bench.lock
flock 8
for b in V13-Ada INT20 V11-Ada; do (cd builds/$b && sha256sum -c --quiet executables.sha256) || { echo "$b executables changed"; exit 1; }; done
run() {  # ARM BUILD
  local arm=$1 b=$2
  mkdir "$D/$arm"
  RELION_BIN=/opt/relion-opt-tools/testbed/builds/$b/bin OUTDIR="$D/$arm" NTHREADS=8 \
    ./gpu_lock.sh bash fixtures/L3.sh > "$D/$arm/run.log" 2>&1
  bash tools/postproc.sh "$D/$arm" | tee -a "$D/$arm/run.log"
  python3 - "$D/$arm" <<'EOF'
import sys, re, json, glob, os
d = sys.argv[1]
log = open(os.path.join(d, 'run.log'), errors='replace').read()
its = sorted(glob.glob(os.path.join(d, 'run_it[0-9][0-9][0-9]_optimiser.star')))
mt = [os.path.getmtime(p) for p in its]
per = {os.path.basename(b)[6:9].lstrip('0') or '0': round(t1 - t0, 1) for b, t0, t1 in zip(its[1:], mt, mt[1:])}
fin = os.path.join(d, 'run_model.star')
if os.path.exists(fin) and mt:
    per['final'] = round(os.path.getmtime(fin) - mt[-1], 1)
r = dict(wall=float((re.findall(r'WALL_SECONDS (\S+)', log) or ['nan'])[-1]), exit=(re.findall(r'EXIT_CODE (\S+)', log) or ['?'])[-1],
         final_res=(re.findall(r'Final resolution \(without masking\) is: (\S+)', log) or [None])[-1],
         masked=(re.findall(r'MASKED_RES (\S+)', log) or [None])[-1], per_iter=per,
         i86_tab=re.findall(r'I86_TAB images (\d+) skipped (\d+)', log))
json.dump(r, open(os.path.join(d, 'summary.json'), 'w'), indent=1)
print('I92_ARM', os.path.basename(d), json.dumps(r))
EOF
}
run V13.1 V13-Ada
run N20.1 INT20
run V11.1 V11-Ada
run V13.2 V13-Ada
run N20.2 INT20
run V11.2 V11-Ada
echo "== gate vs pinned baseline"
python3 tools/fsc_metrics.py --gate runs/L3/baseline_pad1 $D/V13.1 $D/V13.2 $D/N20.1 $D/N20.2 $D/V11.1 $D/V11.2; echo rc_gate_pinned=$?
echo "== gate vs same-session V13.1"
python3 tools/fsc_metrics.py --gate $D/V13.1 $D/V13.2 $D/N20.1 $D/N20.2; echo rc_gate_v13=$?
# disk rule: maps and stacks go once the numbers are recorded; postprocess STAR, data STARs it002/it003 and logs stay
find "$D" -name '*.mrc' -delete
find "$D" -name 'run_it*_data.star' ! -name 'run_it002_data.star' ! -name 'run_it003_data.star' -delete
du -sh "$D"
echo "== I92_BG2_DONE $(date +%T)"
