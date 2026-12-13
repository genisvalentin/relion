"""Acquire both fixed subsets, then serialize CUDA baselines."""
from pathlib import Path
from concurrent.futures import ThreadPoolExecutor
import os, subprocess, sys
ROOT=Path(__file__).resolve().parents[2]
B=ROOT/'runs/30k-baselines'
ENV=os.environ | {'PYTHONPATH':str(ROOT/'runs/A1/pydeps')}
IDS=('10028','10097')
def prepare(i):
    log=ROOT/f'runs/EMPIAR-{i}/acquire-30k.log'
    with log.open('ab') as f:
        return subprocess.run([sys.executable,str(B/'prepare.py'),i],cwd=ROOT,env=ENV,stdout=f,stderr=subprocess.STDOUT).returncode

def main():
    with ThreadPoolExecutor(2) as ex: outcomes=dict(zip(IDS,ex.map(prepare,IDS)))
    rc=0
    for i,code in outcomes.items():
        print(i,'acquisition exit',code,flush=True)
        if code: rc=1;continue
        code=subprocess.run(['bash',str(B/'baseline.sh'),i,'baseline-30k-r1'],cwd=ROOT,env=ENV).returncode
        print(i,'baseline exit',code,flush=True)
        if code: rc=1
        else: print((ROOT/f'runs/EMPIAR-{i}/baseline-30k-r1/verified.txt').read_text(),flush=True)
    return rc
if __name__=='__main__': raise SystemExit(main())
