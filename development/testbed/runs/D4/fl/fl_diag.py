#!/usr/bin/env python3
"""Offline pose diagnosis for D4 FL/N2 campaign.
Usage: fl_diag.py SP TRACE_DIR N2 [FL FL-2 ...]
Compares symmetry-aware final poses (last refinement update in d4_trace npz, matching fm_diag.py / m2_diag.py,
AND cross-checks final joined run_data.star poses):
  1. Prior native floor: trunk vs native cont (bg_cnf / ha_cont / rib_cont from runs/D4/fm/trace)
  2. New native-repeat floor: N2 vs native cont, and N2 vs trunk
  3. FL vs N2 (and FL-2 vs N2, FL vs FL-2): effect of --auto_resol_angles --auto_ignore_angles in local search only
  4. FL vs native cont, compared side-by-side with Arm F vs native cont
"""
import json, os, sys
import numpy as np
sys.path.insert(0, '/opt/relion-opt-tools/testbed/src/wt/HARNESS/tests')
from d2s4_shadow import euler, sym_ops, ang_dist  # noqa: E402
from d4_trace import read_particles  # noqa: E402

FM_TRACE = '/opt/relion-opt-tools/testbed/runs/D4/fm/trace'
SPECS = {
    'bg': ('D2', 'cnf'),
    'ha': ('C3', 'cont'),
    'rib': ('C1', 'cont'),
}


def align_poses(z_src, names_ref):
    if len(z_src['names']) == len(names_ref) and (z_src['names'] == names_ref).all():
        return euler(z_src['rot'][-1], z_src['tilt'][-1], z_src['psi'][-1]), np.arange(len(names_ref))
    ia = {n: i for i, n in enumerate(z_src['names'])}
    idx = np.array([ia[n] for n in names_ref])
    return euler(z_src['rot'][-1][idx], z_src['tilt'][-1][idx], z_src['psi'][-1][idx]), idx


def stats_line(label, dd):
    return (f"| {label} | {len(dd)} | {np.median(dd):.3f}° | "
            f"{100*np.mean(dd>2):.2f}% ({int(np.sum(dd>2))}) | "
            f"{100*np.mean(dd>10):.2f}% ({int(np.sum(dd>10))}) | "
            f"{100*np.mean(dd>30):.2f}% ({int(np.sum(dd>30))}) |")


def joined_euler(run_star, names_ref):
    p = read_particles(run_star)
    if len(p['name']) == len(names_ref) and (p['name'] == names_ref).all():
        return euler(p['AngleRot'], p['AngleTilt'], p['AnglePsi'])
    ia = {n: i for i, n in enumerate(p['name'])}
    idx = np.array([ia[n] for n in names_ref])
    return euler(p['AngleRot'][idx], p['AngleTilt'][idx], p['AnglePsi'][idx])


def main():
    sp = sys.argv[1]
    tr_dir = sys.argv[2]
    arms = sys.argv[3:]  # e.g. ['N2', 'FL', 'FL-2']
    sym, nat_name = SPECS[sp]
    ops = sym_ops(sym)

    z_nat = np.load(f'{FM_TRACE}/{sp}_{nat_name}.npz')
    z_trk = np.load(f'{FM_TRACE}/{sp}_trunk.npz')
    z_F = np.load(f'{FM_TRACE}/{sp}_F.npz')
    names = z_nat['names']
    E_nat = euler(z_nat['rot'][-1], z_nat['tilt'][-1], z_nat['psi'][-1])
    E_trk, _ = align_poses(z_trk, names)
    E_F, _ = align_poses(z_F, names)

    loaded = {}
    for a in arms:
        z = np.load(f'{tr_dir}/{sp}_{a}.npz')
        E, idx = align_poses(z, names)
        loaded[a] = (z, E, idx)

    out = []
    out.append(f"# {sp.upper()} ({sym}) Final-Pose Disagreement (N2 floor & FL vs N2 / native)\n")
    out.append("## 1. Last refinement update poses (`d4_trace.py` + `fm_diag` convention, symmetry-aware)\n")
    out.append("| comparison | N | median dθ | >2° (% / count) | >10° (% / count) | >30° (% / count) |")
    out.append("|---|---|---|---|---|---|")
    out.append(stats_line(f"prior native floor: trunk vs {nat_name}", ang_dist(E_trk, E_nat, ops)))
    if 'N2' in loaded:
        E_N2 = loaded['N2'][1]
        out.append(stats_line(f"new native floor: N2 vs {nat_name}", ang_dist(E_N2, E_nat, ops)))
        out.append(stats_line("native floor: N2 vs trunk", ang_dist(E_N2, E_trk, ops)))
    out.append(stats_line(f"Arm F (global+local flags) vs {nat_name}", ang_dist(E_F, E_nat, ops)))
    for a in arms:
        if a == 'N2':
            continue
        E_a = loaded[a][1]
        if 'N2' in loaded:
            out.append(stats_line(f"{a} vs N2 (shared global prefix)", ang_dist(E_a, loaded['N2'][1], ops)))
        out.append(stats_line(f"{a} vs {nat_name}", ang_dist(E_a, E_nat, ops)))
        out.append(stats_line(f"{a} vs trunk", ang_dist(E_a, E_trk, ops)))
    fl_only = [a for a in arms if a.startswith('FL')]
    if len(fl_only) >= 2:
        out.append(stats_line(f"{fl_only[0]} vs {fl_only[1]} (FL repeat floor)",
                              ang_dist(loaded[fl_only[0]][1], loaded[fl_only[1]][1], ops)))

    # Cross-check on final joined run_data.star between N2 and FL arms
    sp_dir = os.path.join(os.path.dirname(tr_dir), sp)
    if 'N2' in arms and os.path.exists(f'{sp_dir}/N2/run/run_data.star'):
        out.append("\n## 2. Final joined `run_data.star` cross-check\n")
        out.append("| comparison | N | median dθ | >2° (% / count) | >10° (% / count) | >30° (% / count) |")
        out.append("|---|---|---|---|---|---|")
        EJ_N2 = joined_euler(f'{sp_dir}/N2/run/run_data.star', names)
        for a in fl_only:
            p_star = f'{sp_dir}/{a}/run/run_data.star'
            if os.path.exists(p_star):
                EJ_a = joined_euler(p_star, names)
                out.append(stats_line(f"{a} vs N2 (final joined run_data.star)", ang_dist(EJ_a, EJ_N2, ops)))

    out.append("\n## 3. Per-update angular change summary\n")
    for a in arms:
        z_a = loaded[a][0]
        meta_a = {int(r['iter']): r for r in json.load(open(f'{tr_dir}/{sp}_{a}.json'))['updates']}
        out.append(f"**{a}**: update | order | median dθ° | >30° | >11.25° | median pmax | median nsig")
        for k, t in enumerate(z_a['iters']):
            d = np.degrees(z_a['dtheta_rad'][k]); ok = np.isfinite(d)
            if ok.sum() == 0:
                continue
            o = meta_a.get(int(t), {}).get('order', '?')
            out.append(f"  {int(t)} | {o} | {np.median(d[ok]):.2f} | {100*np.mean(d[ok]>30):.2f}% | "
                       f"{100*np.mean(d[ok]>11.25):.2f}% | {np.nanmedian(z_a['pmax'][k]):.3f} | {np.nanmedian(z_a['nsig'][k]):.0f}")
        out.append("")

    print('\n'.join(out))


if __name__ == '__main__':
    main()
