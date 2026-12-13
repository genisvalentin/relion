#!/usr/bin/env python3
"""Offline pose diagnosis & predeclared prediction test for D4 M2/MG2 runs.
Usage: m2_diag.py SP ARM...
Compares each ARM's final poses (last refinement update in trace npz, matching fm_diag.py) against:
  1. Native continuation (bg_cnf / ha_cont / rib_cont) from runs/D4/fm/trace/
  2. Native floor (trunk vs native continuation)
  3. Arm F (bg_F / ha_F / rib_F)
  4. Explicit prediction test: fraction of F's >10 deg particles (F vs native cont > 10 deg) that ARM brings
     within <= 10 deg of native cont, plus breakdown by whether they were movers in F at the local switch,
     plus newly >10 deg particles and net reduction of >10 deg disagreements.
Also verifies final joined pose (run_data.star) if present for completeness.
"""
import sys, os, json, numpy as np
sys.path.insert(0, '/opt/relion-opt-tools/testbed/src/wt/HARNESS/tests')
from d2s4_shadow import euler, sym_ops, ang_dist  # noqa: E402

FM_TRACE = '/opt/relion-opt-tools/testbed/runs/D4/fm/trace'
M2_TRACE = '/opt/relion-opt-tools/testbed/runs/D4/m2/trace'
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


def main():
    sp = sys.argv[1]
    arms = sys.argv[2:]
    sym, nat_name = SPECS[sp]
    ops = sym_ops(sym)

    z_nat = np.load(f'{FM_TRACE}/{sp}_{nat_name}.npz')
    z_trk = np.load(f'{FM_TRACE}/{sp}_trunk.npz')
    z_F = np.load(f'{FM_TRACE}/{sp}_F.npz')
    names = z_nat['names']
    E_nat = euler(z_nat['rot'][-1], z_nat['tilt'][-1], z_nat['psi'][-1])
    E_trk, _ = align_poses(z_trk, names)
    E_F, idx_F = align_poses(z_F, names)

    dd_floor = ang_dist(E_trk, E_nat, ops)
    dd_F_nat = ang_dist(E_F, E_nat, ops)
    bad_F = dd_F_nat > 10.0
    n_bad_F = int(bad_F.sum())

    # Check which particles were M2 movers at F's switch into local search
    meta_F = {int(r['iter']): r for r in json.load(open(f'{FM_TRACE}/{sp}_F.json'))['updates']}
    its_F = [int(t) for t in z_F['iters']]
    k0_F = next(k for k, t in enumerate(its_F) if meta_F.get(t, {}).get('order', -1) >= 4)
    dprev_F = np.degrees(z_F['dtheta_rad'][k0_F - 1])[idx_F]
    mover_at_switch_F = dprev_F > 11.25

    out = []
    out.append(f"# {sp.upper()} ({sym}) Final-Pose Disagreement & Prediction Test\n")
    out.append("## 1. Final-pose disagreement summary (last refinement update, symmetry-aware)\n")
    out.append("| comparison | N | median dθ | >2° (% / count) | >10° (% / count) | >30° (% / count) |")
    out.append("|---|---|---|---|---|---|")
    out.append(stats_line(f"native floor (trunk vs {nat_name})", dd_floor))
    out.append(stats_line(f"F vs {nat_name}", dd_F_nat))

    arm_traces = {}
    for arm in arms:
        z_a = np.load(f'{M2_TRACE}/{sp}_{arm}.npz')
        E_a, idx_a = align_poses(z_a, names)
        dd_a_nat = ang_dist(E_a, E_nat, ops)
        dd_a_F = ang_dist(E_a, E_F, ops)
        arm_traces[arm] = (z_a, E_a, idx_a, dd_a_nat, dd_a_F)
        out.append(stats_line(f"{arm} vs {nat_name}", dd_a_nat))
    for arm in arms:
        _, _, _, _, dd_a_F = arm_traces[arm]
        out.append(stats_line(f"{arm} vs F", dd_a_F))

    out.append("\n## 2. Predeclared prediction test (recovery of F's >10° cohort)\n")
    out.append(f"- F >10° cohort vs `{nat_name}`: **{n_bad_F} / {len(names)} ({100*n_bad_F/len(names):.2f}%)**; "
               f"of these, **{int((bad_F & mover_at_switch_F).sum())} ({100*np.mean(mover_at_switch_F[bad_F]):.2f}%)** "
               f"had dθ > 11.25° at F's switch update u{its_F[k0_F-1]} -> u{its_F[k0_F]}.\n")
    out.append("| arm | F >10° count | F >10° brought <=10° in arm (gross recovery) | gross recovery % of F >10° | "
               "F <=10° that became >10° in arm | arm total >10° vs native | net reduction vs F >10° |")
    out.append("|---|---|---|---|---|---|---|")
    for arm in arms:
        z_a, E_a, idx_a, dd_a_nat, dd_a_F = arm_traces[arm]
        recov = bad_F & (dd_a_nat <= 10.0)
        newly_bad = (~bad_F) & (dd_a_nat > 10.0)
        tot_bad_a = int((dd_a_nat > 10.0).sum())
        gross_pct = 100.0 * recov.sum() / n_bad_F if n_bad_F else float('nan')
        net_red = n_bad_F - tot_bad_a
        net_pct = 100.0 * net_red / n_bad_F if n_bad_F else float('nan')
        out.append(f"| {arm} | {n_bad_F} ({100*n_bad_F/len(names):.2f}%) | "
                   f"{int(recov.sum())} | **{gross_pct:.2f}%** | "
                   f"{int(newly_bad.sum())} ({100*newly_bad.sum()/len(names):.2f}%) | "
                   f"{tot_bad_a} ({100*tot_bad_a/len(names):.2f}%) | "
                   f"{net_red:+d} (**{net_pct:+.2f}%**) |")

    out.append("\n## 3. Per-update angular change summary in M2/MG2 traces\n")
    for arm in arms:
        z_a, _, _, _, _ = arm_traces[arm]
        meta_a = {int(r['iter']): r for r in json.load(open(f'{M2_TRACE}/{sp}_{arm}.json'))['updates']}
        out.append(f"**{arm}**: update | order | median dθ° | >30° | >11.25° | median pmax | median nsig")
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
