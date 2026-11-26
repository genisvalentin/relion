#!/usr/bin/env python3
"""D4 step 1 (live part) analysis: does competing-mode mass at update u predict a large (>30 deg) jump at u+1?

Inputs: the RELION_D4_TRACE directory (d4_it<NNN>_rank<RR>.csv, format in src/d4_trace.cpp) and the run directory
(run_itNNN_data.star). Particles are joined on rlnImageName.

PREDECLARED (written before the trace run was analysed):
  jump(u+1)   = symmetry-aware angular distance between the final orientations of updates u and u+1 > 30 deg, with
                d4_trace.py's / d2s4_shadow.py's definition (RELION calculateAngularDistance), from the data.star poses.
  Q1 per consecutive pair (u, u+1) where both updates are global searches (both present in the trace):
                jump rate; AUROC of comp_dir_mass(u), 1 - top_dir_mass(u), eff_dirs(u) for jump(u+1) (also far_dir_mass,
                comp_or_mass as extra readouts); jump rate by decile of comp_dir_mass(u); for jumpers, fraction whose
                final direction at u+1 lies < 15 deg (symmetry-aware direction distance) from the competing direction
                recorded at u (plus a shuffled null: competing directions permuted among jumpers).
  Q2 per update: mean/median comp_dir_mass, fraction > 0.1, > 0.3.
  Q3 per update: sum(t_pass2) / sum(t_pass1 + t_pass2).
  GATE: AUROC(comp_dir_mass) >= 0.7 on EVERY update pair with jump rate >= 2% -> 'modes' supported; else 'grid noise'.
        (pooled AUROC over the qualifying pairs is reported alongside.)
Usage: d4_modes.py TRACE_DIR RUN_DIR OUT_PREFIX --sym D2 [--harness DIR]
"""
import argparse, csv, glob, json, re, sys
from pathlib import Path
import numpy as np

ap = argparse.ArgumentParser()
ap.add_argument('trace'); ap.add_argument('run'); ap.add_argument('out')
ap.add_argument('--sym', required=True)
ap.add_argument('--harness', default='/opt/relion-opt-tools/testbed/src/wt/HARNESS/tests')
a = ap.parse_args()
sys.path.insert(0, a.harness)
from d2s4_shadow import euler, sym_ops, ang_dist  # noqa: E402

ops = sym_ops(a.sym)
NUM = None


def load_trace(d):
    """Rows keyed by part_id (= row of run_itNNN_data.star). image_name is '?' in MPI followers (their MDimg has no
    rlnImageName); the join is validated by the final-pose cross-check against data.star."""
    by_it = {}
    for f in sorted(glob.glob(f'{d}/d4_it*_rank*.csv')):
        it = int(re.search(r'_it(\d+)_', f).group(1))
        rows = list(csv.DictReader(open(f)))
        by_it.setdefault(it, []).extend(rows)
    out = {}
    for it, rows in by_it.items():
        cols = [c for c in rows[0] if c != 'image_name']
        dat = {c: np.array([float(r[c]) for r in rows]) for c in cols}
        pid = dat['part_id'].astype(np.int64)
        assert len(set(pid)) == len(pid), f'duplicate particles in it{it}'
        o = np.argsort(pid)
        out[it] = {'pid': pid[o], **{c: v[o] for c, v in dat.items()}}
    return out


def read_rows(path):
    """data_particles in file order (row index = Experiment part_id)."""
    txt = open(path).read()
    blk = txt[txt.index('data_particles'):]
    lines = blk.splitlines()
    cols = [l.split()[0] for l in lines if l.startswith('_rln')]
    rows = [l.split() for l in lines if l.strip() and not l.startswith(('_', 'loop_', 'data_', '#'))]
    rows = [r for r in rows if len(r) == len(cols)]
    ix = {c: i for i, c in enumerate(cols)}
    out = {'name': np.array([r[ix['_rlnImageName']] for r in rows])}
    for c in ('AngleRot', 'AngleTilt', 'AnglePsi', 'NrOfSignificantSamples', 'RandomSubset'):
        out[c] = np.array([float(r[ix['_rln' + c]]) for r in rows])
    return out


def auroc(score, label):
    score = np.asarray(score, float); label = np.asarray(label, bool)
    n1, n0 = label.sum(), (~label).sum()
    if n1 == 0 or n0 == 0: return float('nan')
    order = np.argsort(score, kind='mergesort'); s = score[order]
    ranks = np.empty(len(s)); i = 0
    while i < len(s):
        j = i
        while j + 1 < len(s) and s[j + 1] == s[i]: j += 1
        ranks[i:j + 1] = (i + j) / 2 + 1; i = j + 1
    r = np.empty(len(s)); r[order] = ranks
    return float((r[label].sum() - n1 * (n1 + 1) / 2) / (n1 * n0))


def dvec(rot, tilt):
    r, t = np.radians(rot), np.radians(tilt)
    return np.stack([np.sin(t) * np.cos(r), np.sin(t) * np.sin(r), np.cos(t)], -1)


def dir_dist(rot1, tilt1, rot2, tilt2):
    v1, v2 = dvec(rot1, tilt1), dvec(rot2, tilt2)
    best = None
    for R in ops:  # row2(E R) = v^T R
        d = np.degrees(np.arccos(np.clip(np.einsum('ni,ni->n', v1, v2 @ R), -1, 1)))
        best = d if best is None else np.minimum(best, d)
    return best


T = load_trace(a.trace)
its = sorted(T)
R = Path(a.run)
P = {}
for it in its:
    p = read_rows(R / f'run_it{it:03d}_data.star')
    P[it] = p
res = {'trace_dir': a.trace, 'run_dir': a.run, 'sym': a.sym, 'iters_traced': its, 'checks': {}, 'Q1': [], 'Q2': [], 'Q3': []}

# join + cross-check trace final pose vs data.star
for it in its:
    t, p = T[it], P[it]
    idx = t['pid']
    assert idx.max() < len(p['name']), f'it{it}: part_id beyond data.star'
    t['_row'] = idx
    dd = ang_dist(euler(t['final_rot'], t['final_tilt'], t['final_psi']),
                  euler(p['AngleRot'][idx], p['AngleTilt'][idx], p['AnglePsi'][idx]), [np.eye(3)])
    res['checks'][it] = {'half_match': float(np.mean(t['half'] == p['RandomSubset'][idx])), 'n_trace': int(len(t['pid'])), 'n_star': int(len(p['name'])),
                         'pose_match_lt_0.01deg': float(np.mean(dd < 0.01)), 'pose_max_diff_deg': float(np.nanmax(dd)),
                         'nsig_match': float(np.mean(t['final_nsig'] == p['NrOfSignificantSamples'][idx])),
                         'cc': int(t['cc'].max()), 'nr_dir': int(np.median(t['nr_dir'])), 'nr_psi': int(np.median(t['nr_psi'])),
                         'nr_trans': int(np.median(t['nr_trans'])), 'path_A2_frac': float(np.mean(t['path'] == 1))}

# Q1
preds = ['comp_dir_mass', 'one_minus_top', 'eff_dirs', 'far_dir_mass', 'comp_or_mass']
POOL = []
for u in its:
    if u + 1 not in T: continue
    t0, t1 = T[u], T[u + 1]
    if not (len(t0['pid']) == len(t1['pid']) and (t0['pid'] == t1['pid']).all()): raise SystemExit('particle sets differ')
    p0, p1 = P[u], P[u + 1]
    i0, i1 = t0['_row'], t1['_row']
    dth = ang_dist(euler(p1['AngleRot'][i1], p1['AngleTilt'][i1], p1['AnglePsi'][i1]),
                   euler(p0['AngleRot'][i0], p0['AngleTilt'][i0], p0['AnglePsi'][i0]), ops)
    jump = dth > 30.
    sc = {'comp_dir_mass': t0['comp_dir_mass'], 'one_minus_top': 1 - t0['top_dir_mass'], 'eff_dirs': t0['eff_dirs'],
          'far_dir_mass': t0['far_dir_mass'], 'comp_or_mass': t0['comp_or_mass']}
    row = {'u': u, 'u1': u + 1, 'n': int(len(jump)), 'jumps': int(jump.sum()), 'jump_rate': float(jump.mean()),
           'auroc': {k: auroc(v, jump) for k, v in sc.items()}}
    # deciles of comp_dir_mass (equal-count groups after a stable sort; ties split by order)
    o = np.argsort(sc['comp_dir_mass'], kind='mergesort'); groups = np.array_split(o, 10)
    row['deciles'] = [{'lo': float(sc['comp_dir_mass'][g].min()), 'hi': float(sc['comp_dir_mass'][g].max()),
                       'n': int(len(g)), 'jump_rate': float(jump[g].mean())} for g in groups]
    if jump.any():
        has = jump & (t0['comp_dir'] >= 0)
        d = dir_dist(p1['AngleRot'][i1][has], p1['AngleTilt'][i1][has], t0['comp_dir_rot'][has], t0['comp_dir_tilt'][has])
        rng = np.random.default_rng(1); perm = rng.permutation(np.flatnonzero(has))
        dn = dir_dist(p1['AngleRot'][i1][has], p1['AngleTilt'][i1][has], t0['comp_dir_rot'][perm], t0['comp_dir_tilt'][perm])
        # also: does the jump land near the TOP direction at u+1's own coarse map? (trace top_dir at u+1)
        row['target'] = {'n_jumpers_with_comp': int(has.sum()), 'near_comp_lt15': float(np.mean(d < 15)),
                         'near_comp_lt15_shuffled_null': float(np.mean(dn < 15)),
                         'median_dist_to_comp_deg': float(np.median(d))}
    res['Q1'].append(row)
    POOL.append({**sc, 'jump': jump})

# Q2 + Q3
for u in its:
    t = T[u]; c = t['comp_dir_mass']
    res['Q2'].append({'u': u, 'n': int(len(c)), 'cc': int(t['cc'].max()), 'mean_comp': float(c.mean()), 'median_comp': float(np.median(c)),
                      'frac_comp_gt0.1': float(np.mean(c > 0.1)), 'frac_comp_gt0.3': float(np.mean(c > 0.3)),
                      'mean_far': float(t['far_dir_mass'].mean()), 'median_top_dir_mass': float(np.median(t['top_dir_mass'])),
                      'median_eff_dirs': float(np.median(t['eff_dirs'])), 'median_nsig': float(np.median(t['nsig_coarse']))})
    p1s, p2s = t['t_pass1_us'], t['t_pass2_us']
    m = (p1s >= 0) & (p2s >= 0)
    res['Q3'].append({'u': u, 'n_timed': int(m.sum()), 'pass2_share': float(p2s[m].sum() / (p1s[m] + p2s[m]).sum()) if m.any() else None,
                      'mean_pass1_ms': float(p1s[m].mean() / 1e3) if m.any() else None,
                      'mean_pass2_ms': float(p2s[m].mean() / 1e3) if m.any() else None,
                      'mean_ft_ms': float(t['t_ft_us'][m].mean() / 1e3) if m.any() else None,
                      'mean_store_ms': float(t['t_store_us'][m].mean() / 1e3) if m.any() else None,
                      'mean_trace_ms': float(t['t_trace_us'].mean() / 1e3)})

qual_all = [r for r in res['Q1'] if r['jump_rate'] >= 0.02]
# A pair whose update u is a cross-correlation iteration (--firstiter_cc) has 0/1 coarse weights: comp_dir_mass is
# identically 0, so the predictor does not exist there (AUROC = 0.5 by construction). Reported both ways.
for r in res['Q1']: r['u_is_cc'] = bool(T[r['u']]['cc'].max() > 0)
qual = [r for r in qual_all if not r['u_is_cc']]
def pooled_of(rows):
    if not rows: return {}
    idx = [res['Q1'].index(r) for r in rows]
    return {k: auroc(np.concatenate([POOL[i][k] for i in idx]), np.concatenate([POOL[i]['jump'] for i in idx])) for k in preds}
verdict_lit = ('modes' if all(r['auroc']['comp_dir_mass'] >= 0.7 for r in qual_all) else 'grid noise') if qual_all else 'undetermined'
verdict = ('modes' if all(r['auroc']['comp_dir_mass'] >= 0.7 for r in qual) else 'grid noise') if qual else 'undetermined (no evaluable pair with jump rate >= 2%)'
pooled_auc = pooled_of(qual)
res['gate'] = {'qualifying_pairs_literal': [f"{r['u']}->{r['u1']}" for r in qual_all],
               'verdict_literal_incl_cc_pair': verdict_lit,
               'qualifying_pairs_evaluable': [f"{r['u']}->{r['u1']}" for r in qual],
               'auroc_comp_dir_mass': {f"{r['u']}->{r['u1']}": r['auroc']['comp_dir_mass'] for r in qual_all},
               'pooled_auroc_evaluable': pooled_auc, 'verdict': verdict}
Path(a.out + '.json').write_text(json.dumps(res, indent=1))

f3 = lambda x: '—' if x is None or (isinstance(x, float) and np.isnan(x)) else f'{x:.3f}'
L = ['# D4 step 1 — posterior-mode trace analysis', '', f'trace `{a.trace}`, run `{a.run}`, sym {a.sym}. Script `tests/d4_modes.py` (predeclared questions in its docstring).', '',
     '## Join checks (trace final pose vs run_itNNN_data.star)', '',
     '| it | n trace | n star | cc | nr_dir × nr_psi × nr_trans | pose match (<0.01°) | max Δ (°) | nsig match | half match | A2 path frac |', '|---|---|---|---|---|---|---|---|---|---|']
for it, c in res['checks'].items():
    L.append(f"| {it} | {c['n_trace']} | {c['n_star']} | {c['cc']} | {c['nr_dir']}×{c['nr_psi']}×{c['nr_trans']} | {c['pose_match_lt_0.01deg']:.4f} | {c['pose_max_diff_deg']:.3g} | {c['nsig_match']:.4f} | {c['half_match']:.4f} | {c['path_A2_frac']:.2f} |")
L += ['', '## Q1 — competing-mode mass at u vs jump (>30°) at u+1', '',
      '| u→u+1 | n | jumps | jump rate | AUROC comp_dir_mass | AUROC 1−top | AUROC eff_dirs | AUROC far_dir_mass | AUROC comp_or_mass | jumpers near comp dir (<15°) | shuffled null | median dist to comp (°) |',
      '|---|---|---|---|---|---|---|---|---|---|---|---|']
for r in res['Q1']:
    tg = r.get('target', {})
    L.append(f"| {r['u']}→{r['u1']} | {r['n']} | {r['jumps']} | {r['jump_rate']:.4f} | {f3(r['auroc']['comp_dir_mass'])} | {f3(r['auroc']['one_minus_top'])} | {f3(r['auroc']['eff_dirs'])} | {f3(r['auroc']['far_dir_mass'])} | {f3(r['auroc']['comp_or_mass'])} | "
             f"{f3(tg.get('near_comp_lt15'))} (n={tg.get('n_jumpers_with_comp', 0)}) | {f3(tg.get('near_comp_lt15_shuffled_null'))} | {f3(tg.get('median_dist_to_comp_deg'))} |")
L += ['', '### Jump rate by decile of comp_dir_mass(u) (equal-count groups; range of comp mass in brackets)', '',
      '| u→u+1 | ' + ' | '.join(f'D{i + 1}' for i in range(10)) + ' |', '|---|' + '---|' * 10]
for r in res['Q1']:
    L.append(f"| {r['u']}→{r['u1']} | " + ' | '.join(f"{d['jump_rate']:.3f} [{d['lo']:.2g}–{d['hi']:.2g}]" for d in r['deciles']) + ' |')
L += ['', '## Q2 — population summaries per update', '',
      '| u | n | cc | mean comp | median comp | frac comp>0.1 | frac comp>0.3 | mean far mass | median top dir mass | median eff dirs | median nsig |', '|---|---|---|---|---|---|---|---|---|---|---|']
for r in res['Q2']:
    L.append(f"| {r['u']} | {r['n']} | {r['cc']} | {r['mean_comp']:.4f} | {r['median_comp']:.4f} | {r['frac_comp_gt0.1']:.4f} | {r['frac_comp_gt0.3']:.4f} | {r['mean_far']:.4f} | {r['median_top_dir_mass']:.4f} | {r['median_eff_dirs']:.3g} | {r['median_nsig']:.0f} |")
L += ['', '## Q3 — pass-2 share of per-particle E-step (host wall, trace overhead excluded)', '',
      '| u | n timed | pass2 / (pass1+pass2) | mean pass1 (ms) | mean pass2 (ms) | mean FT/CTF (ms) | mean storeWS (ms) | mean trace overhead (ms) |', '|---|---|---|---|---|---|---|---|']
for r in res['Q3']:
    L.append(f"| {r['u']} | {r['n_timed']} | {f3(r['pass2_share'])} | {f3(r['mean_pass1_ms'])} | {f3(r['mean_pass2_ms'])} | {f3(r['mean_ft_ms'])} | {f3(r['mean_store_ms'])} | {f3(r['mean_trace_ms'])} |")
g = res['gate']
L += ['', '## Gate', '',
      f"Pairs with jump rate ≥ 2%: {', '.join(g['qualifying_pairs_literal']) or 'none'}; AUROC(comp_dir_mass): "
      + ', '.join(f'{k} {v:.3f}' for k, v in g['auroc_comp_dir_mass'].items()) + '.',
      f"- Literal rule over all of them: **{g['verdict_literal_incl_cc_pair']}** — but update 1 is the --firstiter_cc iteration (0/1 coarse weights, comp_dir_mass ≡ 0), so its pair cannot test the predictor.",
      f"- Evaluable pairs (u not a CC iteration): {', '.join(g['qualifying_pairs_evaluable']) or 'none'}; pooled AUROC: "
      + ', '.join(f'{k} {v:.3f}' for k, v in g['pooled_auroc_evaluable'].items()) + '.', '',
      f"**Verdict on evaluable pairs (AUROC ≥ 0.7 on every pair with jump rate ≥ 2%): {g['verdict']}**", '']
Path(a.out + '.md').write_text('\n'.join(L))
print('\n'.join(L))
