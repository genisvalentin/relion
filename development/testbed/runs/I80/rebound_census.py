#!/usr/bin/env python3
"""I80 step 1: rebound census on saved native auto-refine logs (no new runs).

For every log: the per-update working resolution and RELION's logged resolution counter ("no gain for N iter"),
replayed two ways from the logged resolutions:
  native   = gain if 1/res_new > 1/res_prev + 0.0001 (stock comparison with the previous update)
  vs-best  = gain if 1/res_new > 1/best_so_far + 0.0001 (RELION_RESOL_GAIN_VS_BEST=1, D2 slice 1)
A rebound event is an update where native counts a gain and vs-best does not (the resolution only returned towards
an earlier best), i.e. where the native counter was reset by noise. The script checks that the native replay
reproduces the logged counter before reporting anything.
usage: rebound_census.py OUT.json LOG [LOG ...]
"""
import json, re, sys
RES = re.compile(r'Auto-refine: Resolution= ([0-9.]+) \(no gain for (\d+) iter\)')
ORD = re.compile(r'Auto-refine: Angular step= ([0-9.]+) degrees; will use translations of ([0-9.]+)|currently: order (\d+)')
HP = re.compile(r'OrientationalSampling= ([0-9.]+) NrOrientations')
out = {}
for log in sys.argv[2:]:
    txt = open(log, errors='replace').read()
    seq = [(float(r), int(n)) for r, n in RES.findall(txt)]
    steps = [float(x) for x in HP.findall(txt)]
    nat = best = None
    cn = cb = 0
    rows, ok, events = [], True, []
    for k, (r, logged) in enumerate(seq):
        inv = 1. / r
        if k == 0:
            cn = cb = 0
            best = inv
        else:
            gn = inv > prev + 0.0001
            gb = inv > best + 0.0001
            cn = 0 if gn else cn + 1
            cb = 0 if gb else cb + 1
            if gn and not gb:
                events.append(k + 1)
            best = max(best, inv)
        prev = inv
        ok &= (cn == logged)
        rows.append(dict(update=k + 1, res=r, logged=logged, native=cn, vs_best=cb))
    out[log] = dict(updates=len(seq), native_replay_matches_log=ok, rebound_updates=events, rows=rows,
                    sampling_steps=steps)
    print(f"{log}: updates {len(seq)}, native replay {'matches' if ok else 'DIFFERS'}, rebound updates {events}")
    for x in rows:
        if x['native'] != x['vs_best']:
            print('   ', x)
json.dump(out, open(sys.argv[1], 'w'), indent=1)
