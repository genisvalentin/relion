#!/usr/bin/env python3
"""D4 F/M/MG campaign summary for one specimen.
Usage: fm_summary.py SP TRUNK_DIR REF_RUN_DIR NATIVE=dir[,dir] NAME=ARM_DIR ...
Updates = last run_itNNN_optimiser.star index (counted from it001; final joined iteration not counted), schedule = healpix
order of run_it001..itNNN_sampling.star (prefix 1-3 = trunk symlinks). Suffix wall = launcher WALL_SECONDS of the
--continue run (from restart at it003 to end incl. final joined iteration); for the trunk: mtime(run_data.star) -
mtime(run_it003_optimiser.star). vs native = (wall - mean native suffix wall) / mean native. FSC: corrected masked
crossings 0.143/0.5 and mean FSC 60-120 from run/pp (relopt fsc_metrics); gates via relopt fsc_gate (0.10 A both
crossings; strict = 0.02 A both + |dmeanFSC| <= 0.005) vs trunk and vs frozen reference.
"""
import sys, os, re, glob
sys.path.insert(0, '/workspace/projects/RELION-opt/RELION-CUDA-Development/tools')
from relopt.artifacts import fsc_metrics, fsc_gate  # noqa: E402


def sv(p, k):
    for l in open(p):
        if l.startswith('_' + k):
            return l.split()[1]


def sched(d):
    its = sorted(int(re.search(r'it(\d+)_optimiser', p).group(1)) for p in glob.glob(f'{d}/run/run_it*_optimiser.star'))
    its = [i for i in its if i >= 1]
    return its[-1], ''.join(sv(f'{d}/run/run_it{i:03d}_sampling.star', 'rlnHealpixOrder') for i in its)


def wall(d, trunk=False):
    if trunk:
        return os.path.getmtime(f'{d}/run/run_data.star') - os.path.getmtime(f'{d}/run/run_it003_optimiser.star')
    m = re.search(r'^WALL_SECONDS (\S+)', open(f'{d}/run.log', errors='replace').read(), re.M)
    return float(m.group(1))


def G(g):
    return f"{g['delta_0143']:+.4f} | {g['delta_05']:+.4f} | {g['delta_mean_fsc']:+.4f} | {'PASS' if g['pass_010'] else 'FAIL'} | {'PASS' if g['pass_strict'] else 'FAIL'}"


if __name__ == '__main__':
    sp, trunk, ref, nat = sys.argv[1:5]
    nat = nat.split('=', 1)[1].split(',')
    nw = sum(wall(d) for d in nat) / len(nat)
    rows = [('trunk', trunk, True)] + [(os.path.basename(d), d, False) for d in nat] + \
           [tuple(x.split('=', 1)) + (False,) for x in sys.argv[5:]]
    ha = sp == 'ha'
    print(f'Native suffix wall (mean of {", ".join(os.path.basename(d) for d in nat)}) = {nw:.1f} s\n')
    print('| run | updates (from it01) | last ckpt | schedule | suffix wall s | vs native cont | 0.143 Å | 0.5 Å | meanFSC | '
          'vs trunk Δ0.143 | Δ0.5 | ΔmeanFSC | 0.10 | strict | vs ref Δ0.143 | Δ0.5 | ΔmeanFSC | 0.10 | strict |'
          + (' 0.5 in 6.22–6.29 |' if ha else ''))
    print('|' + '---|' * (19 + ha))
    for name, d, tr in rows:
        n, s = sched(d); w = wall(d, tr); m = fsc_metrics(f'{d}/run')
        gt = fsc_gate(f'{trunk}/run', f'{d}/run'); gr = fsc_gate(ref, f'{d}/run')
        ex = (f" {'yes' if 6.22 <= m['masked_05'] <= 6.29 else 'no'} |" if ha else '')
        print(f"| {name} | {n} | run_it{n:03d} | {s} | {w:.1f} | {100 * (w - nw) / nw:+.1f}% | {m['masked_0143']:.3f} | "
              f"{m['masked_05']:.3f} | {m['mean_fsc_60_120']:.4f} | {G(gt)} | {G(gr)} |{ex}")
    mr = fsc_metrics(ref)
    print(f"\nfrozen reference {ref}: 0.143 {mr['masked_0143']:.4f} Å, 0.5 {mr['masked_05']:.4f} Å, meanFSC {mr['mean_fsc_60_120']:.4f}")
