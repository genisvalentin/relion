#!/usr/bin/env python3
"""I63 multi-body stage/dispatch census on FIX-RIB-MB6K (288 px, 6k particles, three bodies), native n3/j2 layout.

usage: census.py OUT [--points U1,U7,U10,J12 (v3) | U1,U7,U12,J14 (FIX_RIB_VERSION=v2)] [--arms P,C,T] [--verify-only]
(OUT is runs/I63/<name> or runs/I77/<name>; an arm label may carry a repeat suffix, e.g. --arms P.1,H.1,H.2,P.2)

Capture points (native-a trajectory of the v2 restart, runs/I62/baseline-288-r2, same schedule as the v1 trajectory of
EXP-I62-BASELINE-288; one update each, native launcher argv with only --o / --continue / --auto_iter_max changed):
  U1  update 1 from the frozen consensus restart (consensus/run_it002): all three bodies active
  U7  update 7 from native-a run_it006: SSU head fixed, LSU + SSU body active
  U12 update 12 from native-a run_it011: SSU body and head fixed, LSU active
  J14 joined Nyquist pass from native-a run_it013 (RELION_TEST_REPLAY_FINAL=1): all three bodies active again
Arms:
  P  builds/V11-Ada (5897ed9d), no diagnostics: the uninstrumented wall reference
  C  builds/I63Census, RELION_I63_CENSUS=1 + RELION_MSTEP_TIMERS=1 + RELION_H8_LOCKSTATS=1 + RELION_H8_MEMPROBE=1
  T  builds/I63Census, RELION_NVTX_STAGES=1 under nsys -t cuda,nvtx on both followers (trace; wall not comparable)
  H  builds/V11-Ada with RELION_H10_TURNS=0: H10 turn-policy screen owned by I77 (not run in the I63 census)
  NT/HT  builds/V11-Ada + RELION_NVTX_STAGES=1 under nsys, default turns / turns off (I77 traced pair)
  S/F/K/FH  builds/I66: RELION_I66_BODYPRIOR=0 (stock), default (fast), =2 (per-call check), fast + RELION_H10_TURNS=0
  M/M0/MT/MF/MR/MK/MC  builds/INT14 (v12 + I66 + I77 + I78 + I67): all on, all off, turns on, stock leader FSC,
         stock reference preparation, all checks, I78 + I67 checks
I79: PTX JIT stays enabled; any I49 CPU-fallback line in run.log makes the arm invalid.
Every arm runs with the same MPI layout (mpirun -n 3, --j 2, one GPU, no MPS), its own TMPDIR, runmon.csv and the
per-rank memory sampler memmon.csv. Launch from the testbed root under the bench lock and gpu_lock.sh.
Disk rule: each finished run is swept with tools/clean_runs.py (maps, iteration STARs, tmp/; traced arms keep the
sqlite export for the campaign's trace analysis); KEEP_OUTPUTS=1 keeps everything. A run refuses to start with
less than 40 GB free.
"""
import argparse, hashlib, json, os, re, shutil, signal, subprocess, sys, time
from pathlib import Path

T = Path('/opt/relion-opt-tools/testbed')
# FIX_RIB_VERSION (not a RELION_* variable): v3 (default since 2026-12-09) = the user's new body masks
# (runs/I62/fixture-288-r2, rebuild288_v3.py -> baseline-288-r3, consensus restart reused from v2); v2 = old masks
# (fixture-288-r1, baseline-288-r2), only to reproduce recorded v2 campaigns. v1/v2/v3 numbers are not comparable.
FIX_RIB_VERSION = os.environ.get('FIX_RIB_VERSION', 'v3')
assert FIX_RIB_VERSION in ('v2', 'v3'), FIX_RIB_VERSION
FIX = T / ('runs/I62/fixture-288-r2' if FIX_RIB_VERSION == 'v3' else 'runs/I62/fixture-288-r1')
CAMP = T / ('runs/I62/baseline-288-r3' if FIX_RIB_VERSION == 'v3' else 'runs/I62/baseline-288-r2')
NAT = CAMP / 'native-a'
RESTART = T / 'runs/I62/baseline-288-r2/consensus/run_it002_optimiser.star'
NSYS = '/opt/cuda/current/bin/nsys'
BUILDS = {'V11-Ada': ('5897ed9d0039444a38ad37890d32153539950e64', None),
          'I63Census': (None, None)}
POINTS_V2 = {
    'U1': dict(cont=RESTART, it=1, active=3, final=False, limit=900),
    'U7': dict(cont=NAT / 'run_it006_optimiser.star', it=7, active=2, final=False, limit=900),
    'U12': dict(cont=NAT / 'run_it011_optimiser.star', it=12, active=1, final=False, limit=1500),
    'J14': dict(cont=NAT / 'run_it013_optimiser.star', it=14, active=3, final=True, limit=3600),
}
# v3 native-a trajectory (runs/I62/baseline-288-r3/structure.json): SSU head fixed from update 6, SSU body too from 9,
# joined Nyquist pass at 12 (from it011). Kept checkpoints: it005/006/008/009/011 (checkpoints.json).
POINTS_V3 = {
    'U1': dict(cont=RESTART, it=1, active=3, final=False, limit=900),
    'U7': dict(cont=NAT / 'run_it006_optimiser.star', it=7, active=2, final=False, limit=900),
    'U10': dict(cont=NAT / 'run_it009_optimiser.star', it=10, active=1, final=False, limit=1500),
    'J12': dict(cont=NAT / 'run_it011_optimiser.star', it=12, active=3, final=True, limit=3600),
}
POINTS = POINTS_V3 if FIX_RIB_VERSION == 'v3' else POINTS_V2
ARMS = {
    'P': dict(build='V11-Ada', env={}),
    'C': dict(build='I63Census', env={'RELION_I63_CENSUS': '1', 'RELION_MSTEP_TIMERS': '1', 'RELION_H8_LOCKSTATS': '1',
                                      'RELION_H8_MEMPROBE': '1'}),
    'T': dict(build='I63Census', env={'RELION_NVTX_STAGES': '1'}),
    # I77 screen (not part of the I63 census): the same native binary with H10 GPU turns off
    'H': dict(build='V11-Ada', env={'RELION_H10_TURNS': '0'}),
    # I77 traced pair: native binary under nsys -t cuda,nvtx, default turns (NT) and turns off (HT)
    'NT': dict(build='V11-Ada', env={'RELION_NVTX_STAGES': '1'}),
    'HT': dict(build='V11-Ada', env={'RELION_NVTX_STAGES': '1', 'RELION_H10_TURNS': '0'}),
    # I66 (wp/I66-body-prior): same binary, stock body-prior loop (S), fast path (F, default), per-call check (K),
    # fast path with H10 turns off (FH, I77 on top of I66)
    'S': dict(build='I66', env={'RELION_I66_BODYPRIOR': '0'}),
    'F': dict(build='I66', env={}),
    'K': dict(build='I66', env={'RELION_I66_BODYPRIOR': '2'}),
    'FH': dict(build='I66', env={'RELION_H10_TURNS': '0'}),
    # opt/int14 = v12 + I66 + I77 + I78 + I67: all on (M), all off = v12 behaviour (M0), H10 turns back on (MT, I77 off),
    # stock leader FSC (MF, I78 off), stock reference preparation (MR, I67 off), all per-call checks (MK), and the
    # I78 + I67 checks only (MC)
    'M': dict(build='INT14', env={}),
    'M0': dict(build='INT14', env={'RELION_I66_BODYPRIOR': '0', 'RELION_H10_TURNS': '2', 'RELION_I78_FSC': '0',
                                   'RELION_I67_REFPREP': '0'}),
    'MT': dict(build='INT14', env={'RELION_H10_TURNS': '2'}),
    'MF': dict(build='INT14', env={'RELION_I78_FSC': '0'}),
    'MR': dict(build='INT14', env={'RELION_I67_REFPREP': '0'}),
    'MK': dict(build='INT14', env={'RELION_I66_BODYPRIOR': '2', 'RELION_I78_FSC': '2', 'RELION_I67_REFPREP': '2'}),
    'MC': dict(build='INT14', env={'RELION_I78_FSC': '2', 'RELION_I67_REFPREP': '2'}),
    # INT14 diagnostics: per-stage host timers and serial-phase timers (wall not comparable with M)
    'MD': dict(build='INT14', env={'RELION_STAGE_TIMERS': '1', 'RELION_MSTEP_TIMERS': '1'}),
    # I71 --j sweep on INT14 (all on) and on the v12-equivalent arm (all off)
    'Mj4': dict(build='INT14', env={}, j=4),
    'Mj6': dict(build='INT14', env={}, j=6),
    'Mj8': dict(build='INT14', env={}, j=8),
    'M0j4': dict(build='INT14', env={'RELION_I66_BODYPRIOR': '0', 'RELION_H10_TURNS': '2', 'RELION_I78_FSC': '0',
                                     'RELION_I67_REFPREP': '0'}, j=4),
    # opt/int15 = opt/int14 + I72-H1 (host masked subtraction): all on (N), I72-H1 off (NH), I72-H1 check (NK)
    'N': dict(build='INT15', env={}),
    'NH': dict(build='INT15', env={'RELION_I72_HOSTSUB': '0'}),
    'NK': dict(build='INT15', env={'RELION_I72_HOSTSUB': '2'}),
    'ND': dict(build='INT15', env={'RELION_STAGE_TIMERS': '1', 'RELION_MSTEP_TIMERS': '1'}),
    'NDj6': dict(build='INT15', env={'RELION_STAGE_TIMERS': '1', 'RELION_MSTEP_TIMERS': '1'}, j=6),
    'NDH': dict(build='INT15', env={'RELION_STAGE_TIMERS': '1', 'RELION_MSTEP_TIMERS': '1', 'RELION_I72_HOSTSUB': '0'}),
    # INT15 traced (nsys -t cuda,nvtx on both followers; wall not comparable)
    'NX': dict(build='INT15', env={'RELION_NVTX_STAGES': '1'}),
    # opt/int16 = opt/int15 + I78-S2 (deferred per-body barrier, threaded follower COM translation):
    # all on (O), slice 1 only (O3, RELION_I78_FSC=3), I78 check incl. translation (OK), timers (OD), j6 variants
    'O': dict(build='INT16', env={}),
    'O3': dict(build='INT16', env={'RELION_I78_FSC': '3'}),
    'OK': dict(build='INT16', env={'RELION_I78_FSC': '2'}),
    'OD': dict(build='INT16', env={'RELION_STAGE_TIMERS': '1', 'RELION_MSTEP_TIMERS': '1'}),
    'Oj6': dict(build='INT16', env={}, j=6),
    'O3j6': dict(build='INT16', env={'RELION_I78_FSC': '3'}, j=6),
    # INT16 I72-H1 (per-radius soft-mask tables): off (OH) and same-call check (OK72)
    'OH': dict(build='INT16', env={'RELION_I72_HOSTSUB': '0'}),
    'OK72': dict(build='INT16', env={'RELION_I72_HOSTSUB': '2'}),
    'ODH': dict(build='INT16', env={'RELION_STAGE_TIMERS': '1', 'RELION_MSTEP_TIMERS': '1', 'RELION_I72_HOSTSUB': '0'}),
    # I64 back-projection dispatch screen on INT16 (not bitwise: atomic order changes): BB7 tiled kernel instead of
    # BP8 (OB7), BP8 without orientation-range split (OS1), BP8 with the pre-H13 split policy (OSP)
    'OB7': dict(build='INT16', env={'RELION_BP8': '0'}),
    'OS1': dict(build='INT16', env={'RELION_BP8_SPLIT': '1'}),
    'OSP': dict(build='INT16', env={'RELION_H13_BP8POLICY': '0'}),
    # I64 correctness: the upstream one-block-per-orientation back-projection kernel on INT16 (maps compared with
    # KEEP_OUTPUTS=1 against an O/O repeat as the atomic-order floor)
    'OBO': dict(build='INT16', env={'RELION_BP_IMPL': 'orig'}),
    # I64: the tiled BB7 kernel without warp aggregation (per-pixel atomics), i.e. the K2 scalar tiled scatter
    'OTS': dict(build='INT16', env={'RELION_BP8': '0', 'RELION_BB7_BPAGG': '0'}),
    # I64: BP8 and the upstream kernel with CUDA_LAUNCH_BLOCKING=1 (every launch synchronous: tests whether the
    # BP8-vs-upstream map difference needs asynchronous overlap, i.e. a stream race, or is in the kernels themselves)
    'OLB': dict(build='INT16', env={'CUDA_LAUNCH_BLOCKING': '1'}),
    'OBOLB': dict(build='INT16', env={'RELION_BP_IMPL': 'orig', 'CUDA_LAUNCH_BLOCKING': '1'}),
    # I86-S1 (wp/I86-sig-orient = opt/int16 + significant-orientation compaction before wavg/BP): on (Q), off (Q0),
    # counters on/off (QS/QS0, computation as Q/Q0), timers (QD)
    'Q': dict(build='I86', env={}),
    'Q0': dict(build='I86', env={'RELION_I86_COMPACT': '0'}),
    'QS': dict(build='I86', env={'RELION_I86_STATS': '1'}),
    'QS0': dict(build='I86', env={'RELION_I86_STATS': '1', 'RELION_I86_COMPACT': '0'}),
    'QD': dict(build='I86', env={'RELION_STAGE_TIMERS': '1', 'RELION_MSTEP_TIMERS': '1'}),
    # ncu on follower rank 1 (diagnostic; NCU_K kernel regex, NCU_SKIP, NCU_N from the launching environment)
    'QN': dict(build='I86', env={}),
    # I86-S2 (wp/I86-shift-tables = opt/int16 + per-image translated-image tables for the wavg/BP8 pair loops): on (S2),
    # stock kernels in the same binary (S20), check mode (S2C: consumers also evaluate translatePixel, bitwise count)
    'S2': dict(build='I86b', env={}),
    'S20': dict(build='I86b', env={'RELION_I86_TAB': '0'}),
    'S2C': dict(build='I86b', env={'RELION_I86_TAB': '2'}),
    # I86-S2 ncu on follower rank 1 (same wrapper as QN: NCU_K / NCU_SKIP / NCU_N from the launching environment)
    'S2N': dict(build='I86b', env={}),
    # I86-S2 + BP8 table loads four pairs ahead (builds/I86c): on (S2B), check mode (S2BC)
    'S2B': dict(build='I86c', env={}),
    'S2BC': dict(build='I86c', env={'RELION_I86_TAB': '2'}),
    # opt/int17 integration smoke: default (N17) and I86 table check mode (N17C)
    'N17': dict(build='INT17', env={}),
    'N17C': dict(build='INT17', env={'RELION_I86_TAB': '2'}),
    # opt/int18 integration smoke: default (N18) and table + group check modes (N18C)
    'N18': dict(build='INT18', env={}),
    'N18C': dict(build='INT18', env={'RELION_I86_TAB': '2', 'RELION_I86_WGRP_CHECK': '1'}),
    # opt/int18 J14 kernel profile: ncu on follower rank 1 (same wrapper as QN / S2N)
    'N18N': dict(build='INT18', env={}),
    # I86 slice 3 (wp/I86-bp8-runs, builds/I86d = opt/int17 + BP8 per-orientation pair offsets): default, table check mode
    'S3': dict(build='I86d', env={}),
    'S3C': dict(build='I86d', env={'RELION_I86_TAB': '2'}),
    # I86 slice 4 (wp/I86-wavg-group, builds/I86e = guard a9e71d1c + grouped wavg): group of 4 (default), checks
    # (table + grouped-vs-per-orientation bitwise), grouping off in the same build, group of 8
    'S4': dict(build='I86e', env={}),
    'S4C': dict(build='I86e', env={'RELION_I86_TAB': '2', 'RELION_I86_WGRP_CHECK': '1'}),
    'S40': dict(build='I86e', env={'RELION_I86_WGRP': '0'}),
    'S4G8': dict(build='I86e', env={'RELION_I86_WGRP': '8'}),
    'S4G8C': dict(build='I86e', env={'RELION_I86_WGRP': '8', 'RELION_I86_TAB': '2', 'RELION_I86_WGRP_CHECK': '1'}),
    # I86 slice 5 (wp/I86-bp8-occ, builds/I86g = opt/int18 + run-time BP8 variants, RELION_I86_BP8V): two cells (S5,
    # default, SASS-identical to INT18), one cell (S5C1), two cells capped at 96 registers (S5C2B5), one cell at 48 (S5C1B10)
    'S5': dict(build='I86g', env={}),
    'S5C1': dict(build='I86g', env={'RELION_I86_BP8V': 'c1'}),
    'S5C2B5': dict(build='I86g', env={'RELION_I86_BP8V': 'c2b5'}),
    'S5C1B10': dict(build='I86g', env={'RELION_I86_BP8V': 'c1b10'}),
    # I86 slice 6 (wp/I86-bp8-col, builds/I86h = opt/int18 + BP8 per-thread translated column, RELION_I86_BP8COL): off
    # (S6, = INT18 path), column (S6COL), column + packed pairs (S6COLP); check modes compare the column bitwise with the
    # table (S6COLC, S6COLPC; RELION_I86_TAB=2 also keeps the table and grouped-wavg checks of INT18)
    'S6': dict(build='I86h', env={}),
    'S6COL': dict(build='I86h', env={'RELION_I86_BP8COL': '1'}),
    'S6COLP': dict(build='I86h', env={'RELION_I86_BP8COL': '2'}),
    'S6COLC': dict(build='I86h', env={'RELION_I86_BP8COL': '1', 'RELION_I86_TAB': '2', 'RELION_I86_WGRP_CHECK': '1'}),
    'S6COLPC': dict(build='I86h', env={'RELION_I86_BP8COL': '2', 'RELION_I86_TAB': '2', 'RELION_I86_WGRP_CHECK': '1'}),
    # opt/int19 integration smoke: default (N19) and table + column + group check modes (N19C)
    'N19': dict(build='INT19', env={}),
    'N19C': dict(build='INT19', env={'RELION_I86_TAB': '2', 'RELION_I86_WGRP_CHECK': '1'}),
    # capture of back-projection calls on INT18 (same dump code as OCAP; CAP_AT / CAP_N / CAP_STEP from the environment)
    'N18CAP': dict(build='INT18', env={}),
    # I72-G1: other-body sum on the GPU (builds/I72g): default, host producer (stock), per-call comparison, stage timers
    'G72': dict(build='I72g', env={'RELION_I72_DEV': '1'}),   # G1 + G2 (explicit since G2 became opt-in)
    'G72H': dict(build='I72g', env={'RELION_I72_GPU': '0'}),
    'G72C': dict(build='I72g', env={'RELION_I72_GPU': '2'}),
    'G72T': dict(build='I72g', env={'RELION_STAGE_TIMERS': '1', 'RELION_I72_DEV': '1'}),
    'G72HT': dict(build='I72g', env={'RELION_I72_GPU': '0', 'RELION_STAGE_TIMERS': '1'}),
    'G72D': dict(build='I72gd', env={'RELION_I72_GPU': '3'}),   # diagnosis: per-body projection vs host (no gate)
    'G72DC': dict(build='I72g', env={'RELION_I72_DEV': '2'}),   # G2 device tail vs host tail on the same G1 sum
    'G72G1': dict(build='I72g', env={'RELION_I72_DEV': '0'}),   # G1 only (sum on the GPU, host tail)
    # I91: only the K1 projector copy (builds/I91) against opt/int19, both with the H8 memory probe
    'I91': dict(build='I91', env={'RELION_H8_MEMPROBE': '1'}),
    'I91R': dict(build='INT19', env={'RELION_H8_MEMPROBE': '1'}),
    # INT20 (opt/int20): default; checks (I86 table + wavg group, I72 device tail); I72-G1 sum check (host tail)
    'N20': dict(build='INT20', env={}),
    'N21': dict(build='INT21', env={}),
    'P93': dict(build='I93b', env={}),   # I93 P1: BP8 active-pixel list on (default)
    'P93X': dict(build='I93b', env={'RELION_I93_ACTPX': '0'}),   # I93 P1 opt-out
    'V93': dict(build='I93c', env={}),   # I93 V1: row-packed symmetrise/reconstruct transfers (default)
    'V93X': dict(build='I93c', env={'RELION_I93_VOLPACK': '0'}),   # I93 V1 opt-out
    'F93': dict(build='I93e', env={}),   # I93 candidate: S1 + S2 + S4 + V1 on opt/int21 (default)
    'F93C': dict(build='I93e', env={'RELION_I93_VOLPACK': '2', 'RELION_I86_TAB': '2', 'RELION_I86_WGRP_CHECK': '1', 'RELION_I72_DEV': '2'}),
    'V93C': dict(build='I93c', env={'RELION_I93_VOLPACK': '2', 'RELION_I86_TAB': '2', 'RELION_I86_WGRP_CHECK': '1', 'RELION_I72_DEV': '2'}),
    'G93': dict(build='I93f', env={}),   # I93-P1 coarse + wavg active-pixel lists on opt/int22 (default)
    'G93X': dict(build='I93f', env={'RELION_I93_D2CACT': '0', 'RELION_I93_WAVGACT': '0'}),
    'G93C': dict(build='I93f', env={'RELION_I93_D2CACT': '2', 'RELION_I93_WAVGACT': '2', 'RELION_I86_TAB': '2', 'RELION_I86_WGRP_CHECK': '1', 'RELION_I72_DEV': '2'}),
    'H93C': dict(build='I93g', env={'RELION_I93_VOLPACK': '2', 'RELION_I93_FAUXPACK': '2', 'RELION_I93_D2CACT': '2', 'RELION_I93_WAVGACT': '2', 'RELION_I86_TAB': '2', 'RELION_I86_WGRP_CHECK': '1', 'RELION_I72_DEV': '2'}),
    'H93': dict(build='I93g', env={}),
    'J93C': dict(build='I93h', env={'RELION_I93_VOLPACK': '2', 'RELION_I93_FAUXPACK': '2', 'RELION_I93_PSSKIP': '2', 'RELION_I93_D2CACT': '2', 'RELION_I93_WAVGACT': '2', 'RELION_I86_TAB': '2', 'RELION_I86_WGRP_CHECK': '1', 'RELION_I72_DEV': '2'}),
    'N20C': dict(build='INT20', env={'RELION_I86_TAB': '2', 'RELION_I86_WGRP_CHECK': '1', 'RELION_I72_DEV': '2'}),
    'N21C': dict(build='INT21', env={'RELION_I86_TAB': '2', 'RELION_I86_WGRP_CHECK': '1', 'RELION_I72_DEV': '2'}),
    'P93C': dict(build='I93b', env={'RELION_I86_TAB': '2', 'RELION_I86_WGRP_CHECK': '1', 'RELION_I72_DEV': '2'}),
    'N20G': dict(build='INT20', env={'RELION_I72_GPU': '2'}),
    'N21G': dict(build='INT21', env={'RELION_I72_GPU': '2'}),
    'N20T': dict(build='INT20', env={'RELION_STAGE_TIMERS': '1'}),   # I68 ceiling: stage timers on the INT20 default
    'N21T': dict(build='INT21', env={'RELION_STAGE_TIMERS': '1'}),   # I68 ceiling: stage timers on the INT21 default
    # I70: I60 Fourier-window log (builds/I60MB = v11 + I60) against the v11 control on the multi-body fixture
    'W70': dict(build='I60MB', env={}),
    'W70R': dict(build='V11-Ada', env={}),
    # I65: FD3 grouped fine scoring / H13 shift list / H7 barrier elision in multi-body (opt/int19): default, FD3 same-call
    # check, and each policy off on its own (exact by design: poses must not move)
    'F65': dict(build='INT19', env={}),
    'F65C': dict(build='INT19', env={'RELION_H13_FD3': '2'}),
    'F65G0': dict(build='INT19', env={'RELION_H13_FD3': '0'}),
    'F65S0': dict(build='INT19', env={'RELION_H13_SHIFTLIST': '0'}),
    'F65E0': dict(build='INT19', env={'RELION_H7_FINE_ELIDE_BARRIERS': '0'}),
    # I64: capture of back-projection calls on the followers (INT16, BP8 path; RELION_BP8_DUMP per rank, CAP_AT /
    # CAP_N / CAP_STEP from the launching environment), replayed offline against BB7 and a double reference
    'OCAP': dict(build='INT16', env={}),
}
TRACED = ('T', 'NT', 'HT', 'NX')
NCU_ARMS = ('QN', 'S2N', 'N18N')
CAP_ARMS = ('OCAP', 'N18CAP')
NCU = '/opt/cuda/current/bin/ncu'
I49_FALLBACK = re.compile(r'^I49 (?:cuFFT|CUDA) error|^I49: (?:not enough device memory|device chain flagged error)', re.M)


def base_arm(arm):
    """'P.2' -> 'P': a repeat label of the same arm (interleaved N, X, X, N screens)."""
    return arm.split('.')[0]
OPT_FIELDS = ('_rlnModelStarFile', '_rlnModelStarFile2', '_rlnExperimentalDataStarFile', '_rlnOrientSamplingStarFile')


def h(p):
    with open(p, 'rb') as f:
        return hashlib.file_digest(f, 'sha256').hexdigest()


def save(p, x):
    Path(p).write_text(json.dumps(x, indent=2) + '\n')


def checkpoint_files(opt):
    """Every file a --continue from this optimiser STAR reads: optimiser, models, data, sampling, model maps."""
    files = [opt]
    for line in opt.read_text().splitlines():
        parts = line.split()
        if len(parts) == 2 and parts[0] in OPT_FIELDS:
            files.append(Path(parts[1]))
    for m in [f for f in files if f.name.endswith('_model.star')]:
        for tok in m.read_text().split():
            if tok.endswith('.mrc') and tok.startswith('/'):
                files.append(Path(tok))
    for f in files:
        assert f.is_file(), f
    return files


def preflight(build_names):
    power = {str(p): p.read_text().strip() for p in Path('/sys/class/power_supply').glob('*/online')}
    epp = {p.read_text().strip() for p in Path('/sys/devices/system/cpu/cpufreq').glob('policy*/energy_performance_preference')}
    assert power and set(power.values()) == {'1'}, ('not on AC', power)
    assert epp == {'performance'}, ('EPP', epp)
    apps = subprocess.check_output(['nvidia-smi', '--query-compute-apps=pid', '--format=csv,noheader'], text=True).strip()
    assert not apps, ('GPU busy', apps)
    for name in build_names:
        b = T / 'builds' / name
        subprocess.run(['sha256sum', '-c', '--quiet', 'executables.sha256'], cwd=b, check=True)
    subprocess.run(['sha256sum', '-c', '--quiet', 'inputs.sha256'], cwd=FIX, check=True)
    subprocess.run(['sha256sum', '-c', '--quiet', 'restart.sha256'], cwd=CAMP, check=True)
    ev = dict(l.split() for l in Path('/sys/fs/cgroup/memory.events').read_text().splitlines())
    return dict(ac=power, epp=sorted(epp), cpu_max=Path('/sys/fs/cgroup/cpu.max').read_text().strip(),
                mem_max=Path('/sys/fs/cgroup/memory.max').read_text().strip(), oom_kill=int(ev['oom_kill']),
                gpu=subprocess.check_output(['nvidia-smi', '--query-gpu=name,driver_version,memory.total',
                                             '--format=csv,noheader'], text=True).strip(),
                builds={n: (T / 'builds' / n / 'source.sha').read_text().strip() for n in build_names})


def argv_for(point, out_dir, build, j=None):
    native = json.loads((NAT / 'argv.json').read_text())
    assert native[:5] == ['mpirun', '--allow-run-as-root', '-n', '3', str(T / 'builds/V11-Ada/bin/relion_refine_mpi')]
    args = native[5:]
    assert args[0] == '--o' and args[2] == '--continue' and args.count('--auto_iter_max') == 1
    args[1] = str(out_dir / 'run')
    args[3] = str(POINTS[point]['cont'])
    args[args.index('--auto_iter_max') + 1] = str(POINTS[point]['it'])
    assert '--reconstruct_subtracted_bodies' in args and '--solvent_correct_fsc' in args
    assert args[args.index('--j') + 1] == '2' and args[args.index('--gpu') + 1] == '0'
    if j is not None:   # I71 --j sweep arms; everything else stays native
        args[args.index('--j') + 1] = str(j)
    return [str(T / 'builds' / build / 'bin/relion_refine_mpi')] + args


def write_wrapper(d):
    w = d / 'nsys_wrap.sh'
    w.write_text(f'''#!/bin/bash
# nsys on the followers only (ranks 1 and 2); the leader runs plain
if [ "${{OMPI_COMM_WORLD_RANK:-0}}" != "0" ]; then
  exec {NSYS} profile -t cuda,nvtx -s none --cpuctxsw=none -o {d}/trace/prof_r${{OMPI_COMM_WORLD_RANK}} -f true "$@"
else
  exec "$@"
fi
''')
    w.chmod(0o755)
    return w


def write_ncu_wrapper(d):
    w = d / 'ncu_wrap.sh'
    k = os.environ.get('NCU_K', 'wavg_tiled|backproject3D_bp8|diff2_fine')
    skip = os.environ.get('NCU_SKIP', '3000')
    n = os.environ.get('NCU_N', '60')
    w.write_text(f'''#!/bin/bash
# ncu on follower rank 1 only ({n} launches of kernels matching '{k}' after {skip}); other ranks plain
if [ "${{OMPI_COMM_WORLD_RANK:-0}}" = "1" ]; then
  exec {NCU} --target-processes all -k regex:'{k}' --launch-skip {skip} --launch-count {n} --set full -f -o {d}/ncu/rep "$@"
else
  exec "$@"
fi
''')
    w.chmod(0o755)
    return w


def write_cap_wrapper(d):
    w = d / 'cap_wrap.sh'
    at, n, step = (os.environ.get(k, v) for k, v in (('CAP_AT', '100'), ('CAP_N', '600'), ('CAP_STEP', '7')))
    w.write_text(f'''#!/bin/bash
# RELION_BP8_DUMP on follower ranks only ({n} calls from call {at}, every {step}); leader plain
if [ "${{OMPI_COMM_WORLD_RANK:-0}}" != "0" ]; then
  export RELION_BP8_DUMP={d}/bp8dump/r${{OMPI_COMM_WORLD_RANK}}.dump RELION_BP8_DUMP_AT={at} RELION_BP8_DUMP_N={n} RELION_BP8_DUMP_STEP={step}
fi
exec "$@"
''')
    w.chmod(0o755)
    return w


def run_one(out, point, arm):
    d = out / f'{point}-{arm}'
    if (d / 'exit.json').exists() and json.loads((d / 'exit.json').read_text()).get('valid'):
        print('SKIP (done)', d, flush=True)
        return
    if d.exists():
        shutil.move(str(d), str(d) + f'.failed-{int(time.time())}')
    assert shutil.disk_usage(T).free > 40e9, 'less than 40 GB free on the testbed disk: clean up first (tools/clean_runs.py)'
    d.mkdir()
    (d / 'tmp').mkdir()
    a = ARMS[base_arm(arm)]
    pre = preflight([a['build']])
    subprocess.run(['sha256sum', '-c', '--quiet', str(out / 'checkpoints.sha256')], check=True)
    # I79: PTX JIT stays enabled (never inherit CUDA_DISABLE_PTX_JIT / CUDA_FORCE_PTX_JIT)
    env = {k: v for k, v in os.environ.items() if not k.startswith('RELION_') and k not in ('CUDA_DISABLE_PTX_JIT', 'CUDA_FORCE_PTX_JIT')}
    env.update(LD_LIBRARY_PATH='/opt/cuda/current/lib64:' + env.get('LD_LIBRARY_PATH', ''), TMPDIR=str(d / 'tmp'))
    env.update(a['env'])
    if base_arm(arm) == 'C':
        (d / 'census').mkdir()
        env['RELION_I63_CENSUS_DIR'] = str(d / 'census')
    if POINTS[point]['final']:
        env['RELION_TEST_REPLAY_FINAL'] = '1'
    exe = argv_for(point, d, a['build'], a.get('j'))
    pre_cmd = ['mpirun', '--allow-run-as-root', '-n', '3']
    if base_arm(arm) in TRACED:
        (d / 'trace').mkdir()
        pre_cmd.append(str(write_wrapper(d)))
    if base_arm(arm) in NCU_ARMS:
        (d / 'ncu').mkdir()
        pre_cmd.append(str(write_ncu_wrapper(d)))
    if base_arm(arm) in CAP_ARMS:
        (d / 'bp8dump').mkdir()
        pre_cmd.append(str(write_cap_wrapper(d)))
    argv = pre_cmd + exe
    save(d / 'argv.json', argv)
    save(d / 'launch.json', dict(cwd=str(FIX), point=point, arm=arm, build=a['build'], j=a.get('j', 2), preflight=pre,
                                 env={k: env[k] for k in sorted(env) if k.startswith(('RELION_', 'CUDA_', 'LD_', 'TMPDIR'))}))
    print('START', d, time.strftime('%H:%M:%S'), flush=True)
    t0 = time.monotonic()
    limit = POINTS[point]['limit'] * (2 if base_arm(arm) in TRACED + NCU_ARMS + CAP_ARMS else 1) * (3 if base_arm(arm) in ('OLB', 'OBOLB') else 1)
    with (d / 'run.log').open('wb') as log:
        proc = subprocess.Popen(argv, cwd=FIX, env=env, stdout=log, stderr=subprocess.STDOUT, start_new_session=True)
        mons = [subprocess.Popen(['bash', str(T / 'tools/runmon.sh'), str(d / 'runmon.csv'), str(proc.pid), str(FIX / 'particles.mrcs')],
                                 cwd=T, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=True),
                subprocess.Popen([sys.executable, str(T / 'runs/I63/memmon.py'), str(d / 'memmon.csv'), str(proc.pid)],
                                 cwd=T, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=True)]
        try:
            rc = proc.wait(timeout=limit)
        except (subprocess.TimeoutExpired, KeyboardInterrupt):
            os.killpg(proc.pid, signal.SIGTERM)
            try:
                proc.wait(timeout=30)
            except subprocess.TimeoutExpired:
                os.killpg(proc.pid, signal.SIGKILL); proc.wait()
            rc = 'timeout'
        finally:
            for m in mons:
                if m.poll() is None:
                    os.killpg(m.pid, signal.SIGTERM); m.wait()
    wall = time.monotonic() - t0
    ev = dict(l.split() for l in Path('/sys/fs/cgroup/memory.events').read_text().splitlines())
    res = dict(exit_code=rc, wall_s=wall, oom_kill_before=pre['oom_kill'], oom_kill_after=int(ev['oom_kill']))
    log = (d / 'run.log').read_text(errors='replace')
    problems = []
    if rc != 0:
        problems.append(f'exit {rc}')
    for f in (1, 2):
        if f'Thread 0 on follower {f} mapped to device 0' not in log:
            problems.append(f'follower {f} not on GPU')
    its = [int(x) for x in re.findall(r'Expectation iteration\s+(\d+)', log)]
    if its != [POINTS[point]['it']]:
        problems.append(f'expectation iterations {its}')
    if POINTS[point]['final']:
        for s in ('entering last iteration where two halves will be combined', 'Refinement has converged, stopping now'):
            if s not in log:
                problems.append('missing: ' + s)
    if res['oom_kill_after'] != res['oom_kill_before']:
        problems.append('cgroup oom_kill increased')
    res['i49_fallback_lines'] = len(I49_FALLBACK.findall(log))
    if res['i49_fallback_lines']:
        problems.append(f"I49 CPU fallback x{res['i49_fallback_lines']}")
    i66_fast_line = 'I66: fast body-prior direction selection' in log
    if base_arm(arm) in ('F', 'FH', 'M', 'MT', 'MF', 'MR', 'MC', 'MD', 'Mj4', 'Mj6', 'Mj8', 'N', 'NH', 'NK', 'ND', 'NDj6', 'NDH', 'NX',
                         'O', 'O3', 'OK', 'OD', 'Oj6', 'O3j6', 'OH', 'OK72', 'ODH',
                         'OB7', 'OS1', 'OSP', 'OBO', 'OTS', 'OLB', 'OBOLB', 'Q', 'Q0', 'QS', 'QS0', 'QD', 'QN',
                         'S2', 'S20', 'S2C', 'S2N', 'S2B', 'S2BC', 'N17', 'N17C', 'S3', 'S3C', 'S4', 'S4C', 'S40', 'S4G8', 'S4G8C', 'N18', 'N18C', 'N18N', 'OCAP',
                         'S5', 'S5C1', 'S5C2B5', 'S5C1B10', 'N18CAP', 'S6', 'S6COL', 'S6COLP', 'S6COLC', 'S6COLPC', 'N19', 'N19C',
                         'G72', 'G72H', 'G72C', 'G72T', 'G72HT', 'G72DC', 'G72G1', 'I91', 'I91R', 'N20', 'N21', 'P93', 'P93X', 'V93', 'V93X', 'F93', 'G93', 'G93X', 'H93', 'N20C', 'N21C', 'P93C', 'V93C', 'F93C', 'G93C', 'H93C', 'J93C', 'N20G', 'N21G', 'N20T', 'N21T', 'F65', 'F65C', 'F65G0', 'F65S0', 'F65E0') and not i66_fast_line:
        problems.append('I66 fast path not reported')
    if base_arm(arm) in ('S', 'M0', 'M0j4') and i66_fast_line:
        problems.append('I66 fast path ran in the stock arm')
    if base_arm(arm) in ('K', 'MK'):
        res['i66_check_ok_lines'] = log.count('I66_CHECK ok ')
        if 'I66_CHECK mismatch' in log or 'I66_CHECK ok ' not in log:
            problems.append('I66 check failed or did not run')
    if base_arm(arm) in ('S2', 'S2C', 'S2N', 'S2B', 'S2BC', 'N17', 'N17C', 'S3', 'S3C', 'S4', 'S4C', 'S40', 'S4G8', 'S4G8C', 'N18', 'N18C', 'N18N', 'S6', 'S6COL', 'S6COLP', 'S6COLC', 'S6COLPC', 'N19', 'N19C', 'N20', 'N21', 'P93', 'P93X', 'V93', 'V93X', 'F93', 'G93', 'G93X', 'H93', 'N20C', 'N21C', 'P93C', 'V93C', 'F93C', 'G93C', 'H93C', 'J93C'):
        res['i86_tab'] = [[int(v) for v in t] for t in re.findall(r'I86_TAB images (\d+) skipped (\d+)', log)]
        if not res['i86_tab'] or not any(t[0] > 0 for t in res['i86_tab']):
            problems.append('I86 tables not used')
    if base_arm(arm) in ('G72', 'G72C', 'G72T', 'G72DC', 'G72G1', 'N20', 'N21', 'P93', 'P93X', 'V93', 'V93X', 'F93', 'G93', 'G93X', 'H93', 'N20C', 'N21C', 'P93C', 'V93C', 'F93C', 'G93C', 'H93C', 'J93C', 'N20G', 'N21G', 'N20T', 'N21T'):
        res['i72_gpu_sums'] = max([int(v) for v in re.findall(r'I72_GPU sums (\d+)', log)] or [0])
        res['i72_gpu_fallbacks'] = max([int(v) for v in re.findall(r'I72_GPU fallbacks (\d+)', log)] or [0])
        if res['i72_gpu_sums'] == 0 or res['i72_gpu_fallbacks']:
            problems.append(f"I72 GPU sums {res['i72_gpu_sums']}, fallbacks {res['i72_gpu_fallbacks']}")
    if base_arm(arm) in ('G72', 'G72T', 'G72DC', 'N20C', 'N21C', 'P93C', 'V93C', 'F93C', 'G93C', 'H93C', 'J93C'):   # device tail requested explicitly (opt-in since 211db5f4)
        res['i72_dev_tails'] = max([int(v) for v in re.findall(r'I72_DEV tails (\d+)', log)] or [0])
        res['i72_host_tails'] = max([int(v) for v in re.findall(r'I72_DEV host_tails (\d+)', log)] or [0])
        if res['i72_dev_tails'] == 0 or res['i72_host_tails']:
            problems.append(f"I72 device tails {res['i72_dev_tails']}, host tails {res['i72_host_tails']}")
    if base_arm(arm) in ('G72DC', 'N20C', 'N21C', 'P93C', 'V93C', 'F93C', 'G93C', 'H93C', 'J93C'):
        res['i72_dev_check'] = re.findall(r'I72_DEV_CHECK calls=(\d+) maxrel=(\S+)', log)
        if 'I72_DEV_CHECK FAIL' in log or not res['i72_dev_check']:
            problems.append('I72 device-tail check failed or did not run')
    if base_arm(arm) in ('G72G1', 'N20', 'N21', 'P93', 'P93X', 'V93', 'V93X', 'F93', 'G93', 'G93X', 'H93', 'N20G', 'N21G') and 'I72_DEV tails' in log:
        problems.append('I72 device tail ran in the G1-only arm')
    if base_arm(arm) in ('G72H', 'G72HT') and 'I72_GPU sums' in log:
        problems.append('I72 GPU producer ran in the host arm')
    if base_arm(arm) in ('G72C', 'N20G', 'N21G'):
        res['i72_gpu_check'] = re.findall(r'I72_GPU_CHECK calls=(\d+) maxrel=(\S+) maxabs=(\S+) support_mismatch=(\d+)', log)
        if 'I72_GPU_CHECK FAIL' in log or not res['i72_gpu_check']:
            problems.append('I72 GPU check failed or did not run')
    if base_arm(arm) == 'F65C':
        res['fd3_check'] = [[int(a), int(b)] for a, b in re.findall(r'FD3_CHECK ok (\d+) calls (\d+) scores', log)]
        if 'FD3_CHECK MISMATCH' in log or not res['fd3_check']:
            problems.append('FD3 check failed or did not run')
    if base_arm(arm) == 'S20' and 'I86_TAB images' in log:
        problems.append('I86 tables used in the off arm')
    if base_arm(arm) in ('S4C', 'S4G8C', 'N18C', 'S6COLC', 'S6COLPC', 'N19C', 'N20C', 'N21C', 'P93C', 'V93C', 'F93C', 'G93C', 'H93C', 'J93C'):
        res['i86_wgrp_check'] = [[k, int(n), int(c), int(m)] for k, n, c, m in
                                 re.findall(r'I86_WGRP_CHECK (\w+) calls (\d+) comparisons (\d+) mismatches (\d+)', log)]
        if not res['i86_wgrp_check'] or any(k != 'ok' or c == 0 for k, n, c, m in res['i86_wgrp_check']):
            problems.append('I86 group check failed, empty or missing')
    if base_arm(arm) in ('S2C', 'S2BC', 'N17C', 'S3C', 'S4C', 'S4G8C', 'N18C', 'S6COLC', 'S6COLPC', 'N19C', 'N20C', 'N21C', 'P93C', 'V93C', 'F93C', 'G93C', 'H93C', 'J93C'):
        res['i86_tab_check'] = [[k, int(c), int(m)] for k, c, m in re.findall(r'I86_TAB_CHECK (\w+) comparisons (\d+) mismatches (\d+)', log)]
        if not res['i86_tab_check'] or any(k != 'ok' or c == 0 for k, c, m in res['i86_tab_check']):
            problems.append('I86 table check failed, empty or missing')
    if base_arm(arm) == 'OK':
        res['i78_check_ok_lines'] = log.count('I78_CHECK ok ')
        res['i78_translate_ok_lines'] = log.count('I78_TRANSLATE_CHECK ok ')
        if 'I78_CHECK:' in log or res['i78_check_ok_lines'] != POINTS[point]['active'] or \
                res['i78_translate_ok_lines'] != 2 * POINTS[point]['active']:
            problems.append(f"I78 check: {res['i78_check_ok_lines']} curve / {res['i78_translate_ok_lines']} translation "
                            f"ok lines for {POINTS[point]['active']} active bodies")
    if base_arm(arm) in ('MK', 'MC'):
        res['i78_check_ok_lines'] = log.count('I78_CHECK ok ')
        if 'I78_CHECK:' in log or res['i78_check_ok_lines'] != POINTS[point]['active']:
            problems.append(f"I78 check: {res['i78_check_ok_lines']} ok lines for {POINTS[point]['active']} active bodies")
        res['i67_check_ok_lines'] = log.count('I67_CHECK ok ')
        if 'I67_CHECK:' in log or res['i67_check_ok_lines'] == 0:
            problems.append('I67 check failed or did not run')
    if base_arm(arm) in ('NK', 'OK72'):
        res['i72_check_ok_lines'] = log.count('I72_CHECK ok ')
        if 'I72_CHECK:' in log or res['i72_check_ok_lines'] == 0:
            problems.append('I72 check failed or did not run')
    if base_arm(arm) == 'C':
        got = sorted(p.name.split('_')[1] for p in (d / 'census').glob('i63_rank*_pid*.tsv'))
        if got != ['rank0', 'rank1', 'rank2']:
            problems.append(f'census files {got}')
    if base_arm(arm) in NCU_ARMS:
        rep = d / 'ncu/rep.ncu-rep'
        if not rep.exists():
            problems.append('missing ncu report')
        else:
            x = subprocess.run([NCU, '-i', str(rep), '--page', 'details', '--csv'], capture_output=True, text=True)
            (d / 'ncu/details.csv').write_text(x.stdout)
            x = subprocess.run([NCU, '-i', str(rep), '--page', 'raw', '--csv'], capture_output=True, text=True)
            (d / 'ncu/raw.csv').write_text(x.stdout)
    if base_arm(arm) in TRACED:
        for r in (1, 2):
            rep = d / f'trace/prof_r{r}.nsys-rep'
            if not rep.exists():
                problems.append(f'missing {rep.name}')
                continue
            x = subprocess.run([NSYS, 'export', '-t', 'sqlite', '-o', str(rep.with_suffix('.sqlite')), '-f', 'true', str(rep)],
                               capture_output=True, text=True, env=dict(env, TMPDIR=str(d / 'tmp')))
            (d / f'trace/export_r{r}.log').write_text(x.stdout + x.stderr)
            if x.returncode != 0:
                problems.append(f'export r{r} rc {x.returncode}')
    res['problems'] = problems
    res['valid'] = not problems
    save(d / 'exit.json', res)
    print('DONE' if not problems else 'INVALID', d, f'{wall:.1f}s', problems, flush=True)
    if os.environ.get('KEEP_OUTPUTS') != '1':   # disk rule: drop maps/STAR intermediates once the run is scored
        subprocess.run([sys.executable, str(T / 'tools/clean_runs.py'), '--apply'] +
                       (['--keep-sqlite'] if base_arm(arm) in TRACED else []) + [str(d)], check=False)


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument('out', type=Path)
    ap.add_argument('--points', default='U1,U7,U12,J14')
    ap.add_argument('--arms', default='P,C,T')
    ap.add_argument('--verify-only', action='store_true')
    ns = ap.parse_args()
    out = ns.out.resolve()
    assert out.parent in (T / 'runs/I63', T / 'runs/INT21', T / 'runs/I93', T / 'runs/I77', T / 'runs/I66', T / 'runs/I78', T / 'runs/INT14', T / 'runs/I71',
                          T / 'runs/INT15', T / 'runs/I72', T / 'runs/INT16', T / 'runs/I64', T / 'runs/I86', T / 'runs/INT17', T / 'runs/INT18', T / 'runs/INT19', T / 'runs/I91', T / 'runs/INT20', T / 'runs/I65', T / 'runs/I70'), out
    points = ns.points.split(','); arms = ns.arms.split(',')
    assert all(p in POINTS for p in points) and all(base_arm(a) in ARMS for a in arms) and len(set(arms)) == len(arms)
    out.mkdir(exist_ok=True)
    ck = out / 'checkpoints.sha256'
    if not ck.exists():
        files = []
        for p in POINTS.values():
            files += [f for f in checkpoint_files(p['cont']) if f not in files]
        ck.write_text(''.join(f'{h(f)}  {f}\n' for f in files))
    if ns.verify_only:
        for p in points:
            for a in arms:
                print(p, a, ' '.join(argv_for(p, out / f'{p}-{a}', ARMS[base_arm(a)]['build'], ARMS[base_arm(a)].get('j'))))
        print(preflight(sorted({ARMS[base_arm(a)]['build'] for a in arms})))
        subprocess.run(['sha256sum', '-c', '--quiet', str(ck)], check=True)
        print('VERIFY_OK', len(ck.read_text().splitlines()), 'checkpoint files')
        return
    for p in points:
        for a in arms:
            run_one(out, p, a)
    print('I63_CENSUS_CAMPAIGN_DONE', flush=True)


if __name__ == '__main__':
    main()
