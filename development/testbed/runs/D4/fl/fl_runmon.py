#!/usr/bin/env python3
"""Summarise runmon.csv + per-update wall/regime attribution for D4 FL/N2 runs.
Handles both pre-dbd45fca header (no ac_online column) and post-dbd45fca header (with ac_online column).
Usage: fl_runmon.py SP CKPT_MAP(e.g. N2=3,FL=10,FL-2=10) RUN_PARENT_DIR
"""
import csv, glob, os, re, statistics, sys


STACK_SIZES_GB = {
    'ha': 13107201024 / 1e9,
    'rib': 15552001024 / 1e9,
}


def star_val(p, k):
    for l in open(p):
        if l.startswith('_' + k):
            return l.split()[1]
    return None


def parse_runmon(csv_path):
    rows = []
    with open(csv_path) as f:
        rd = csv.DictReader(f)
        fieldnames = rd.fieldnames or []
        res_cols = [c for c in fieldnames if c.startswith('res_')]
        has_ac = 'ac_online' in fieldnames
        for r in rd:
            if None in r and r[None]:
                continue
            try:
                d = {
                    'epoch': int(r['epoch']),
                    'ac_online': r['ac_online'].strip() if has_ac and r.get('ac_online') is not None else None,
                    'load1': float(r['load1']),
                    'cpu_mhz': float(r['cpu_mhz']),
                    'cg_usage_s': float(r['cg_usage_s']),
                    'cg_throttled_us': int(float(r['cg_throttled_us'])),
                    'cg_file_GB': float(r['cg_file_GB']),
                    'cg_max_events': int(float(r['cg_max_events'])),
                    'sm_mhz': float(r['sm_mhz']),
                    'mem_mhz': float(r['mem_mhz']),
                    'power_w': float(r['power_w']),
                    'temp_c': float(r['temp_c']),
                    'util': float(r['util']),
                    'reasons': r['reasons'].strip(),
                    'ncompute': int(float(r['ncompute'])),
                    'res_gb': float(r[res_cols[0]]) if res_cols and r.get(res_cols[0], '') != '' else None,
                    'res_col': res_cols[0] if res_cols else None,
                }
                rows.append(d)
            except Exception:
                continue
    return rows, has_ac


def per_update_windows(arm_dir, ckpt):
    run = f'{arm_dir}/run'
    log = open(f'{arm_dir}/run.log', errors='replace').read()
    w = float(re.search(r'^WALL_SECONDS (\S+)', log, re.M).group(1))
    t0 = os.path.getmtime(f'{arm_dir}/run.log') - w
    its = sorted(int(re.search(r'it(\d+)_half1_model', p).group(1))
                 for p in glob.glob(f'{run}/run_it*_half1_model.star')
                 if not os.path.islink(p))
    its = [i for i in its if i > ckpt]
    wins = []
    prev = t0
    for i in its:
        p = f'{run}/run_it{i:03d}_half1_model.star'
        t = os.path.getmtime(p)
        o = int(star_val(f'{run}/run_it{i:03d}_sampling.star', 'rlnHealpixOrder'))
        wins.append((str(i), o, prev, t, t - prev))
        prev = t
    fm = f'{run}/run_model.star'
    if os.path.exists(fm):
        t = os.path.getmtime(fm)
        o = int(star_val(f'{run}/run_it{its[-1]:03d}_sampling.star', 'rlnHealpixOrder')) if its else None
        wins.append((f'final({its[-1]+1})', o, prev, t, t - prev))
    return wins, w


def med_mm(vals, fmt='.1f'):
    if not vals:
        return '–'
    return f"{format(statistics.median(vals), fmt)} ({format(min(vals), fmt)}–{format(max(vals), fmt)})"


def main():
    sp, ckpt_spec, parent = sys.argv[1:4]
    ckpts = {}
    for item in ckpt_spec.split(','):
        k, v = item.split('=')
        ckpts[k] = int(v)

    print(f"# RUNMON Summary ({sp.upper()})\n")
    print("## 1. Per-run runmon.csv aggregate table\n")
    print("| run | samples (active) | ac_online | sm_mhz all med (min–max) | sm_mhz active med (min–max) | "
          "power_w med (min–max) | power_w active med (min–max) | temp_c med (min–max) | reasons seen (count) | "
          "cpu_mhz med (min–max) | cg_throttled Δus | cg_max_events Δ | stack residency GB med (min–max) |")
    print("|---|---|---|---|---|---|---|---|---|---|---|---|---|")

    per_arm_detail = []
    for arm, ckpt in ckpts.items():
        d = os.path.join(parent, arm)
        rows, has_ac = parse_runmon(os.path.join(d, 'runmon.csv'))
        act = [r for r in rows if r['ncompute'] > 0]
        if has_ac:
            ac_vals = sorted(set(r['ac_online'] for r in rows))
            ac_str = ','.join(ac_vals) + f' ({len(rows)}/{len(rows)})'
        else:
            ac_str = 'pre-dbd45fca (no col; power<=29.9W/2160MHz => AC)'
        rcounts = {}
        for r in rows:
            rcounts[r['reasons']] = rcounts.get(r['reasons'], 0) + 1
        r_str = '; '.join(f'{k}:{v}' for k, v in sorted(rcounts.items()))
        th_d = rows[-1]['cg_throttled_us'] - rows[0]['cg_throttled_us'] if rows else 0
        mx_d = rows[-1]['cg_max_events'] - rows[0]['cg_max_events'] if rows else 0
        res_vals = [r['res_gb'] for r in rows if r['res_gb'] is not None]
        if res_vals:
            tot_gb = STACK_SIZES_GB.get(sp)
            pct_s = f" [{100*statistics.median(res_vals)/tot_gb:.0f}% of {tot_gb:.2f} GB]" if tot_gb else ''
            res_str = med_mm(res_vals, '.2f') + pct_s
        else:
            res_str = 'N/A (--preread_images)'
        print(f"| {arm} | {len(rows)} ({len(act)}) | {ac_str} | "
              f"{med_mm([r['sm_mhz'] for r in rows], '.0f')} | {med_mm([r['sm_mhz'] for r in act], '.0f')} | "
              f"{med_mm([r['power_w'] for r in rows], '.2f')} | {med_mm([r['power_w'] for r in act], '.2f')} | "
              f"{med_mm([r['temp_c'] for r in rows], '.0f')} | {r_str} | "
              f"{med_mm([r['cpu_mhz'] for r in rows], '.0f')} | {th_d} | {mx_d} | {res_str} |")
        per_arm_detail.append((arm, ckpt, d, rows, has_ac))

    print("\nNote: GPU clock-event reason bitmasks on NVIDIA Ada: `0x00` = none, `0x01` = GpuIdle (startup sample before MPI ranks allocate GPU), "
          "`0x04` = SwPowerCap (~30 W TGP cap on RTX 2000 Ada Laptop on AC), `0x20` = SwThermalSlowdown / burst cap (`0x24` = `0x20|0x04`). "
          "Battery power cap would clamp power much lower (~10–15 W) and drop `ac_online` to `0`.\n")

    print("## 2. Per-update wall & matched runmon samples\n")
    for arm, ckpt, d, rows, has_ac in per_arm_detail:
        wins, w = per_update_windows(d, ckpt)
        print(f"### {sp.upper()} {arm} (WALL_SECONDS = {w:.1f} s)\n")
        print("| update | order | wall s | n_samp | ac_online | sm_mhz med | power_w med | temp_c med | cpu_mhz med | load1 med | stack_res GB | reasons |")
        print("|---|---|---|---|---|---|---|---|---|---|---|---|")
        for it_lbl, o, t_start, t_end, dt in wins:
            sub = [r for r in rows if t_start - 1.0 <= r['epoch'] <= t_end + 1.0]
            ac_u = ','.join(sorted(set(r['ac_online'] for r in sub if r['ac_online'] is not None))) or ('n/a' if not has_ac else '–')
            rs_u = ','.join(sorted(set(r['reasons'] for r in sub))) if sub else '–'
            res_u = [r['res_gb'] for r in sub if r['res_gb'] is not None]
            sm_u = f"{statistics.median([r['sm_mhz'] for r in sub]):.0f}" if sub else '–'
            pw_u = f"{statistics.median([r['power_w'] for r in sub]):.2f}" if sub else '–'
            tc_u = f"{statistics.median([r['temp_c'] for r in sub]):.0f}" if sub else '–'
            cp_u = f"{statistics.median([r['cpu_mhz'] for r in sub]):.0f}" if sub else '–'
            ld_u = f"{statistics.median([r['load1'] for r in sub]):.2f}" if sub else '–'
            sr_u = f"{statistics.median(res_u):.2f}" if res_u else '–'
            print(f"| {it_lbl} | {o} | {dt:.1f} | {len(sub)} | {ac_u} | "
                  f"{sm_u} | {pw_u} | {tc_u} | {cp_u} | {ld_u} | {sr_u} | {rs_u} |")
        if sp == 'rib':
            o2 = [dt for it_lbl, o, _, _, dt in wins if o == 2 and not it_lbl.startswith('final')]
            o3 = [dt for it_lbl, o, _, _, dt in wins if o == 3 and not it_lbl.startswith('final')]
            if o2 or o3:
                print(f"\n- Regime check ({sp.upper()} {arm}): "
                      + (f"order-2 walls (it>ckpt): {[round(x,1) for x in o2]} s (fast ~39–41 s vs battery-slow ~50–55 s); " if o2 else "")
                      + (f"order-3 walls: {[round(x,1) for x in o3]} s (fast ~65–68 s vs battery-slow ~78–85 s)." if o3 else ""))
        elif sp == 'ha':
            o2 = [dt for it_lbl, o, _, _, dt in wins if o == 2 and not it_lbl.startswith('final')]
            o3 = [dt for it_lbl, o, _, _, dt in wins if o == 3 and not it_lbl.startswith('final')]
            if o2 or o3:
                print(f"\n- Regime check ({sp.upper()} {arm}): "
                      + (f"order-2 walls (it>ckpt): {[round(x,1) for x in o2]} s; " if o2 else "")
                      + (f"order-3 walls: {[round(x,1) for x in o3]} s." if o3 else ""))
        print()


if __name__ == '__main__':
    main()
