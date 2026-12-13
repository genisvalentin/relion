#!/usr/bin/env python3
"""Rerun the I62 two-update failure frontier with only --j 2 changed, record host memory."""
import csv
import json
import os
from pathlib import Path
import subprocess
import threading
import time

import baseline as base

CG = Path('/sys/fs/cgroup')
SRC = base.T / 'runs/I62/baseline-6k-r1'
PROBE = base.T / 'runs/I62/probe-j2-r1'


def fields(path):
    return {k:int(v.split()[0]) for k,v in (line.split(maxsplit=1) for line in path.read_text().splitlines())}


def monitor(stop, file):
    with file.open('w',newline='') as f:
        w=csv.writer(f)
        w.writerow(('epoch','current_bytes','anon_bytes','file_bytes','memory_events_max','oom_kill','host_available_kib','host_swap_free_kib','refine_rank_rss_kib'))
        while not stop.is_set():
            mem=fields(CG/'memory.stat')
            events=fields(CG/'memory.events')
            host=fields(Path('/proc/meminfo'))
            ranks=[]
            for p in Path('/proc').glob('[0-9]*/status'):
                try:
                    text=p.read_text().splitlines()
                    if text[0].split()[-1] != 'relion_refine_m': continue
                    d=dict(line.split(':',1) for line in text if ':' in line)
                    if 'VmRSS' in d: ranks.append((p.parent.name,int(d['VmRSS'].split()[0])))
                except (FileNotFoundError,ProcessLookupError): pass
            w.writerow((time.time(),int((CG/'memory.current').read_text()),mem['anon'],mem['file'],events['max'],events['oom_kill'],
                        host['MemAvailable:'],host['SwapFree:'],json.dumps(ranks)))
            f.flush()
            stop.wait(2)


def main():
    base.preflight()
    subprocess.run(['sha256sum','-c',str(SRC/'restart.sha256')],check=True)
    PROBE.mkdir(exist_ok=False)
    incoming=json.loads((SRC/'native-a/argv.json').read_text())
    args=incoming[7:]
    assert incoming[5]=='--o' and args[0]=='--continue'
    assert args[args.index('--j')+1]=='4'
    args[args.index('--j')+1]='2'
    args[args.index('--auto_iter_max')+1]='2'
    env={k:v for k,v in os.environ.items() if not k.startswith('RELION_')}
    env['LD_LIBRARY_PATH']='/opt/cuda/current/lib64:'+env.get('LD_LIBRARY_PATH','')
    env=base.launch_env(env)  # I79: PTX JIT stays enabled
    stop=threading.Event()
    task=threading.Thread(target=monitor,args=(stop,PROBE/'memory.csv'))
    before=fields(CG/'memory.events')
    task.start()
    try:
        log=base.run(PROBE/'native',args,env,1800)
        expected=base.roster(SRC/'particles.star')
        assert 'Expectation iteration 2' in log and base.roster(PROBE/'native/run_it002_data.star')==expected
        for k in (1,2,3):
            for h in (1,2):
                base.header_map(PROBE/'native'/f'run_it002_half{h}_body{k:03d}_unfil.mrc')
        print('I62_J2_FRONTIER_PASS',flush=True)
    finally:
        stop.set(); task.join()
        after=fields(CG/'memory.events')
        base.save(PROBE/'memory-events-delta.json',{k:after[k]-v for k,v in before.items()})


if __name__=='__main__':
    main()
