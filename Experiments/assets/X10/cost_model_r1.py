#!/usr/bin/env python3
"""X10 runtime budget and 10x projection, ROUND-1 CALIBRATION (planning estimate, NOT a measured result).

Copy of cost_model.py with the factors measured in EXP-X10-WP1 (2026-12-04): H7_R bounded by the MPS run
(-20% on BG it3-17 with one shared context; H7-S1 deferral gave 0), H8 measured (-2.2% loop), H9 rejected
(BP_SPEEDUP 1.0), I38-S1 measured (fine 1.25x, wavg 1.13x, coarse v3 already packed -> 1.16x on the projection share).

Measured inputs: EXP-X10-PROFILE (v7 head opt/int3 @ a2456f26, build builds/BP8, RTX 2000 Ada 8 GB, n3/j4).
Every per-issue factor below is an ASSUMPTION (conservative / moderate / optimistic) and is labelled as such.
Loop phases are modelled as  T_new = max(GPU floor, host path):
  host path  = T_now * (1 - r)              r = share of the per-particle host critical path an issue removes
  GPU floor  = busy_union * floor_factor    busy_union = measured kernel+copy union during the phase
Serial (non-particle-loop) buckets scale by a factor directly.  Run: python3 cost_model.py
"""
BASELINE_V1 = 601.0          # pinned FIX-BG-L3 baseline (v1), POL-GATES / 07-Handoff-10x
SCEN = ('conservative', 'moderate', 'optimistic')

# ---------------- FIX-BG-L3 measured buckets (runs/X10/prof/timers, 140.6 s; untraced j4 run 139.4 s) -------------
BG = {  # name: (seconds, kind, gpu_busy_fraction or None)
    'startup (read 4501 particles, it000)': (7.20, 'serial', None),
    'E: expectationSetup (ref pad+FFT, malloc_trim)': (5.89, 'serial', None),
    'E: calculateExpectedAngularErrors': (2.24, 'serial', None),
    'E: updateAngularSampling + bcast': (1.54, 'serial', None),
    'E: device bundle setup': (0.81, 'serial', None),
    'E: rest (post-loop BP fetch, teardown)': (3.92, 'serial', None),
    'loop it1 (--firstiter_cc)': (4.97, 'loop', 0.58),
    'loop it2 (broad posterior)': (13.73, 'loop', 0.80),
    'loop it3-20 (orders 2-7)': (64.42, 'loop', 0.48),
    'M-step (reconstruct, flatten)': (16.71, 'serial', None),
    'writeOutput': (4.86, 'serial', None),
    'other inter-iteration': (2.40, 'serial', None),
    'final iteration: loop': (6.50, 'loop', 0.67),
    'final iteration: serial': (5.40, 'serial', None),
}
# Kernel-time shares on BG follower 1 (CUPTI kernel sums, runs/X10/prof/nsys busy_both.txt): used only for floor scaling.
BG_KSHARE = {'bp': 0.26, 'projection': 0.344, 'cc': 0.045, 'tiny': 0.20}
BG['loop it1 (--firstiter_cc)'] = BG['loop it1 (--firstiter_cc)'] + ({'bp': 0.0, 'projection': 0.1, 'cc': 0.6, 'tiny': 0.2},)
COPY_SHARE_OF_BUSY = 0.25    # MEASURED whole run: copy+memset union adds 15.3 s to a 45.1 s kernel union (60.4 s)

# ---------------- per-issue ASSUMPTIONS (conservative, moderate, optimistic) ----------------------------------------
H7_R = (0.0, 0.15, 0.25)           # R1: S1 deferral 0; MPS (one context) bound -20% of host-bound loop; opt. = MPS + fewer ops
H7_COPY_REMOVED = (0.5, 0.8, 0.9)  # share of copy busy time removed (image round trips; raw image upload remains)
H7_TINY_CUT = (0.0, 0.5, 0.7)      # share of tiny-kernel (<10 us) GPU time removed by batching
H8_R = (0.015, 0.022, 0.03)        # R1 MEASURED: lazy reclaim -2.2% loop it2-20 (half assumed to overlap H7)
BP_SPEEDUP = (1.0, 1.0, 1.0)       # R1 MEASURED: H9 rejected (replay 0.99x TRPV5, 0.37x RE2)
TEX_SPEEDUP = (1.12, 1.16, 1.18)   # R1 MEASURED: fine 1.25x, wavg 1.13x, coarse v3 1.0x -> 1.16x on the projection share
CC_SPEEDUP = (1.0, 3.0, 4.0)       # A9 CC kernel time vs unbatched diff2_CC_coarse
GPU_BOUND = 0.85                   # busy union at/above which a phase is treated as GPU-bound
W_KERNEL = 0.5                     # share of saved kernel time that shortens a host-bound phase (ASSUMPTION)
I49 = {  # bucket: remaining fraction after GPU-resident M-step / reference build / async write (cons, mod, opt)
    'M-step (reconstruct, flatten)': (0.5, 0.2, 0.08),
    'E: expectationSetup (ref pad+FFT, malloc_trim)': (0.7, 0.35, 0.15),
    'E: rest (post-loop BP fetch, teardown)': (0.9, 0.6, 0.4),
    'writeOutput': (1.0, 0.5, 0.2),
    'final iteration: serial': (0.8, 0.5, 0.3),
}

def project(buckets, kshare, i, enabled):
    out = {}
    for name, spec in buckets.items():
        t, kind, busy = spec[:3]
        ks = spec[3] if len(spec) > 3 else kshare
        if kind == 'serial':
            f = I49[name][i] if ('I49' in enabled and name in I49) else 1.0
            out[name] = t * f
            continue
        r = 0.0
        if 'H7' in enabled: r = H7_R[i]
        if 'H8' in enabled: r = 1 - (1 - r) * (1 - (H8_R[i] / 2 if 'H7' in enabled else H8_R[i]))
        host = t * (1 - r)
        busy_s = t * busy
        ff = 1.0
        if 'H7' in enabled:
            ff -= COPY_SHARE_OF_BUSY * H7_COPY_REMOVED[i]
            ff -= (1 - COPY_SHARE_OF_BUSY) * ks['tiny'] * H7_TINY_CUT[i]
        k = 1 - COPY_SHARE_OF_BUSY  # kernel part of busy union
        if 'H9' in enabled: ff -= k * ks['bp'] * (1 - 1 / BP_SPEEDUP[i])
        if 'I38' in enabled: ff -= k * ks['projection'] * (1 - 1 / TEX_SPEEDUP[i])
        if 'A9' in enabled and 'it1' in name: ff -= k * ks['cc'] * (1 - 1 / CC_SPEEDUP[i])
        floor = busy_s * ff
        # Kernel-side savings also shorten the host path, because worker threads wait on their own kernels.
        # ASSUMPTION: W_KERNEL of the saved kernel time comes off the host path (copies excluded).
        kern_saved = 0.0
        if 'H9' in enabled: kern_saved += k * ks['bp'] * (1 - 1 / BP_SPEEDUP[i])
        if 'I38' in enabled: kern_saved += k * ks['projection'] * (1 - 1 / TEX_SPEEDUP[i])
        if 'A9' in enabled and 'it1' in name: kern_saved += k * ks['cc'] * (1 - 1 / CC_SPEEDUP[i])
        if busy >= GPU_BOUND:   # GPU-saturated phase: threads wait on the GPU, wall scales with the floor
            out[name] = t * ff
            continue
        host -= W_KERNEL * busy_s * kern_saved
        out[name] = max(floor, host)
    return out

def report(label, buckets, kshare, base_wall):
    now = sum(v[0] for v in buckets.values())
    print(f"\n=== {label}: today {now:.1f} s ({BASELINE_V1/now:.2f}x vs {BASELINE_V1:.0f} s); 10x target {BASELINE_V1/10:.1f} s")
    ladders = [('H7',), ('H7', 'H8'), ('H7', 'H8', 'I49'), ('H7', 'H8', 'I49', 'A9'),
               ('H7', 'H8', 'I49', 'A9', 'H9'), ('H7', 'H8', 'I49', 'A9', 'H9', 'I38'), ('I49',), ('H9', 'I38', 'A9')]
    for en in ladders:
        vals = [sum(project(buckets, kshare, i, set(en)).values()) for i in range(3)]
        print(f"  {'+'.join(en):28s} " + '  '.join(f"{s[:4]} {v:6.1f} s ({BASELINE_V1/v:4.1f}x)" for s, v in zip(SCEN, vals)))
    full = set(ladders[5])
    print("  where the time goes after the full portfolio (moderate):")
    res = project(buckets, kshare, 1, full)
    tot = sum(res.values())
    for name, v in sorted(res.items(), key=lambda x: -x[1]):
        print(f"    {v:6.1f} s {100*v/tot:5.1f}%  {name}   (today {buckets[name][0]:.1f})")

report('FIX-BG-L3 (v7, X10 timers run)', BG, BG_KSHARE, 140.6)
print("\n  standalone and incremental savings on BG (s; conservative / moderate / optimistic):")
now = sum(v[0] for v in BG.values())
prev = None
order = ['H7', 'I49', 'H8', 'A9', 'H9', 'I38']
for j, iss in enumerate(order):
    alone = [now - sum(project(BG, BG_KSHARE, i, {iss}).values()) for i in range(3)]
    cum = [now - sum(project(BG, BG_KSHARE, i, set(order[:j + 1])).values()) for i in range(3)]
    inc = [c - (p if prev else 0) for c, p in zip(cum, prev or [0, 0, 0])]
    prev = cum
    print(f"    {iss:4s} alone " + ' / '.join(f'{v:5.1f}' for v in alone) + "    incremental in this order " + ' / '.join(f'{v:5.1f}' for v in inc))


# ---------------- FIX-TRPV5-50K (v7 runs/EMPIAR-10256/bp8-50k-r1, 1702.2 s) ----------------------------------------
# busy = two-follower GPU busy union. MEASURED: it1 (saturated by diff2_CC_coarse), order 2 (rank-1 busy 24%/20% x 1.70,
# the BG union/single-rank ratio), order 3 (0.58, nsys4 it6), order 6 (0.88, EXP-H6-BP8).
# ASSUMED (unmeasured): order 4 = 0.5, order 5 = 0.7, final joined = 0.88. M-step/writes (18.7 s) stay inside the walls.
TRPV5_O3_BUSY = 0.58           # MEASURED: it6 loop, two-follower busy union 44.8 of 77.2 s (runs/X10/trpv5g/nsys4)
TRPV5_GLOBAL_KS = {'bp': 0.21, 'projection': 0.30, 'cc': 0.0, 'tiny': 0.15}   # it2 rank-1 kernel sums
TRPV5_LOCAL_KS = {'bp': 0.52, 'projection': 0.35, 'cc': 0.0, 'tiny': 0.05}    # order-6 kernel time (EXP-H6-BP8)
def trpv5(o3_busy):
    return {
        'startup': (4.7, 'serial', None),
        'it1 (CC, GPU-saturated)': (177.0, 'loop', 1.00, {'bp': 0.0, 'projection': 0.0, 'cc': 0.97, 'tiny': 0.02}),
        'order 2 it2-5 (global)': (181.0, 'loop', 0.38, TRPV5_GLOBAL_KS),
        'order 3 (global)': (481.0, 'loop', o3_busy, {'bp': 0.09, 'projection': 0.30, 'cc': 0.0, 'tiny': 0.15}),  # it6 kernel sums: fine 27%, BP 9%, sort 9%
        'order 4 (local)': (98.1, 'loop', 0.50, TRPV5_LOCAL_KS),
        'order 5 (local)': (177.2, 'loop', 0.70, TRPV5_LOCAL_KS),
        'order 6 (local)': (358.1, 'loop', 0.88, TRPV5_LOCAL_KS),
        'final joined': (225.1, 'loop', 0.88, TRPV5_LOCAL_KS),
    }
import os
_o3 = float(os.environ.get('TRPV5_O3_BUSY', TRPV5_O3_BUSY))
TR = trpv5(_o3)
now_tr = sum(v[0] for v in TR.values())
print(f"\n=== FIX-TRPV5-50K (v7): today {now_tr:.1f} s; order-3 busy used {_o3:.2f}")
for en in [('H7',), ('A9',), ('H9',), ('I38',), ('H9', 'I38'), ('H7', 'H8', 'I49', 'A9', 'H9', 'I38')]:
    vals = [sum(project(TR, BG_KSHARE, i, set(en)).values()) for i in range(3)]
    print(f"  {'+'.join(en):28s} " + '  '.join(f"{sc[:4]} {v:7.1f} s ({100*(v/now_tr-1):+5.1f}%)" for sc, v in zip(SCEN, vals)))
