#!/usr/bin/env python3
"""B3 M3 rank screen, host part (float64). Predeclared plan (see B3 issue):

1. Spectral: real embedding A = [Re Proj | Im Proj] (O x 2P, the K = 2P GEMM operand). Two pixel-space bases:
   'unw' = eigenvectors of G = A^T A; 'wfp' = eigenvectors of Dm G Dm with Dm = diag(mean_b fp_b) (re and im lanes).
   r(eps) = smallest rank r whose omitted fraction of the fp-weighted reference energy
   E_b = sum_{o,p} fp_b[p]^2 |Proj[o,p]|^2 is <= eps for EVERY particle b (max over the 8 particles).
   (unw: A ~ A V_r V_r^T ; wfp: A ~ A Dm U_r U_r^T Dm^-1.) Complex rank (Proj^H Proj, K = 2 r_c) reported too.
2. Rank-r cross term only: score_r = seed + R + I - 2 X_r, with exact float64 R, I, seed; X_r from the basis.
   Exact = float64 direct form seed + sum_p |fp Proj - img_t|^2 on the same FP32 operands.
   Metrics vs exact: max |d(score-min)| all (o,t) and within 30 of the exact minimum; argmin identity;
   top-1000 (o,t) set loss. Same metrics for the FP32 full-rank cuBLAS GEMM (reference) and production golden.
3. Significance: w = exp(-(s - min s)), sorted descending, cumulative until > adaptive_fraction * sum
   (RELION ml_optimiser.cpp ~8172; the entry that crosses is included); significant = w >= that threshold.
   Orientation/offset priors are not in the capture and are omitted (as predeclared).
   Recall = |S_exact & S_r| / |S_exact|.
Usage: b3_rank_screen.py <outdir> [adaptive_fraction=0.999]
"""
import json
import os
import sys
import time

import numpy as np

EPS = [1e-3, 1e-4, 1e-5, 1e-6]
SIG30 = 30.0
TOPK = 1000


def load(d, name, shape):
    return np.fromfile(os.path.join(d, name), dtype=np.float32).reshape(shape)


def sig_set(s, frac):
    w = np.exp(-(s - s.min()))
    ws = np.sort(w)[::-1]
    c = np.cumsum(ws)
    k = int(np.searchsorted(c, frac * c[-1], side="right"))  # first index with c > frac*sum
    k = min(k, ws.size - 1)
    thr = ws[k]
    return w >= thr


def topk(s, k):
    return set(np.argpartition(s, k)[:k].tolist())


def metrics(ex, got, frac, S_ex, top_ex):
    mn_e, mn_g = ex.min(), got.min()
    d = np.abs((got - mn_g) - (ex - mn_e))
    near = (ex - mn_e) < SIG30
    S_g = sig_set(got, frac)
    inter = int(np.count_nonzero(S_ex & S_g))
    return {
        "max_dsmm": float(d.max()),
        "max_dsmm_sig30": float(d[near].max()),
        "argmin_same": bool(int(np.argmin(got)) == int(np.argmin(ex))),
        "exact_smm_at_argmin": float(ex[int(np.argmin(got))] - mn_e),
        "top1000_missing": len(top_ex - topk(got, TOPK)),
        "n_sig_exact": int(S_ex.sum()), "n_sig": int(S_g.sum()), "recall": inter / int(S_ex.sum()),
    }


def rank_at(omitted, eps):
    # omitted[r] = omitted fraction keeping r components (r = 0..K); nonincreasing up to rounding
    ok = np.nonzero(omitted <= eps)[0]
    return int(ok[0]) if ok.size else None


def main():
    out = sys.argv[1]
    frac = float(sys.argv[2]) if len(sys.argv) > 2 else 0.999
    res = {"adaptive_fraction": frac, "eps": EPS, "datasets": {}}
    for X in ["RG3", "G3"]:
        t0 = time.time()
        d = os.path.join(out, "dump-" + X)
        meta = json.load(open(os.path.join(d, "meta.json")))
        O, T, P, n = meta["O"], meta["T"], meta["P"], meta["n"]
        proj = load(d, "proj.f32", (O, P, 2))
        A = np.concatenate([proj[:, :, 0], proj[:, :, 1]], axis=1).astype(np.float64)  # O x 2P
        del proj
        fp = np.stack([load(d, f"fp_{i}.f32", (P,)).astype(np.float64) for i in range(n)])  # n x P
        fp2 = np.concatenate([fp, fp], axis=1)  # n x 2P (re, im lanes)
        G = A.T @ A
        # complex rank (info): Proj^H Proj eigenvalues
        Pc = A[:, :P] + 1j * A[:, P:]
        Gc = Pc.conj().T @ Pc
        del Pc
        lc = np.linalg.eigvalsh(Gc)[::-1]
        del Gc
        bases = {}
        # unweighted
        lam, V = np.linalg.eigh(G)
        lam, V = lam[::-1].clip(min=0), V[:, ::-1]
        bases["unw"] = dict(lam=lam, V=V, scale=np.ones(2 * P))
        # mean-fp weighted
        dm = fp2.mean(axis=0)
        Gw = G * dm[:, None] * dm[None, :]
        lw, U = np.linalg.eigh(Gw)
        lw, U = lw[::-1].clip(min=0), U[:, ::-1]
        bases["wfp"] = dict(lam=lw, V=U, scale=dm)
        diagG = np.diag(G)
        dres = {"O": O, "T": T, "P": P, "K_full": 2 * P, "part_ids": meta["part_ids"], "spectral": {}, "scores": {}}
        # spectral: omitted fp-weighted energy fraction per particle, per kept rank r
        for bn, b in bases.items():
            lamb, Vb, sc = b["lam"], b["V"], b["scale"]
            inv = np.where(sc > 0, 1.0 / np.where(sc > 0, sc, 1), 0.0)
            om_all = []
            for i in range(n):
                s2 = (fp2[i] * inv) ** 2  # weights in the basis coordinates (unw: fp^2)
                tot = float(np.dot(fp2[i] ** 2, diagG))
                contrib = lamb * (s2 @ (Vb ** 2))  # per component weighted energy
                suffix = np.concatenate([np.cumsum(contrib[::-1])[::-1], [0.0]])  # omitted keeping r = 0..K
                om_all.append(suffix / tot)
            om_all = np.array(om_all)  # n x (K+1)
            om_max = om_all.max(axis=0)
            ranks = {str(e): rank_at(om_max, e) for e in EPS}
            per_part = {str(e): [rank_at(om_all[i], e) for i in range(n)] for e in EPS}
            unwt = np.concatenate([np.cumsum(lamb[::-1])[::-1], [0.0]]) / lamb.sum()  # basis's own energy
            dres["spectral"][bn] = {"r_eps_max_over_particles": ranks, "r_eps_per_particle": per_part,
                                    "r_eps_own_energy": {str(e): rank_at(unwt, e) for e in EPS},
                                    "omitted_at_r": {str(r): float(om_max[r]) for r in [16, 32, 64, 128, 256, 512, 1024] if r <= 2 * P}}
            b["om_max"] = om_max
        lcs = np.concatenate([np.cumsum(lc[::-1].clip(min=0))[::-1], [0.0]]) / lc.clip(min=0).sum()
        dres["spectral"]["complex_unweighted_own_energy"] = {str(e): rank_at(lcs, e) for e in EPS}
        # coordinates of A in each basis: C = (A * scale) @ V  (O x 2P), prefix columns give rank r
        rs = sorted({r for bn in bases for r in dres["spectral"][bn]["r_eps_max_over_particles"].values() if r is not None})
        for bn, b in bases.items():
            b["C"] = (A * b["scale"][None, :]) @ b["V"]
        R_all = (A ** 2) @ (fp2.T ** 2)  # O x n  sum_p fp^2 |Proj|^2
        per = []
        for i in range(n):
            imgt = load(d, f"imgt_{i}.f32", (P, T, 2)).astype(np.float64)
            rhs = np.concatenate([imgt[:, :, 0], imgt[:, :, 1]], axis=0) * fp2[i][:, None]  # 2P x T
            I = (imgt ** 2).sum(axis=(0, 2))  # T
            seed = load(d, f"seed_{i}.f32", (O, T)).astype(np.float64)
            Xe = A @ rhs
            base = seed + R_all[:, i][:, None] + I[None, :]
            ex = (base - 2 * Xe).ravel()
            # direct-form cross-check (float64, same operands) on a 512-orientation sample
            rng = np.random.default_rng(i)
            os_ = rng.choice(O, 512, replace=False)
            pc = A[os_, :P] + 1j * A[os_, P:]
            mt = imgt[:, :, 0] + 1j * imgt[:, :, 1]
            direct = seed[os_] + (np.abs(fp[i][None, :, None] * pc[:, :, None] - mt[None, :, :]) ** 2).sum(axis=1)
            exp_vs_direct = float(np.abs(direct - ex.reshape(O, T)[os_]).max())
            S_ex = sig_set(ex, frac)
            top_ex = topk(ex, TOPK)
            golden = load(d, f"golden_{i}.f32", (O * T,)).astype(np.float64)
            g32 = load(d, f"gemm32_{i}.f32", (O * T,)).astype(np.float64)
            pr = {"part_id": meta["part_ids"][i], "expanded_vs_direct_fp64_max_abs": exp_vs_direct,
                  "golden_vs_exact_max_abs": float(np.abs(golden - ex).max()),
                  "golden": metrics(ex, golden, frac, S_ex, top_ex),
                  "fp32_gemm_full": metrics(ex, g32, frac, S_ex, top_ex), "rank": {}}
            for bn, b in bases.items():
                inv = np.where(b["scale"] > 0, 1.0 / np.where(b["scale"] > 0, b["scale"], 1), 0.0)
                Y = b["V"].T @ (rhs * inv[:, None])  # 2P x T
                pr["rank"][bn] = {}
                for r in rs:
                    Xr = b["C"][:, :r] @ Y[:r]
                    sr = (base - 2 * Xr).ravel()
                    pr["rank"][bn][str(r)] = metrics(ex, sr, frac, S_ex, top_ex)
            per.append(pr)
            print(f"{X} p{i} done {time.time() - t0:.0f}s", flush=True)
        dres["particles"] = per
        dres["ranks_evaluated"] = rs
        res["datasets"][X] = dres
        for b in bases.values():
            b.pop("C", None)
        del A, G
    json.dump(res, open(os.path.join(out, "b3_rank_screen.json"), "w"), indent=1)
    print("wrote", os.path.join(out, "b3_rank_screen.json"))


if __name__ == "__main__":
    main()
