#!/usr/bin/env python3
"""Summarize H5 paired selector receipts, not GPU/launcher wall."""
import json
from pathlib import Path
from statistics import median
import sys


def extract(path, label, n):
    data=path.read_text().splitlines()
    records=[l.split()[1:] for l in data if l.startswith(label+' ')]
    if len(records)!=n or not data[-1].endswith('_PASS'):
        raise ValueError(path)
    return records


def main():
    screen, candidate=map(Path,sys.argv[1:])
    rows=[]
    for sym in ('C1','D2'):
        for order in (7,8,9):
            p=f'{sym}-{order}'
            f=screen/(p+'.txt')
            lines=f.read_text().splitlines()
            _,_,_,dirs,blocks,_,_,_,_,_=lines[0].split()
            _,calls,falls,_,kept=lines[1].split()
            a={mode:{} for mode in range(3)}
            for i,mode,t in extract(f,'TIME',21): a[int(mode)][int(i)]=float(t)
            share=[1-a[2][i]/a[1][i] for i in range(7)]
            scratch=[1-a[1][i]/a[0][i] for i in range(7)]
            c={name:[] for name in ('stock','off','on')}
            for idx in (1,2,3):
                for arm,v in c.items():
                    rec=extract(candidate/f'{p}-{idx}-{arm}.txt','REAL_TIME',7)
                    v.append(median(float(t) for _,t in rec))
            vs_stock=[1-b/s for b,s in zip(c['on'],c['stock'])]
            vs_off=[1-b/s for b,s in zip(c['on'],c['off'])]
            rows.append(dict(sym=sym,order=order,screen_calls=int(calls),empty_controls=int(falls),
                directions=int(dirs), blocks=int(blocks), avg_bb1_blocks_kept=int(kept)/256,
                screen_traversal_saving=median(share),screen_traversal_range=[min(share),max(share)],
                screen_lazy_scratch_saving=median(scratch),screen_us=[median(a[i].values()) for i in range(3)],
                candidate_us={k:median(v) for k,v in c.items()},
                matched_gain_vs_stock=median(vs_stock),matched_range_vs_stock=[min(vs_stock),max(vs_stock)],
                matched_gain_vs_switch_off=median(vs_off)))
    print(json.dumps(rows,indent=2))

if __name__=='__main__': main()
