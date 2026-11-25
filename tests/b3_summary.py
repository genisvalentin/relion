#!/usr/bin/env python3
"""B3 M3 rank screen: Markdown summary + gate verdict from b3_rank_screen.json. Usage: b3_summary.py <outdir>"""
import json
import os
import sys

import numpy as np

out = sys.argv[1]
r = json.load(open(os.path.join(out, "b3_rank_screen.json")))
GATE_ERR = 1.5e-3
L = [f"# B3 M3 rank screen (adaptive_fraction {r['adaptive_fraction']})", ""]
go_any = False
stop = False
for X, d in r["datasets"].items():
    P, K = d["P"], d["K_full"]
    A = np.fromfile(os.path.join(out, f"dump-{X}", "proj.f32"), dtype=np.float32).reshape(d["O"], P, 2)
    nz = int(K - (A == 0).all(axis=0).sum())
    del A
    L += [f"## {X}: O={d['O']} T={d['T']} P={P}, full K=2P={K}; real dims with Proj not identically 0: {nz}", "",
          "| eps | r unw (max over 8) | 2P/r unw | r wfp (max over 8) | 2P/r wfp | r unw own-energy | r complex own-energy (K=2r) |",
          "|---|---|---|---|---|---|---|"]
    for e in r["eps"]:
        ru = d["spectral"]["unw"]["r_eps_max_over_particles"][str(e)]
        rw = d["spectral"]["wfp"]["r_eps_max_over_particles"][str(e)]
        L.append(f"| {e:g} | {ru} | {K / ru:.2f} | {rw} | {K / rw:.2f} | {d['spectral']['unw']['r_eps_own_energy'][str(e)]} | "
                 f"{d['spectral']['complex_unweighted_own_energy'][str(e)]} |")
    r5 = min(d["spectral"]["unw"]["r_eps_max_over_particles"]["1e-05"], d["spectral"]["wfp"]["r_eps_max_over_particles"]["1e-05"])
    p = d["particles"]
    L += ["", "| scores | max d(s-min) all | max d(s-min) <30 | argmin same | max top1000 missing | min recall | sig sizes exact |",
          "|---|---|---|---|---|---|---|"]
    for k in ["golden", "fp32_gemm_full"]:
        L.append(f"| {k} | {max(x[k]['max_dsmm'] for x in p):.3g} | {max(x[k]['max_dsmm_sig30'] for x in p):.3g} | "
                 f"{sum(x[k]['argmin_same'] for x in p)}/8 | {max(x[k]['top1000_missing'] for x in p)} | "
                 f"{min(x[k]['recall'] for x in p):.4f} | {[x[k]['n_sig_exact'] for x in p]} |")
    for bn in ["unw", "wfp"]:
        for rr in d["ranks_evaluated"]:
            m = [x["rank"][bn][str(rr)] for x in p]
            L.append(f"| {bn} r={rr} (2P/r={K / rr:.2f}) | {max(a['max_dsmm'] for a in m):.3g} | {max(a['max_dsmm_sig30'] for a in m):.3g} | "
                     f"{sum(a['argmin_same'] for a in m)}/8 | {max(a['top1000_missing'] for a in m)} | {min(a['recall'] for a in m):.4f} | |")
    L.append("")
    L.append(f"expanded-vs-direct float64 max |d| {max(x['expanded_vs_direct_fp64_max_abs'] for x in p):.3g}; "
             f"golden(v3) vs float64 exact max |d| {max(x['golden_vs_exact_max_abs'] for x in p):.3g}")
    L.append("")
    d["_stop_r5"] = r5
# gate (per predeclared plan): GO iff some evaluated r passes on all 16 particles with recall 1, sig30 err <= 1.5e-3, 2P/r >= 3
# STOP iff r(1e-5) >= 2P/3 (r counted in real GEMM-K units; full K = 2P, so this is 2P/r <= 3)
passing = {}
for X, d in r["datasets"].items():
    K = d["K_full"]
    for bn in ["unw", "wfp"]:
        for rr in d["ranks_evaluated"]:
            m = [x["rank"][bn][str(rr)] for x in d["particles"]]
            ok = all(a["recall"] == 1.0 and a["max_dsmm_sig30"] <= GATE_ERR for a in m) and K / rr >= 3
            if ok:
                passing.setdefault(X, []).append((bn, rr))
go = all(X in passing for X in r["datasets"])
L.append("## Gate")
for X, d in r["datasets"].items():
    K = d["K_full"]
    st = d["_stop_r5"] >= K / 3
    L.append(f"- {X}: r(1e-5) = {d['_stop_r5']} (best basis), 2P/r = {K / d['_stop_r5']:.2f}; STOP threshold 2P/3 = {K / 3:.0f} -> "
             f"{'STOP' if st else 'no stop'}; ranks passing all GO conditions on all 8: {passing.get(X, [])}")
L.append(f"- VERDICT: {'GO' if go else 'STOP'}")
print("\n".join(L))
