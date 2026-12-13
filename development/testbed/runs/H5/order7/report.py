#!/usr/bin/env python3
"""Summarize all preserved H5 order-7 L3 logs and matching FSC receipts."""
import csv
import json
from pathlib import Path
import re
from statistics import median
import subprocess as sp
import sys

T = Path(__file__).resolve().parents[3]
V = Path('/workspace/projects/RELION-opt/RELION-CUDA-Development')
sys.path.insert(0, str(V/'tools'))
from relopt.logs import parse_refine_log


def main(root):
    report = root/'reports'
    report.mkdir(exist_ok=True)
    tool = [sys.executable,str(T/'tools/refine_report.py')]
    records = {}
    arms = ('warmup','off-1','on-1','on-2','off-2','off-3','on-3','on-j12','off-j12','off-j16','on-j16','check')
    for arm in arms:
        p = root/arm
        r = parse_refine_log(str(p/'run.log'))
        assert r['exit_code'] == 0 and r['converged'], arm
        assert r['mpi_processes'] == 3 and r['threads_per_process'] == (int(arm.split('-j')[1]) if '-j' in arm else 8), arm
        assert r['n_expectations'] == len(r['iterations']), arm
        schedule = [(i['iteration'], tuple((p['oversampling'],p['orient_sampling']) for p in i['sampling']),
                     i.get('local_searches')) for i in r['iterations']]
        assert [i[0] for i in schedule] == list(range(1,len(schedule)+1)), arm
        assert all([p[0] for p in i[1]] == [0,1] for i in schedule), arm
        at7 = [i for i in r['iterations'] if i['coarse_orient_sampling'] == .46875]
        assert at7 and all(i['local_searches'] for i in at7), arm
        assert (p/'run/pp/postprocess.star').stat().st_size > 0
        with (p/'runmon.csv').open() as f:
            mon = list(csv.DictReader(f))
        assert mon and all(s['ac_online'] == '1' for s in mon), arm
        thr = (int(mon[-1]['cg_throttled_us'])-int(mon[0]['cg_throttled_us']))/1e6
        records[arm] = dict(wall_s=r['wall_seconds'], j=r['threads_per_process'],
                            E_order7_s=sum(i['expectation_seconds'] for i in at7 if i['expectation_seconds'] is not None),
                            order7_iterations=[i['iteration'] for i in at7], schedule=schedule, load=r['loadavg_start'],
                            temp_range_C=[min(int(m['temp_c']) for m in mon), max(int(m['temp_c']) for m in mon)],
                            cg_throttled_s=thr, median_sm_mhz=median(int(m['sm_mhz']) for m in mon),
                            median_cpu_mhz=median(int(m['cpu_mhz']) for m in mon))
        with (report/f'{arm}.out').open('w') as f:
            sp.run([*tool,'table',str(p),'--md',str(report/f'{arm}.md'),'--json',str(report/f'{arm}.json')], stdout=f,check=True)
    sel = [f'{a}={root/a}@final' for a in ('off-1','on-1','off-2','on-2','off-3','on-3','off-j12','on-j12','off-j16','on-j16')]
    sp.run([*tool,'fsc',*sel,'--svg',str(report/'overlay.svg'),'--md',str(report/'fsc.md'),'--diff'],check=True)
    paired = {}
    for label in ('1','2','3','j12','j16'):
        off,on = (records[f'{a}-{label}'] for a in ('off','on'))
        txt = (root/f'gate-pair-{label}.txt').read_text()
        assert len(re.findall('strict=(PASS|FAIL)',txt)) == 1, label
        paired[label] = dict(off_s=off['wall_s'],on_s=on['wall_s'],wall_change_s=on['wall_s']-off['wall_s'],
                             wall_change_pct=100*(on['wall_s']/off['wall_s']-1),
                             order7_E_change_s=on['E_order7_s']-off['E_order7_s'],
                             same_schedule=on['schedule']==off['schedule'],
                             strict_pass='strict=PASS' in txt)
    pin=(root/'gate-pinned.txt').read_text()
    assert len(re.findall('strict=(PASS|FAIL)',pin))==len(arms)
    mt = {a:median(records[f'{a}-{i}']['wall_s'] for i in range(1,4)) for a in ('on','off')}
    odds = dict(arms=records,pairs=paired,j8_median_s=mt,
                j8_median_paired_delta_pct=median(paired[str(i)]['wall_change_pct'] for i in range(1,4)),
                j8_candidate_vs_601=601/mt['on'],j8_candidate_gap_s=mt['on']-60.1)
    (root/'summary.json').write_text(json.dumps(odds,indent=2)+'\n')
    print(json.dumps({k:v for k,v in odds.items() if k!='arms'},indent=2))


if __name__=='__main__':
    main(Path(sys.argv[1]).resolve())
