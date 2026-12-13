#!/usr/bin/env python3
"""
report.py -- record a run in the audit results store.

Reads a ``result.json`` produced by run_regime.sh (and optionally a compare_runs
JSON), appends **one JSON line** to ``<results>/results.jsonl`` and writes a
markdown report next to it.  The results directory is created if missing.

Usage::

    report.py RESULT.json [--compare COMPARE.json] [--results-dir DIR]
              [--title "..."]

Default results dir: /workspace/projects/RELION-opt/RELION-CUDA-Audit/_results
"""

import argparse
import json
import os
import re
import socket
import time
from datetime import datetime, timezone

DEFAULT_RESULTS_DIR = "/workspace/projects/RELION-opt/RELION-CUDA-Audit/_results"


def _slug(s):
    return re.sub(r"[^A-Za-z0-9._-]+", "_", str(s)).strip("_") or "run"


def _g(d, *keys, default=None):
    cur = d
    for k in keys:
        if not isinstance(cur, dict) or k not in cur or cur[k] is None:
            return default
        cur = cur[k]
    return cur


def build_record(result, compare=None, title=None, host=None):
    """Flatten result.json (+ optional compare) into one results.jsonl record."""
    rec = {
        "timestamp_utc": datetime.now(timezone.utc).isoformat(),
        "title": title,
        "tag": result.get("tag"),
        "regime": result.get("regime"),
        "regime_script": result.get("regime_script"),
        "install_prefix": result.get("install_prefix"),
        "git_sha": result.get("git_sha"),
        "repeats": result.get("repeats"),
        "dry_run": result.get("dry_run"),
        "success": result.get("success"),
        "host": host or socket.gethostname(),
    }
    w = result.get("wall_time_seconds")
    if w:
        rec["wall_time_seconds_median"] = w.get("median")
        rec["wall_time_seconds_iqr"] = w.get("iqr")
    timers = result.get("timers_seconds") or {}
    rec["timers_seconds_median"] = {k: v.get("median") for k, v in sorted(timers.items())}
    gpu = result.get("gpu") or {}
    if gpu:
        rec["gpu_sm_clock_mhz_median"] = _g(gpu, "sm_clock_mhz", "median")
        rec["gpu_temperature_c_median"] = _g(gpu, "temperature_c", "median")
        rec["gpu_power_w_median"] = _g(gpu, "power_w", "median")

    if compare:
        ab = compare.get("A_vs_B", {})
        rec["compare"] = {
            "symmetry": compare.get("symmetry"),
            "n_operators": compare.get("n_operators"),
            "n_matched": ab.get("n_matched"),
            "angdist_geodesic_median_deg": _g(ab, "angdist_geodesic_deg", "median"),
            "angdist_geodesic_p95_deg": _g(ab, "angdist_geodesic_deg", "p95"),
            "angdist_geodesic_max_deg": _g(ab, "angdist_geodesic_deg", "max"),
            "angdist_axes_median_deg": _g(ab, "angdist_axes_deg", "median"),
            "shift_median_angst": _g(ab, "shift_diff_angst", "median"),
            "delta_maxp_median": _g(ab, "delta_maxValueProbDistribution", "median"),
            "ratio_nrsig_median": _g(ab, "ratio_NrOfSignificantSamples", "median"),
            "delta_loglik_median": _g(ab, "delta_LogLikeliContribution", "median"),
        }
        if "maps" in compare:
            m = compare["maps"]
            rec["compare"]["map_resolution_0143"] = _g(m, "resolution_0143", "resolution_angstrom")
            rec["compare"]["map_resolution_05"] = _g(m, "resolution_05", "resolution_angstrom")
            rec["compare"]["map_max_rel_diff"] = m.get("max_voxel_relative_difference")
    return rec


def render_markdown(rec, result, compare=None):
    L = []
    title = rec.get("title") or ("%s / %s" % (rec.get("tag"), rec.get("regime")))
    L.append("# %s" % title)
    L.append("")
    L.append("- tag: `%s`" % rec.get("tag"))
    L.append("- regime: `%s` (%s)" % (rec.get("regime"), rec.get("regime_script")))
    L.append("- install prefix: `%s`" % rec.get("install_prefix"))
    L.append("- git SHA: `%s`" % (rec.get("git_sha") or "(unset)"))
    L.append("- repeats: %s   dry-run: %s   success: %s"
             % (rec.get("repeats"), rec.get("dry_run"), rec.get("success")))
    L.append("- recorded: %s on %s" % (rec.get("timestamp_utc"), rec.get("host")))
    L.append("")
    w = result.get("wall_time_seconds")
    L.append("## Wall time")
    if w:
        L.append("median **%.3f s** (IQR %.3f s, min %.3f, max %.3f, n=%d)"
                 % (w["median"], w["iqr"], w["min"], w["max"], w["n"]))
    else:
        L.append("n/a")
    L.append("")

    timers = result.get("timers_seconds") or {}
    if timers:
        L.append("## Timers (median seconds across repeats)")
        L.append("")
        L.append("| timer | median s | IQR s | min | max |")
        L.append("|---|---:|---:|---:|---:|")
        for k, v in sorted(timers.items()):
            L.append("| `%s` | %.4f | %.4f | %.4f | %.4f |"
                     % (k, v["median"], v["iqr"], v["min"], v["max"]))
        L.append("")
    pi = result.get("per_iteration_seconds") or []
    if pi:
        L.append("## Per-iteration wall clock (s)")
        for i, vals in enumerate(pi):
            L.append("- rep%d: %s" % (i + 1, ", ".join("%.3f" % v for v in vals)))
        L.append("")

    gpu = result.get("gpu")
    if gpu:
        L.append("## GPU")
        L.append("- sm clock median %.1f MHz (min %.1f, max %.1f)"
                 % (gpu["sm_clock_mhz"]["median"], gpu["sm_clock_mhz"]["min"], gpu["sm_clock_mhz"]["max"]))
        L.append("- temperature median %.1f C" % gpu["temperature_c"]["median"])
        L.append("- power median %.1f W" % gpu["power_w"]["median"])
        L.append("- %d samples" % gpu.get("n_samples", 0))
        L.append("")

    if compare:
        ab = compare.get("A_vs_B", {})
        g = ab.get("angdist_geodesic_deg") or {}
        L.append("## compare_runs (symmetry %s, %s operators, %s matched)"
                 % (compare.get("symmetry"), compare.get("n_operators"), ab.get("n_matched")))
        L.append("")
        L.append("| metric | median | p95 | max |")
        L.append("|---|---:|---:|---:|")
        L.append("| angular distance, geodesic (deg) | %.4f | %.4f | %.4f |"
                 % (g.get("median", float("nan")), g.get("p95", float("nan")), g.get("max", float("nan"))))
        a = ab.get("angdist_axes_deg") or {}
        L.append("| angular distance, relion-axes (deg) | %.4f | %.4f | %.4f |"
                 % (a.get("median", float("nan")), a.get("p95", float("nan")), a.get("max", float("nan"))))
        s = ab.get("shift_diff_angst")
        if s:
            L.append("| shift difference (A) | %.4f | %.4f | %.4f |"
                     % (s["median"], s["p95"], s["max"]))
        L.append("")
        if "maps" in compare:
            m = compare["maps"]
            L.append("### Maps")
            for key, lab in (("resolution_099", "FSC<0.99"),
                             ("resolution_05", "FSC<0.5"),
                             ("resolution_0143", "FSC<0.143")):
                r = m.get(key, {})
                res = r.get("resolution_angstrom")
                L.append("- %s: %s" % (lab, ("%.3f A" % res) if res else "not reached"))
            L.append("- max voxel relative difference: %.4g" % m.get("max_voxel_relative_difference", float("nan")))
            L.append("")
    return "\n".join(L) + "\n"


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__,
                                 formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("result_json")
    ap.add_argument("--compare", default=None)
    ap.add_argument("--results-dir", default=DEFAULT_RESULTS_DIR)
    ap.add_argument("--title", default=None)
    args = ap.parse_args(argv)

    with open(args.result_json) as fh:
        result = json.load(fh)
    compare = None
    if args.compare:
        with open(args.compare) as fh:
            compare = json.load(fh)

    os.makedirs(args.results_dir, exist_ok=True)
    rec = build_record(result, compare, args.title)

    jsonl = os.path.join(args.results_dir, "results.jsonl")
    with open(jsonl, "a") as fh:
        fh.write(json.dumps(rec, sort_keys=True) + "\n")

    name = "%s__%s.md" % (_slug(rec.get("tag")), _slug(rec.get("regime")))
    md_path = os.path.join(args.results_dir, name)
    with open(md_path, "w") as fh:
        fh.write(render_markdown(rec, result, compare))

    print("appended 1 line to %s" % jsonl)
    print("wrote %s" % md_path)
    return {"record": rec, "markdown": md_path, "jsonl": jsonl}


if __name__ == "__main__":
    main()
