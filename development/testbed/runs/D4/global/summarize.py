#!/usr/bin/env python3
"""summarize.py - final table for the D4 global-only campaign (GO/GOF on BG, HA, RIB).

Joins:
  runs/D4/reports/<sp>/compare.json           (own_updates, schedule, wall_own_s, wall_from_K_s, fsc crossings)
  runs/D4/reports/<sp>/tables/global_<sp>_<arm>.json  (D4L stage per iteration -> max stage, finest step)
  tools/relopt/artifacts.py fsc_gate          (0.10 A gate vs native cont and vs the same-session native trunk)

Writes runs/D4/global/SUMMARY.md.
"""
import json
import os
import sys

T = '/opt/relion-opt-tools/testbed'
REP = os.path.join(T, 'runs/D4/reports')
sys.path.insert(0, '/workspace/projects/RELION-opt/RELION-CUDA-Development/tools')
from relopt.artifacts import fsc_gate, fsc_metrics  # noqa: E402

ARMS = ['GO', 'GOF']
REF = {'bg': 'pass3b/bg2/cnf-1', 'ha': 'pass3c/ha/cont', 'rib': 'pass3c/rib/cont'}
TRUNK = {'bg': 'fp3/trunk/bg', 'ha': 'global/trunk/ha', 'rib': 'global/trunk/rib'}
TRUNK_LABEL = {'bg': 'native-trunk2', 'ha': 'native-trunk3', 'rib': 'native-trunk3'}
HA_BAND = (6.22, 6.29)


def load_json(p):
    return json.load(open(p))


def main():
    L = ['# D4 global-only campaign (GO / GOF) - final table', '',
         'Build `builds/D4G` @ `d0c064d2` (wp/D4-global). GO = `RELION_D4_LADDER_GLOBAL=1` (passes 2..8 on the '
         'order-2 grid, never local); GOF = GO + `--auto_resol_angles --auto_ignore_angles`. Forks `--continue` from '
         'the native trunk it003 (BG: `fp3/trunk/bg`; HA/RIB: the same-session `global/trunk/{ha,rib}` = '
         '`native-trunk3`).', '',
         '| run | updates | schedule | max stage | finest deg | wall_own_s | vs same-session native % | fsc0143 | '
         'fsc05 | d0143 | d05 | gate vs cont / vs trunk |', '|---|---|---|---|---|---|---|---|---|---|---|---|']
    notes = []
    for sp in ('bg', 'ha', 'rib'):
        cmp_rows = {r['run']: r for r in load_json(os.path.join(REP, sp, 'compare.json'))}
        ref = cmp_rows[[k for k in cmp_rows if k.startswith(('native-cnf1', 'native-cont'))][0]]
        tr = cmp_rows[TRUNK_LABEL[sp]]
        for arm in ARMS:
            lab = arm
            r = cmp_rows.get(lab)
            if r is None:
                L.append('| %s/%s | (missing) |' % (sp, arm))
                continue
            tj = os.path.join(REP, sp, 'tables', 'global_%s_%s.json' % (sp, arm))
            maxstage, finest = None, None
            if os.path.exists(tj):
                for row in load_json(tj):
                    st = row.get('stage')
                    if isinstance(st, int) and st >= 2 and row.get('local') == 'no':
                        if maxstage is None or st > maxstage:
                            maxstage = st
                            finest = row.get('ang_deg')
            g_cont = fsc_gate(os.path.join(T, 'runs/D4', REF[sp], 'run'),
                              os.path.join(T, 'runs/D4/global', sp, arm, 'run'))
            g_tr = fsc_gate(os.path.join(T, 'runs/D4', TRUNK[sp], 'run'),
                            os.path.join(T, 'runs/D4/global', sp, arm, 'run'))
            vs = None
            if r.get('wall_from_K_s') and tr.get('wall_from_K_s'):
                vs = 100.0 * (float(r['wall_from_K_s']) / float(tr['wall_from_K_s']) - 1.0)
            gate = '%s / %s' % ('PASS' if g_cont['pass_010'] else 'FAIL',
                                'PASS' if g_tr['pass_010'] else 'FAIL')
            L.append('| %s/%s | %s | %s | %s | %s | %.1f | %s | %.3f | %.3f | %+.4f | %+.4f | %s |' % (
                sp, arm, r['own_updates'], r['schedule'], maxstage if maxstage else '-',
                ('%.4f' % finest).rstrip('0').rstrip('.') if finest else '-',
                float(r['wall_own_s']), ('%+.1f%%' % vs) if vs is not None else 'n/a',
                float(r['fsc0143_A']), float(r['fsc05_A']),
                float(r['d0143_A']), float(r['d05_A']), gate))
            if sp == 'ha':
                m = fsc_metrics(os.path.join(T, 'runs/D4/global', sp, arm, 'run'))
                inside = HA_BAND[0] <= m['masked_05'] <= HA_BAND[1]
                notes.append('HA %s: masked 0.5 crossing %.3f A -> %s the 6.22-6.29 A band' % (
                    arm, m['masked_05'], 'INSIDE' if inside else 'OUTSIDE'))
        # native trunk row for the band check
        if sp == 'ha':
            m = fsc_metrics(os.path.join(T, 'runs/D4', TRUNK[sp], 'run'))
            inside = HA_BAND[0] <= m['masked_05'] <= HA_BAND[1]
            notes.append('HA %s: masked 0.5 crossing %.3f A -> %s the 6.22-6.29 A band' % (
                TRUNK_LABEL[sp], m['masked_05'], 'INSIDE' if inside else 'OUTSIDE'))
    L += ['']
    for n in notes:
        L.append('- ' + n)
    L += ['', '- updates = own updates after the it003 fork; schedule = HEALPix order per iteration',
          '- max stage / finest deg from the D4L per-iteration lines (global passes only, `local=no`)',
          '- wall_own_s from `refine_report.py compare` (checkpoint rewrite -> final joined model, excludes fork start-up)',
          '- vs same-session native = wall_from_K_s(run) / wall_from_K_s(native trunk) - 1 (BG native-trunk2, HA/RIB native-trunk3)',
          '- d0143 / d05 = corrected post-processed crossing minus the native cont reference; gate = campaign 0.10 A gate '
          '(abs delta <= 0.10 A on both crossings, grid match) vs native cont and vs the same-session native trunk']
    out = os.path.join(T, 'runs/D4/global/SUMMARY.md')
    open(out, 'w').write('\n'.join(L) + '\n')
    print('\n'.join(L))


if __name__ == '__main__':
    main()
