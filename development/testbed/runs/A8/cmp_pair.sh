#!/usr/bin/env bash
# Compare two replay outputs (prefix <dir>/run_itNNN_*): compare_runs.py on data.star + half1 map FSC, one summary line.
# Usage: cmp_pair.sh ITER DIR_A DIR_B OUT_PREFIX
set -u
IT=$1; A=$2; B=$3; O=$4
python3 -B /opt/relion-opt-tools/testbed/tools/compare_runs.py --sym C1 --json $O.json $A/run_it${IT}_data.star $B/run_it${IT}_data.star \
  --mapA $A/run_it${IT}_half1_class001.mrc --mapB $B/run_it${IT}_half1_class001.mrc > $O.txt 2>&1 || { echo "compare failed: $(tail -2 $O.txt)"; exit 1; }
python3 - $O.json <<'E'
import json, sys
d = json.load(open(sys.argv[1])); ab = d['A_vs_B']; a = ab['angdist_geodesic_deg']
m = lambda k: max(abs(ab[k]['max']), abs(ab[k]['min']))
f = [v.get('fsc') for v in d.values() if isinstance(v, dict) and isinstance(v.get('fsc'), list)]
print('ang p95 %.3f max %.2f frac>1deg %.4f | shift max %.2f A | dpmax max %.3g | dLL max %.3g | nsig ratio %.3f-%.3f | half1 map FSC min %s' % (
    a['p95'], a['max'], a['frac_gt_1deg'], ab['shift_diff_angst']['max'], m('delta_maxValueProbDistribution'), m('delta_LogLikeliContribution'),
    ab['ratio_NrOfSignificantSamples']['min'], ab['ratio_NrOfSignificantSamples']['max'], ('%.6f' % min(x for x in f[0] if x is not None)) if f else 'n/a'))
E
