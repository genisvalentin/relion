#!/bin/bash
# BG L3 iteration-2 attribution on the v9 candidate (builds/A9): why it2 >> it1.
# Arms: stage timers stopped after it1/it2/it3 (--auto_iter_max), nsys -t cuda stopped after it1/it2.
# Per-iteration numbers = differences of consecutive arms (same seed, same trajectory). Diagnostic only (not scored timing).
set -u
T=/opt/relion-opt-tools/testbed; O=$T/runs/X10/it2; B=$T/builds/A9; NS=/opt/cuda/current/bin/nsys
export LD_LIBRARY_PATH=/opt/cuda/current/lib64:${LD_LIBRARY_PATH:-}
(cd $B && sha256sum -c --quiet executables.sha256) || exit 4
arm() { # name iters mode
  local name=$1 n=$2 mode=$3 D=$O/$1; rm -rf $D; mkdir -p $D/tmp
  local W="" E="RELION_STAGE_TIMERS=1"
  if [[ $mode == nsys ]]; then W="$NS profile -t cuda -s none --cpuctxsw=none -o $D/prof_%q{OMPI_COMM_WORLD_RANK} -f true"; E="TMPDIR=$D/tmp"; fi
  ( for v in ${!RELION_@}; do unset "$v"; done
    flock /tmp/relion-opt-build-or-bench.lock env $E RELION_BIN=$B/bin OUTDIR=$D/run RANK_WRAPPER="$W" EXTRA_FLAGS="--auto_iter_max $n" \
      bash $T/gpu_lock.sh bash $T/fixtures/L3.sh > $D/run.log 2>&1 )
  echo "$name $(grep -a -E 'WALL_SECONDS|EXIT_CODE' $D/run.log | tr '\n' ' ')"
  if [[ $mode == nsys ]]; then
    for r in 1 2; do (cd $D && $NS stats -q --report cuda_gpu_kern_sum,cuda_api_sum --format csv -o r$r prof_$r.nsys-rep > /dev/null 2>&1; rm -f prof_$r.sqlite); done
  fi
  bash $T/tools/clean_run.sh $D > /dev/null 2>&1; rm -rf $D/tmp
}
arm t1 1 timers; arm t2 2 timers; arm t3 3 timers; arm n1 1 nsys; arm n2 2 nsys
python3 - $O <<'E'
import sys, re, csv, glob, collections
O = sys.argv[1]
def stages(a):
    s = collections.OrderedDict()
    for l in open(f'{O}/{a}/run.log', errors='replace'):
        m = re.match(r'STAGE (.+?)\s+wall_s\s+([0-9.]+) cpu_s\s+([0-9.]+) calls (\d+)', l)
        if m:
            k = m.group(1).strip(); w, c, n = float(m.group(2)), float(m.group(3)), int(m.group(4))
            p = s.get(k, (0, 0, 0)); s[k] = (p[0] + w, p[1] + c, p[2] + n)
    return s
S = {a: stages(a) for a in ('t1', 't2', 't3')}
print('\n## Stage timers per iteration (both followers, thread-s summed over 4 threads each)\n')
print('| stage | it1 wall | it2 wall | it3 wall | it2 calls |'); print('|---|---|---|---|---|')
for k in S['t3']:
    w1 = S['t1'].get(k, (0, 0, 0)); w2 = S['t2'].get(k, (0, 0, 0)); w3 = S['t3'][k]
    print(f'| {k} | {w1[0]:.2f} | {w2[0]-w1[0]:.2f} | {w3[0]-w2[0]:.2f} | {w2[2]-w1[2]} |')
def kern(a):
    d = collections.Counter(); n = collections.Counter()
    for f in glob.glob(f'{O}/{a}/r?_cuda_gpu_kern_sum.csv'):
        for row in csv.DictReader(open(f)):
            name = row['Name'][:70]; d[name] += float(row['Total Time (ns)']) * 1e-9; n[name] += int(row['Instances'])
    return d, n
k1, c1 = kern('n1'); k2, c2 = kern('n2')
diff = {k: k2[k] - k1.get(k, 0) for k in k2}; tot = sum(diff.values())
print(f'\n## it2 GPU kernel time (both followers, n2 - n1): {tot:.2f} s\n')
print('| kernel | s | % | instances |'); print('|---|---|---|---|')
for k, v in sorted(diff.items(), key=lambda x: -x[1])[:16]:
    print(f'| {k} | {v:.2f} | {100*v/tot:.1f} | {c2[k]-c1.get(k,0)} |')
E
echo IT2_PROBE_DONE
