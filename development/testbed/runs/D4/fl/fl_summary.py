#!/usr/bin/env python3
"""D4 FL campaign summary for one specimen.
Usage: fl_summary.py SP TRUNK_DIR REF_RUN_DIR NATIVE=dir[,dir] F=dir[,dir] N2_DIR FL_DIR [FL2_DIR ...]
"""
import glob, os, re, sys
sys.path.insert(0, '/workspace/projects/RELION-opt/RELION-CUDA-Development/tools')
from relopt.artifacts import fsc_metrics, fsc_gate  # noqa: E402


def sv(p, k):
    for l in open(p):
        if l.startswith('_' + k):
            return l.split()[1]
    return None


def sched(d):
    its = sorted(int(re.search(r'it(\d+)_sampling', p).group(1)) for p in glob.glob(f'{d}/run/run_it*_sampling.star'))
    its = [i for i in its if i >= 1]
    return its[-1], ''.join(sv(f'{d}/run/run_it{i:03d}_sampling.star', 'rlnHealpixOrder') for i in its)


def last_global_it(d):
    its = sorted(int(re.search(r'it(\d+)_sampling', p).group(1)) for p in glob.glob(f'{d}/run/run_it*_sampling.star'))
    orders = {i: int(sv(f'{d}/run/run_it{i:03d}_sampling.star', 'rlnHealpixOrder')) for i in its if i >= 1}
    k = min(i for i, o in orders.items() if o >= 4)
    return k - 1


def launcher_wall(d, trunk=False):
    if trunk:
        return os.path.getmtime(f'{d}/run/run_data.star') - os.path.getmtime(f'{d}/run/run_it003_optimiser.star')
    m = re.search(r'^WALL_SECONDS (\S+)', open(f'{d}/run.log', errors='replace').read(), re.M)
    return float(m.group(1))


def n2_split(n2_dir, g):
    w_tot = launcher_wall(n2_dir)
    t0 = os.path.getmtime(f'{n2_dir}/run.log') - w_tot
    tg_m = os.path.getmtime(f'{n2_dir}/run/run_it{g:03d}_half1_model.star')
    te_m = os.path.getmtime(f'{n2_dir}/run/run_model.star')
    tg_o = os.path.getmtime(f'{n2_dir}/run/run_it{g:03d}_optimiser.star')
    te_o = os.path.getmtime(f'{n2_dir}/run/run_optimiser.star')
    return {
        'total_wall': w_tot,
        'prefix_4_g': tg_m - t0,
        'suffix_from_g_model': te_m - tg_m,
        'suffix_from_g_opt': te_o - tg_o,
    }


def G(g):
    return (f"{g['delta_0143']:+.4f} | {g['delta_05']:+.4f} | {g['delta_mean_fsc']:+.4f} | "
            f"{'PASS' if g['pass_010'] else 'FAIL'} | {'PASS' if g['pass_strict'] else 'FAIL'}")


if __name__ == '__main__':
    sp, trunk, ref, nat_arg, f_arg, n2_dir = sys.argv[1:7]
    fl_dirs = sys.argv[7:]
    nat = nat_arg.split('=', 1)[1].split(',')
    f_dirs = f_arg.split('=', 1)[1].split(',')

    g = last_global_it(n2_dir)
    sp_n2 = n2_split(n2_dir, g)
    nw_prev = sum(launcher_wall(d) for d in nat) / len(nat)
    fw = sum(launcher_wall(d) for d in f_dirs) / len(f_dirs)

    ha = sp == 'ha'
    print(f"- Last global update in N2 (`order < 4`): **g = {g}** (`run_it{g:03d}`)")
    print(f"- N2 launcher wall (from it003): **{sp_n2['total_wall']:.1f} s** "
          f"(prefix it004..it{g:03d}: {sp_n2['prefix_4_g']:.1f} s; "
          f"suffix from it{g:03d} to final: **{sp_n2['suffix_from_g_model']:.1f} s** by model.star mtimes, "
          f"{sp_n2['suffix_from_g_opt']:.1f} s by optimiser.star mtimes)")
    print(f"- Earlier native cont suffix wall (from it003, {', '.join(os.path.basename(d) for d in nat)}): {nw_prev:.1f} s; "
          f"Arm F suffix wall (from it003, {', '.join(os.path.basename(d) for d in f_dirs)}): {fw:.1f} s\n")

    hdr = ('| run | fork from | updates (from it01) | last ckpt | schedule | '
           f'wall from it003 s | vs N2 total | suffix from it{g:03d} s | vs N2 suffix(g) | '
           '0.143 Å | 0.5 Å | meanFSC | '
           'vs trunk Δ0.143 | Δ0.5 | ΔmeanFSC | 0.10 | strict | '
           'vs ref Δ0.143 | Δ0.5 | ΔmeanFSC | 0.10 | strict | '
           'vs N2 Δ0.143 | Δ0.5 | ΔmeanFSC | 0.10 | strict |'
           + (' 0.5 in 6.22–6.29 |' if ha else ''))
    ncols = hdr.count('|') - 1
    print(hdr)
    print('|' + '---|' * ncols)

    entries = ([('trunk', trunk, 'it000', 'trunk')]
               + [(f'native_{os.path.basename(d)}', d, 'trunk:it003', 'it003') for d in nat]
               + [(os.path.basename(d), d, 'trunk:it003', 'it003') for d in f_dirs]
               + [('N2', n2_dir, 'trunk:it003', 'n2')]
               + [(os.path.basename(d), d, f'N2:it{g:03d}', 'fl') for d in fl_dirs])

    for name, d, ffrom, kind in entries:
        n, s = sched(d)
        m = fsc_metrics(f'{d}/run')
        gt = fsc_gate(f'{trunk}/run', f'{d}/run')
        gr = fsc_gate(ref, f'{d}/run')
        gn2 = fsc_gate(f'{n2_dir}/run', f'{d}/run')
        if kind == 'trunk':
            w3 = launcher_wall(d, trunk=True)
            w3_s, d_tot = f'{w3:.1f}', f"{100*(w3 - sp_n2['total_wall'])/sp_n2['total_wall']:+.1f}%"
            wg_s, d_suf = '–', '–'
        elif kind == 'it003':
            w3 = launcher_wall(d)
            w3_s, d_tot = f'{w3:.1f}', f"{100*(w3 - sp_n2['total_wall'])/sp_n2['total_wall']:+.1f}%"
            wg_s, d_suf = '–', '–'
        elif kind == 'n2':
            w3 = sp_n2['total_wall']
            wg = sp_n2['suffix_from_g_model']
            w3_s, d_tot = f'{w3:.1f}', '+0.0%'
            wg_s, d_suf = f'{wg:.1f}', '+0.0%'
        else:  # fl
            wg = launcher_wall(d)
            w3_comp = sp_n2['prefix_4_g'] + wg
            w3_s = f'{w3_comp:.1f} (N2[4..{g}]+FL)'
            d_tot = f"{100*(w3_comp - sp_n2['total_wall'])/sp_n2['total_wall']:+.1f}%"
            wg_s = f'{wg:.1f}'
            d_suf = f"{100*(wg - sp_n2['suffix_from_g_model'])/sp_n2['suffix_from_g_model']:+.1f}%"
        ex = (f" {'yes' if 6.22 <= m['masked_05'] <= 6.29 else 'no'} |" if ha else '')
        print(f"| {name} | {ffrom} | {n} | run_it{n:03d} | {s} | {w3_s} | {d_tot} | {wg_s} | {d_suf} | "
              f"{m['masked_0143']:.3f} | {m['masked_05']:.3f} | {m['mean_fsc_60_120']:.4f} | "
              f"{G(gt)} | {G(gr)} | {G(gn2)} |{ex}")

    mr = fsc_metrics(ref)
    mt = fsc_metrics(f'{trunk}/run')
    print(f"\ntrunk {trunk}/run: 0.143 {mt['masked_0143']:.4f} Å, 0.5 {mt['masked_05']:.4f} Å, meanFSC {mt['mean_fsc_60_120']:.4f}")
    print(f"frozen reference {ref}: 0.143 {mr['masked_0143']:.4f} Å, 0.5 {mr['masked_05']:.4f} Å, meanFSC {mr['mean_fsc_60_120']:.4f}")
