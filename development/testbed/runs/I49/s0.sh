#!/bin/bash
# I49-S0/S1a on FIX-BG-L3 (builds/I49 @ wp/I49-mstep): serial-phase split on the CPU path, GPU reconstruct
# check (every M-step: GPU vs CPU map + timings), and a GPU-path run; FSC gates vs the CPU-path run and pinned v1.
set -u
T=/opt/relion-opt-tools/testbed; O=$T/runs/I49/s0; B=I49
export LD_LIBRARY_PATH=/opt/cuda/current/lib64:${LD_LIBRARY_PATH:-}
mkdir -p $O
if [[ ${SKIP_BUILD:-0} != 1 ]]; then
  bash $T/runs/X10/wp/build_wp.sh I49 > $O/build.out 2>&1; tail -2 $O/build.out
  grep -q BUILD_OK $O/build.out || { echo BUILD_FAILED; grep -m5 -i " error" $T/builds/I49/build.log; exit 2; }
fi
[[ $(cat /sys/class/power_supply/AC/online) == 1 ]] || { echo "NOT ON AC"; exit 3; }
(cd $T/builds/$B && sha256sum -c --quiet executables.sha256) || exit 4
run_arm() { # name env...
  local name=$1; shift; local D=$O/$name
  rm -rf $D; mkdir -p $D; echo "$B $*" > $D/arm_env.txt
  ( for v in ${!RELION_@}; do unset "$v"; done
    flock /tmp/relion-opt-build-or-bench.lock env "$@" RELION_BIN=$T/builds/$B/bin OUTDIR=$D/run bash $T/gpu_lock.sh bash $T/fixtures/L3.sh > $D/run.log 2>&1 ) &
  local pid=$!; bash $T/tools/runmon.sh $D/runmon.csv $pid > /dev/null 2>&1 &
  wait $pid
  echo "$name $(grep -a WALL_SECONDS $D/run.log) $(grep -a EXIT_CODE $D/run.log) iters=$(ls $D/run | grep -c '_half1_model.star') checks=$(grep -a -c '^I49_CHECK' $D/run.log) fallbacks=$(grep -a -c '^I49:' $D/run.log)"
}
run_arm cpu RELION_MSTEP_TIMERS=1
run_arm chk RELION_MSTEP_TIMERS=1 RELION_I49_RECON=2
run_arm gpu RELION_MSTEP_TIMERS=1 RELION_I49_RECON=1
for a in cpu chk gpu; do bash $T/tools/postproc.sh $O/$a/run > /dev/null 2>&1; done
echo "gate vs cpu-path run:"; python3 $T/tools/fsc_metrics.py --gate $O/cpu/run $O/chk/run $O/gpu/run
echo "gate vs pinned v1 baseline:"; python3 $T/tools/fsc_metrics.py --gate $T/runs/L3/baseline_pad1 $O/cpu/run $O/gpu/run
python3 - $O <<'E'
import sys, re, collections
O = sys.argv[1]
def mstep(a):
    d = collections.defaultdict(lambda: [0., 0])
    for l in open(f'{O}/{a}/run.log', errors='replace'):
        m = re.match(r'MSTEP rank=(\S+) (.+?)\s+wall_s\s+([0-9.]+) calls (\d+)', l)
        if m: d[(m.group(1), m.group(2).strip())][0] += float(m.group(3)); d[(m.group(1), m.group(2).strip())][1] += int(m.group(4))
    return d
D = {a: mstep(a) for a in ('cpu', 'gpu')}
names = []
for k in list(D['cpu']) + list(D['gpu']):
    if k[1] not in names: names.append(k[1])
print('\n## Serial-phase timers, whole run (s; rank 1 = half 1 follower, rank 0 = leader)\n')
print('| phase | cpu r1 | gpu r1 | cpu r0 | gpu r0 | calls r1 |'); print('|---|---|---|---|---|---|')
for n in names:
    g = lambda a, r: D[a].get((r, n), [0., 0])
    print(f'| {n} | {g("cpu","1")[0]:.2f} | {g("gpu","1")[0]:.2f} | {g("cpu","0")[0]:.2f} | {g("gpu","0")[0]:.2f} | {g("cpu","1")[1]} |')
rows = []
for l in open(f'{O}/chk/run.log', errors='replace'):
    if l.startswith('I49_CHECK'):
        kv = dict(x.split('=') for x in l.split()[1:]); rows.append(kv)
if rows:
    rel = [float(r['rel']) for r in rows]; g = [float(r['gpu_ms']) for r in rows]; c = [float(r['cpu_ms']) for r in rows]
    print(f'\n## I49_CHECK: {len(rows)} reconstructions; shape_ok all: {all(r["shape_ok"]=="1" for r in rows)}; max rel diff {max(rel):.2e}; '
          f'gpu_ms median {sorted(g)[len(g)//2]:.0f} (max {max(g):.0f}); cpu_ms median {sorted(c)[len(c)//2]:.0f} (max {max(c):.0f})')
    for r in rows[:3] + rows[-3:]: print('  ', ' '.join(f'{k}={v}' for k, v in r.items()))
E
bash $T/tools/clean_run.sh $O/cpu $O/chk $O/gpu > /dev/null
echo I49_S0_DONE
