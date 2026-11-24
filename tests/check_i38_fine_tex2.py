#!/usr/bin/env python3
"""Fail closed on the bounded I38 diagnostic and matched pad-1 comparisons."""
import csv
import json
import math
from pathlib import Path
import re
import statistics
import sys


def require(ok, message):
    if not ok:
        raise SystemExit(message)


def scores(filename, mode):
    rows = re.findall(
        r"I38_FINE_TEX2_CHECK slot=(\d+) selected=(\w+) pixels=(\d+) jobs=(\d+) scores=(\d+) bit_mismatch=(\d+)",
        Path(filename).read_text(),
    )
    require(len(rows) == 32 and {int(r[0]) for r in rows} == set(range(32)), "Missing diagnostic slots")
    require(all(r[1] == mode and all(int(n) > 0 for n in r[2:5]) and int(r[5]) == 0 for r in rows),
            "Wrong dispatch, empty diagnostic, or nonzero bitwise mismatches")
    print(f"SCORE_PASS selected={mode} launches={len(rows)} scores={sum(int(r[4]) for r in rows)} "
          f"pixels={sorted({int(r[2]) for r in rows})} bit_mismatch=0")


def compare(filename, thresholds, regime, count):
    data = json.loads(Path(filename).read_text())
    caps = json.loads(Path(thresholds).read_text())["regimes"][regime]["exact_thresholds"]
    p = data["A_vs_B"]
    count = int(count)
    require(p["n_matched"] == p["n_A"] == p["n_B"] == count, "Incomplete particle match")

    def absmax(key):
        return max(abs(p[key]["min"]), abs(p[key]["max"]))

    ratio = p["ratio_NrOfSignificantSamples"]
    require(ratio["min"] == ratio["max"] == 1.0, "Significant sample count changed")
    fsc = data["maps"]["fsc"]
    require(fsc and all(x is not None and math.isfinite(x) for x in fsc), "Missing/nonfinite map FSC")
    values = {
        "ang_p95_deg": p["angdist_geodesic_deg"]["p95"],
        "frac_gt_1deg": p["angdist_geodesic_deg"]["frac_gt_1deg"],
        "shift_max_A": p["shift_diff_angst"]["max"],
        "dpmax_absmax": absmax("delta_maxValueProbDistribution"),
        "dloglik_absmax": absmax("delta_LogLikeliContribution"),
        "map_fsc_min": min(fsc),
    }
    for key, value in values.items():
        ok = value >= caps[key] if key == "map_fsc_min" else value <= caps[key]
        require(math.isfinite(value) and ok, f"{regime} {key}: {value} failed {caps[key]}")
    print(f"COMPARE_PASS {regime} n={count} {json.dumps(values, sort_keys=True)}")


def timing(root, regime):
    def read(label):
        d = Path(root) / label
        text = (d / "refine.log").read_text()
        require("I38_FINE_TEX2_CHECK" not in text, "Diagnostic active in timed case")
        wall = float(re.search(r"^WALL_SECONDS ([\d.]+)$", text, re.M)[1])
        expectation = float(re.search(r"^expectation\s*:\s*([\d.]+) sec", text, re.M)[1])
        maximization = float(re.search(r"^maximization\s*:\s*([\d.]+) sec", text, re.M)[1])
        gpu = list(csv.reader((d / "gpu.csv").open()))
        require(gpu, "No GPU samples")
        return dict(wall_s=wall, expectation_s=expectation, maximization_s=maximization,
                    gpu_clock_mhz_median=statistics.median(float(x[0]) for x in gpu),
                    gpu_temp_c_max=max(float(x[1]) for x in gpu),
                    gpu_power_w_median=statistics.median(float(x[2]) for x in gpu))

    rows = [{"pair": n, "order": "BA" if n == 2 else "AB",
             "a": read(f"{regime}-{n}-a"), "b": read(f"{regime}-{n}-b")} for n in (1, 2, 3)]
    summary = {}
    for metric in ("wall_s", "expectation_s", "maximization_s"):
        a, b = ([row[k][metric] for row in rows] for k in ("a", "b"))
        deltas = [100 * (y / x - 1) if x != 0 else None for x, y in zip(a, b)]
        summary[metric] = dict(a_median=statistics.median(a), b_median=statistics.median(b),
                               paired_pct=deltas, median_paired_pct=statistics.median(deltas)
                               if all(x is not None for x in deltas) else None)
    print(json.dumps(dict(regime=regime, rows=rows, summary=summary), indent=2, allow_nan=False))


if __name__ == "__main__":
    cmd, *args = sys.argv[1:]
    {"scores": scores, "compare": compare, "timing": timing}[cmd](*args)
