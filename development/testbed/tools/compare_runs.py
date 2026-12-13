#!/usr/bin/env python3
"""
compare_runs.py -- compare two RELION Refine3D run_data.star files (optionally a
truth star and two maps) and emit a JSON + human-readable summary.

Usage::

    compare_runs.py A.star B.star [--truth T.star] [--sym D2]
                   [--mapA A.mrc --mapB B.mrc] [--json out.json]
                   [--pixel-size PX]

Particles are matched by ``rlnImageName``.  Reported per particle:

  * symmetry-aware angular distance in degrees (geodesic, min over the point
    group operators; RELION's own row-axes metric is also reported)
  * shift difference (Angstrom) from rlnOriginXAngst/YAngst (falls back to
    rlnOriginX/Y * pixel size)
  * delta rlnMaxValueProbDistribution, ratio rlnNrOfSignificantSamples,
    delta rlnLogLikeliContribution

Summary statistics for every quantity: median, mean, p95, max, and (angles)
the fraction above 1/2/5/10 degrees.  With ``--mapA/--mapB`` an unmasked FSC
curve is computed (resolution where FSC < 0.99 / 0.5 / 0.143) plus the maximum
voxel relative difference.
"""

import argparse
import json
import math
import os
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import starfile_np as sfp          # noqa: E402
import mrc_np as mrc               # noqa: E402
import euler_sym as es             # noqa: E402


# --------------------------------------------------------------------------- #
# helpers
# --------------------------------------------------------------------------- #
def _particles_block(sf):
    b = sf.block("particles") or sf.block("data_particles")
    if b is None:
        # single unnamed loop fallback
        for blk in sf.blocks:
            if blk.loops:
                return blk
        raise ValueError("no particle loop found")
    return b


def _load_poses(path, sym):
    """Return dict: image_name -> {rot,tilt,psi,ox,oy,maxp,nrsig,loglik} plus px."""
    sf = sfp.read_star(path)
    blk = _particles_block(sf)
    lp = blk.first_loop
    names = lp["rlnImageName"]
    have = set(lp.names())
    px = None
    opt = sf.block("optics")
    if opt is not None and opt.first_loop is not None:
        olp = opt.first_loop
        if "rlnImagePixelSize" in olp:
            px = float(olp["rlnImagePixelSize"][0])
    out = {}
    for i in range(lp.nrows):
        d = {
            "rot": float(lp["rlnAngleRot"][i]),
            "tilt": float(lp["rlnAngleTilt"][i]),
            "psi": float(lp["rlnAnglePsi"][i]),
        }
        if "rlnOriginXAngst" in have:
            d["ox"] = float(lp["rlnOriginXAngst"][i])
            d["oy"] = float(lp["rlnOriginYAngst"][i])
            d["shift_unit"] = "angst"
        elif "rlnOriginX" in have:
            d["ox"] = float(lp["rlnOriginX"][i])
            d["oy"] = float(lp["rlnOriginY"][i])
            d["shift_unit"] = "pixel"
        if "rlnMaxValueProbDistribution" in have:
            d["maxp"] = float(lp["rlnMaxValueProbDistribution"][i])
        if "rlnNrOfSignificantSamples" in have:
            d["nrsig"] = float(lp["rlnNrOfSignificantSamples"][i])
        if "rlnLogLikeliContribution" in have:
            d["loglik"] = float(lp["rlnLogLikeliContribution"][i])
        out[str(names[i])] = d
    return out, px, lp


def _stats(x):
    x = np.asarray(x, dtype=np.float64)
    if x.size == 0:
        return None
    return {
        "n": int(x.size),
        "median": float(np.median(x)),
        "mean": float(np.mean(x)),
        "p95": float(np.percentile(x, 95)),
        "max": float(np.max(x)),
        "min": float(np.min(x)),
        "std": float(np.std(x)),
    }


def _ang_stats(x):
    s = _stats(x)
    if s is None:
        return None
    x = np.asarray(x, dtype=np.float64)
    s["frac_gt_1deg"] = float(np.mean(x > 1.0))
    s["frac_gt_2deg"] = float(np.mean(x > 2.0))
    s["frac_gt_5deg"] = float(np.mean(x > 5.0))
    s["frac_gt_10deg"] = float(np.mean(x > 10.0))
    return s


def _match_and_compare(A, B, ops, px_a, px_b, px_override=None):
    common = [n for n in A.keys() if n in B]
    common.sort()
    n = len(common)
    if n == 0:
        raise ValueError("no common particles by rlnImageName")
    poseA = np.empty((n, 3))
    poseB = np.empty((n, 3))
    for k, name in enumerate(common):
        a, b = A[name], B[name]
        poseA[k] = (a["rot"], a["tilt"], a["psi"])
        poseB[k] = (b["rot"], b["tilt"], b["psi"])
    geo = es.angular_distance_geodesic_array(poseA, poseB, ops)
    ax = es.angular_distance_axes_array(poseA, poseB, ops)

    res = {"n_matched": n,
           "n_A": len(A), "n_B": len(B),
           "angdist_geodesic_deg": _ang_stats(geo),
           "angdist_axes_deg": _ang_stats(ax)}

    # shifts
    px = px_override if px_override else (px_a or px_b or 1.0)
    if all("ox" in A[name] and "ox" in B[name] for name in common):
        da = np.array([A[name]["ox"] for name in common])
        db = np.array([B[name]["ox"] for name in common])
        aya = np.array([A[name]["oy"] for name in common])
        ayb = np.array([B[name]["oy"] for name in common])
        # scale to Angstrom if stored in pixels
        fa = 1.0 if A[common[0]]["shift_unit"] == "angst" else px
        fb = 1.0 if B[common[0]]["shift_unit"] == "angst" else px
        dx = db * fb - da * fa
        dy = ayb * fb - aya * fa
        res["shift_diff_angst"] = _stats(np.sqrt(dx * dx + dy * dy))

    # metadata deltas
    if all("maxp" in A[name] and "maxp" in B[name] for name in common):
        d = np.array([B[name]["maxp"] - A[name]["maxp"] for name in common])
        res["delta_maxValueProbDistribution"] = _stats(d)
    if all("nrsig" in A[name] and "nrsig" in B[name] for name in common):
        ra = np.array([A[name]["nrsig"] for name in common])
        rb = np.array([B[name]["nrsig"] for name in common])
        with np.errstate(divide="ignore", invalid="ignore"):
            ratio = np.where(ra > 0, rb / ra, np.nan)
        res["ratio_NrOfSignificantSamples"] = _stats(ratio[~np.isnan(ratio)])
    if all("loglik" in A[name] and "loglik" in B[name] for name in common):
        d = np.array([B[name]["loglik"] - A[name]["loglik"] for name in common])
        res["delta_LogLikeliContribution"] = _stats(d)
    return res, common


# --------------------------------------------------------------------------- #
# FSC
# --------------------------------------------------------------------------- #
def _fsc(m1, m2):
    """Return (fsc_array, shell_index_array, n_pix_per_shell) up to Nyquist."""
    N = m1.shape[0]
    F1 = np.fft.rfftn(m1.astype(np.float64))
    F2 = np.fft.rfftn(m2.astype(np.float64))
    fx = np.fft.fftfreq(m1.shape[0])
    fy = np.fft.fftfreq(m1.shape[1])
    fz = np.fft.rfftfreq(m1.shape[2])
    KX, KY, KZ = np.meshgrid(fx, fy, fz, indexing="ij")
    radius = np.sqrt(KX * KX + KY * KY + KZ * KZ)
    shell = np.rint(radius * N).astype(np.int64)     # shell index in pixels
    nmax = N // 2
    num = np.bincount(shell.ravel(), weights=(F1 * np.conj(F2)).real.ravel(),
                      minlength=nmax + 1)[:nmax + 1]
    s1 = np.bincount(shell.ravel(), weights=(np.abs(F1) ** 2).ravel(),
                     minlength=nmax + 1)[:nmax + 1]
    s2 = np.bincount(shell.ravel(), weights=(np.abs(F2) ** 2).ravel(),
                     minlength=nmax + 1)[:nmax + 1]
    cnt = np.bincount(shell.ravel(), minlength=nmax + 1)[:nmax + 1]
    with np.errstate(divide="ignore", invalid="ignore"):
        fsc = np.where((s1 * s2) > 0, num / np.sqrt(s1 * s2), np.nan)
    return fsc, np.arange(nmax + 1), cnt


def _resolution_threshold(fsc, pixel_size, N, thresh):
    """First shell (scanning outward) where FSC drops below ``thresh``."""
    k = 1
    nmax = len(fsc) - 1
    while k <= nmax:
        v = fsc[k]
        if not np.isnan(v) and v < thresh:
            res = (N * pixel_size) / k if k > 0 else float("inf")
            return {"shell": int(k), "resolution_angstrom": float(res)}
        k += 1
    return {"shell": None, "resolution_angstrom": None}


def compare_maps(mapA, mapB, pixel_size=None, json_out=None):
    d1, h1 = mrc.read_mrc(mapA)
    d2, h2 = mrc.read_mrc(mapB)
    if d1.shape != d2.shape:
        raise ValueError("map shapes differ: %s vs %s" % (d1.shape, d2.shape))
    if pixel_size is None:
        pixel_size = h1.pixel_size
    N = d1.shape[0]
    fsc, shells, cnt = _fsc(d1, d2)
    res = {
        "mapA": mapA, "mapB": mapB,
        "shape": list(d1.shape),
        "pixel_size": float(pixel_size),
        "fsc": [float(v) if not np.isnan(v) else None for v in fsc],
        "shells": [int(s) for s in shells],
        "resolution_099": _resolution_threshold(fsc, pixel_size, N, 0.99),
        "resolution_05": _resolution_threshold(fsc, pixel_size, N, 0.5),
        "resolution_0143": _resolution_threshold(fsc, pixel_size, N, 0.143),
        "max_abs_diff": float(np.max(np.abs(d1.astype(np.float64) - d2.astype(np.float64)))),
    }
    denom = float(np.max(np.abs(d1.astype(np.float64))))
    res["max_voxel_relative_difference"] = (
        res["max_abs_diff"] / denom if denom > 0 else 0.0)
    return res


# --------------------------------------------------------------------------- #
# main
# --------------------------------------------------------------------------- #
def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__,
                                 formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("A")
    ap.add_argument("B")
    ap.add_argument("--truth", default=None)
    ap.add_argument("--sym", default="C1")
    ap.add_argument("--mapA", default=None)
    ap.add_argument("--mapB", default=None)
    ap.add_argument("--json", default=None)
    ap.add_argument("--pixel-size", type=float, default=None)
    args = ap.parse_args(argv)

    ops = es.symmetry_operators(args.sym)
    out = {"A": args.A, "B": args.B, "symmetry": args.sym,
           "n_operators": len(ops)}

    A, pxA, _ = _load_poses(args.A, args.sym)
    B, pxB, _ = _load_poses(args.B, args.sym)
    res, common = _match_and_compare(A, B, ops, pxA, pxB, args.pixel_size)
    out["A_vs_B"] = res

    if args.truth:
        T, pxT, _ = _load_poses(args.truth, args.sym)
        out["A_vs_truth"], _ = _match_and_compare(A, T, ops, pxA, pxT, args.pixel_size)
        out["B_vs_truth"], _ = _match_and_compare(B, T, ops, pxB, pxT, args.pixel_size)

    if args.mapA and args.mapB:
        out["maps"] = compare_maps(args.mapA, args.mapB, args.pixel_size)

    text = _render_summary(out)
    print(text)
    if args.json:
        with open(args.json, "w") as fh:
            json.dump(out, fh, indent=2)
        print("\n[json written to %s]" % args.json)
    return out


def _fmt(s, unit="", key="median"):
    if s is None:
        return "n/a"
    return "%.4g%s" % (s[key], unit)


def _render_summary(out):
    L = []
    A = out["A_vs_B"]
    L.append("== compare_runs ==")
    L.append("A = %s" % out["A"])
    L.append("B = %s" % out["B"])
    L.append("symmetry = %s (%d operators)   matched particles = %d"
             % (out["symmetry"], out["n_operators"], A["n_matched"]))
    g = A["angdist_geodesic_deg"]
    ax = A["angdist_axes_deg"]
    L.append("")
    L.append("Angular distance A vs B (degrees):")
    L.append("  geodesic  : median %.3f  mean %.3f  p95 %.3f  max %.3f"
             % (g["median"], g["mean"], g["p95"], g["max"]))
    L.append("              frac>1deg %.3f  >2deg %.3f  >5deg %.3f  >10deg %.3f"
             % (g["frac_gt_1deg"], g["frac_gt_2deg"], g["frac_gt_5deg"], g["frac_gt_10deg"]))
    L.append("  relion-axes: median %.3f  mean %.3f  p95 %.3f  max %.3f"
             % (ax["median"], ax["mean"], ax["p95"], ax["max"]))
    if "shift_diff_angst" in A:
        s = A["shift_diff_angst"]
        L.append("Shift difference (Angstrom): median %.3f  mean %.3f  p95 %.3f  max %.3f"
                 % (s["median"], s["mean"], s["p95"], s["max"]))
    if "delta_maxValueProbDistribution" in A:
        s = A["delta_maxValueProbDistribution"]
        L.append("Delta rlnMaxValueProbDistribution: median %.4g  max %.4g"
                 % (s["median"], s["max"]))
    if "ratio_NrOfSignificantSamples" in A:
        s = A["ratio_NrOfSignificantSamples"]
        L.append("Ratio rlnNrOfSignificantSamples (B/A): median %.4g  mean %.4g"
                 % (s["median"], s["mean"]))
    if "delta_LogLikeliContribution" in A:
        s = A["delta_LogLikeliContribution"]
        L.append("Delta rlnLogLikeliContribution: median %.4g  max %.4g"
                 % (s["median"], s["max"]))

    for tag in ("A_vs_truth", "B_vs_truth"):
        if tag in out:
            r = out[tag]
            g = r["angdist_geodesic_deg"]
            L.append("")
            L.append("%s: angular distance median %.3f  mean %.3f  p95 %.3f (n=%d)"
                     % (tag, g["median"], g["mean"], g["p95"], r["n_matched"]))
            if "shift_diff_angst" in r:
                L.append("   shift median %.3f A" % r["shift_diff_angst"]["median"])

    if "maps" in out:
        m = out["maps"]
        L.append("")
        L.append("Maps: shape %s  pixel %.4g A" % (m["shape"], m["pixel_size"]))
        for key, lab in (("resolution_099", "FSC<0.99"),
                         ("resolution_05", "FSC<0.5"),
                         ("resolution_0143", "FSC<0.143")):
            r = m[key]
            if r["resolution_angstrom"] is None:
                L.append("  %s: not reached (<= Nyquist %.3f A)"
                         % (lab, 2.0 * m["pixel_size"]))
            else:
                L.append("  %s: %.3f A (shell %d)"
                         % (lab, r["resolution_angstrom"], r["shell"]))
        L.append("  max abs voxel diff %.4g   max voxel relative diff %.4g"
                 % (m["max_abs_diff"], m["max_voxel_relative_difference"]))
    return "\n".join(L)


if __name__ == "__main__":
    main()
