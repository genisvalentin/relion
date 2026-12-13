#!/usr/bin/env python3
"""Compose the dated D5 vault section from the campaign's own report tables."""
import json, re, sys

T = '/opt/relion-opt-tools/testbed'
V = '/workspace/projects/RELION-opt/RELION-CUDA-Development'


def table(spec):
    txt = open('%s/runs/D5/reports/%s/report.md' % (T, spec)).read()
    rows = [l for l in txt.splitlines() if l.startswith('|')]
    return rows[0], rows[1], rows[2:]


def probe_lines():
    out = []
    for lab in ('N', 'J95'):
        p = '%s/runs/D5/probe/bg/%s/run.log' % (T, lab)
        txt = open(p).read()
        blocks = [b for b in txt.split('STAGE_TIMERS') if 'STAGE getAllSquaredDifferencesCoarse' in b]
        for i, b in enumerate(blocks, 1):
            vals = {}
            for key, tag in (('D2_COARSE', 'getAllSquaredDifferencesCoarse'),
                             ('W_COARSE', 'convertToWeights(coarse)'),
                             ('D2_FINE', 'getAllSquaredDifferencesFine'),
                             ('W_FINE', 'convertToWeights(fine)'),
                             ('STORE_WSUMS', 'storeWeightedSums')):
                m = re.search(r'STAGE %s\s+wall_s\s+([\d.]+)\s+cpu_s\s+([\d.]+)\s+calls (\d+)' % re.escape(tag), b)
                vals[key] = (float(m.group(1)), int(m.group(3))) if m else (float('nan'), 0)
            out.append((lab, i, vals))
    return out


def main():
    bg_h, bg_sep, bg_rows = table('bg')
    ha_h, ha_sep, ha_rows = table('ha')
    lines = []
    lines.append('## Fixed-control screen (2026-11-28, architect)')
    lines.append('')
    lines.append('Build `builds/D5` from `src/wt/D5` (`wp/D5-frac`) @ `2948ee046caf731ab7709289796658b2319dc880`: '
                 '`-O3`, `-march=x86-64-v3`, 0 errors (`runs/D5/build_d5.out`). All runs are `--continue` forks from '
                 'iteration 3 of the native trunks with native flags (`runs/D5/run_d5.sh`), scored by `d4p3_fork.sh`.')
    lines.append('')
    lines.append('**BG (FIX-BG-L3), reference `bg/N`; wall_own_s excludes the fork start-up; '
                 'gates are `fsc_gate` (`0.10 A` on both crossings) and its strict form, against `N`.**')
    lines.append('')
    lines.append(bg_h)
    lines.append(bg_sep)
    lines.extend(bg_rows)
    lines.append('')
    lines.append('Harness score (`runs/D5/bg/summary.md`) against the frozen reference '
                 '`runs/INT3/verify-default-1/default/run`, suffix wall, deltas vs that reference:')
    lines.append('')
    lines.append('| run | updates | schedule | wall (suffix, s) | fsc0143 | fsc05 | meanFSC 60-120 | d0143 | d05 | dmean | gate 0.10 | strict |')
    lines.append('|---|---|---|---|---|---|---|---|---|---|---|---|')
    for l in open('%s/runs/D5/bg/summary.md' % T).read().splitlines():
        if l.startswith('|'):
            lines.append(l)
    lines.append('')
    lines.append('**Stage-time probe** (`RELION_STAGE_TIMERS=1`, `bg/N` and `bg/J95`, untimed, `runs/D5/probe`; '
                 'the same binary logs two cumulative blocks, one per half-set follower):')
    lines.append('')
    lines.append('| run | block | D2_COARSE | W_COARSE | D2_FINE | W_FINE | STORE_WSUMS | calls (coarse D2) |')
    lines.append('|---|---|---|---|---|---|---|---|')
    for lab, i, v in probe_lines():
        lines.append('| %s | %d | %.3f | %.3f | %.3f | %.3f | %.3f | %d |'
                     % (lab, i, v['D2_COARSE'][0], v['W_COARSE'][0], v['D2_FINE'][0],
                        v['W_FINE'][0], v['STORE_WSUMS'][0], v['D2_COARSE'][1]))
    lines.append('')
    lines.append('(`wall_s` is the binary\'s thread-summed stage wall, units seconds; the blocks cover the whole run, '
                 'so `bg/J95` totals are larger because it ran two more updates.)')
    lines.append('')
    lines.append('**HA-50K and RIB-30K, reference `ha/N` / `rib/N`.** The `runs/D4/global/trunk/{ha,rib}` it003 '
                 'checkpoints no longer hold half maps (D4 cleanup). Forks therefore use trunks regenerated with '
                 '`builds/D5` from the recorded native command line into `runs/D5/trunk_regen/<sp>` '
                 '(`runs/D5/regen_trunks.sh`): the regenerated it003 states reproduce the deleted originals on '
                 '49,998/50,000 (HA) and 29,998/30,000 (RIB) particles within 0.01 deg, 7 and 12 particles differing '
                 'in `rlnNrOfSignificantSamples`.')
    lines.append('')
    lines.append(ha_h)
    lines.append(ha_sep)
    lines.extend(ha_rows)
    lines.append('')
    rib_h, rib_sep, rib_rows = table('rib')
    lines.append(rib_h)
    lines.append(rib_sep)
    lines.extend(rib_rows)

    lines.append('')
    lines.append('**Decision rule (prespecified), applied to the numbers above.** Qualify if both BG runs (the single run '
                 'for CS99/FM99) pass the 0.10 A gate on both crossings against `bg/N`, the mean wall saving against '
                 'mean(N,N-2) is at least 3%, and that saving exceeds the N vs N-2 spread. `N` 119.1 s, `N-2` 121.5 s '
                 '(mean 120.3 s, spread 2.4 s, 2.0%). `FM99` 116.3 s = 4.0 s below the mean (-3.3%), 4.0 s > 2.4 s: '
                 'qualifies. `CS99` 133.6 s (+13.3 s, +11.1%), `CS95` 134.6/135.6 s (+14.3/+15.3 s, +11.9/+12.7%), '
                 '`FM95` 132.5/133.8 s (+12.2/+13.5 s, +10.1/+11.2%) and `J95` 137.4/134.4 s (+17.1/+14.1 s, '
                 '+14.2/+11.7%) save nothing and run 16 rather than 14 own updates. Only `FM99` qualifies.')
    lines.append('')
    lines.append('**Qualifying arm on HA-50K and RIB-30K** (`ha:N ha:FM99 rib:N rib:FM99`, single runs, references '
                 '`ha/N` and `rib/N`): HA -4.3% wall, d0143 +0.0166 A, d05 -0.0547 A: 0.10 A gate PASS, strict FAIL; '
                 'corrected 0.5 = 6.277 A, inside the 6.22-6.29 A native band (`ha/N` 6.332 A, outside it); W10 3.8%. '
                 'RIB -9.0% wall, d0143 -0.0095 A, d05 -0.0036 A: 0.10 A gate PASS, strict PASS; W10 2.4%.')
    lines.append('')
    lines.append('**Outcome (2026-11-28, architect):** `FM99` (`RELION_D5_FRAC_M=0.99` with the coarse target native) '
                 'is the only arm of the seven that meets the 3%/spread wall rule (all seven pass the BG 0.10 A gate); it is the only arm '
                 'tested on HA and RIB, where it passes the 0.10 A gate on both crossings and is strict on RIB, '
                 'strict-failing HA at 0.5. Both fixed coarse-parent cuts (CS99, CS95) and every `.95` setting lengthen '
                 'the BG schedule to 16 own updates and cost 10.1-14.2% wall. No default change is made here.')
    print('\n'.join(lines))


if __name__ == '__main__':
    main()
