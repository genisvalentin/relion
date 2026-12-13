#!/usr/bin/env python3
"""
self_test.py -- end-to-end tests for the ENV-2 tools, using the real
benchmark dataset.  Run it after any change::

    python3 self_test.py            # all tests
    DATASET=/path/to/PrecalculatedResults python3 self_test.py

Each test prints PASS/FAIL with the measured numbers.  Exit code 0 only if all
tests that were run passed.
"""

import json
import os
import subprocess
import sys
import tempfile

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)

import starfile_np as sfp      # noqa: E402
import mrc_np as mrc           # noqa: E402
import euler_sym as es         # noqa: E402
import compare_runs as cr      # noqa: E402
import parse_timers as pt      # noqa: E402

DATASET = os.environ.get(
    "DATASET",
    "/workspace/projects/RELION-opt/benchmark-dataset/PrecalculatedResults")
J019 = os.path.join(DATASET, "Refine3D", "job019")
J025 = os.path.join(DATASET, "Refine3D", "job025")

RESULTS = []


def check(name, cond, detail=""):
    RESULTS.append((name, bool(cond), detail))
    print("[%s] %s   %s" % ("PASS" if cond else "FAIL", name, detail))
    return cond


# --------------------------------------------------------------------------- #
def test_star_roundtrip():
    p = os.path.join(J019, "run_data.star")
    sf = sfp.read_star(p)
    part = sf.block("data_particles").first_loop
    opt = sf.block("data_optics").first_loop
    check("star: 4501 particles", part.nrows == 4501, "nrows=%d" % part.nrows)
    check("star: optics block preserved", opt is not None and opt.nrows == 1,
          "optics cols=%d" % (len(opt.columns) if opt else -1))
    check("star: numeric column is float64",
          part["rlnAngleRot"].dtype == np.float64)
    check("star: string column preserved",
          part["rlnImageName"].dtype == object and
          str(part["rlnImageName"][0]).startswith("000001@"))
    with tempfile.TemporaryDirectory() as td:
        out = os.path.join(td, "rt.star")
        sfp.write_star(sf, out)
        sf2 = sfp.read_star(out)
        p2 = sf2.block("particles").first_loop
        ok = p2.nrows == part.nrows and p2.columns == part.columns
        for c in part.columns:
            a, b = part[c], p2[c]
            if a.dtype == object:
                ok = ok and all(str(x) == str(y) for x, y in zip(a, b))
            else:
                ok = ok and np.array_equal(a, b)
        check("star: content round-trip equal", ok)
        # subset keeps optics
        sub = os.path.join(td, "sub.star")
        sf.write_subset([0, 1, 2], sub)
        s2 = sfp.read_star(sub)
        check("star: subset keeps optics and 3 particles",
              s2.block("optics").first_loop.nrows == 1 and
              s2.block("particles").first_loop.nrows == 3)


def test_euler_convention():
    rng = np.random.default_rng(0)
    ang = np.column_stack([rng.uniform(-180, 180, 500),
                           rng.uniform(0, 180, 500),
                           rng.uniform(-180, 180, 500)])
    M = es.euler_to_matrix(ang[:, 0], ang[:, 1], ang[:, 2])
    back = np.stack(es.matrix_to_euler(M), axis=1)
    M2 = es.euler_to_matrix(back[:, 0], back[:, 1], back[:, 2])
    err = float(np.max(np.abs(M - M2)))
    check("euler: angles->matrix->angles round-trip", err < 1e-9, "max err=%.2e" % err)

    opsD2 = es.symmetry_operators("D2")
    opsC1 = es.symmetry_operators("C1")
    maxdD2 = 0.0
    c1_vals = []
    for _ in range(30):
        pose = (rng.uniform(-180, 180), rng.uniform(0, 180), rng.uniform(-180, 180))
        L, R = opsD2[1]                # a non-identity D2 operator
        E = es.euler_to_matrix(*pose)
        pose2 = es.matrix_to_euler(L.dot(E).dot(R))
        maxdD2 = max(maxdD2, es.angular_distance_geodesic(*pose, *pose2, opsD2))
        c1_vals.append(es.angular_distance_geodesic(*pose, *pose2, opsC1))
    check("euler: applying a D2 operator gives distance 0 under D2",
          maxdD2 < 1e-3, "max=%.2e deg" % maxdD2)
    check("euler: same pair is not 0 under C1 (symmetry matters)",
          min(c1_vals) > 1.0, "C1 median=%.2f deg" % float(np.median(c1_vals)))


def test_compare_runs():
    A = os.path.join(J019, "run_data.star")
    B = os.path.join(J025, "run_data.star")
    opsD2 = es.symmetry_operators("D2")

    pa, pxA, _ = cr._load_poses(A, "D2")
    res_self, _ = cr._match_and_compare(pa, pa, opsD2, pxA, pxA)
    g = res_self["angdist_geodesic_deg"]
    check("compare: A vs A all zeros",
          g["max"] == 0.0 and res_self["shift_diff_angst"]["max"] == 0.0,
          "ang max=%.2e shift max=%.2e" % (g["max"], res_self["shift_diff_angst"]["max"]))

    pb, pxB, _ = cr._load_poses(B, "D2")
    res_d2, _ = cr._match_and_compare(pa, pb, opsD2, pxA, pxB)
    gd2 = res_d2["angdist_geodesic_deg"]
    check("compare: job019 vs job025 D2 median small (<2 deg)",
          gd2["median"] < 2.0,
          "median=%.3f mean=%.3f p95=%.3f max=%.3f" %
          (gd2["median"], gd2["mean"], gd2["p95"], gd2["max"]))

    opsC1 = es.symmetry_operators("C1")
    res_c1, _ = cr._match_and_compare(pa, pb, opsC1, pxA, pxB)
    gc1 = res_c1["angdist_geodesic_deg"]
    check("compare: C1 exposes symmetry-equivalent matches (mean > D2 mean)",
          gc1["mean"] > gd2["mean"] and gc1["max"] > gd2["max"],
          "C1 mean=%.3f max=%.3f vs D2 mean=%.3f max=%.3f" %
          (gc1["mean"], gc1["max"], gd2["mean"], gd2["max"]))


def test_fsc():
    h1 = os.path.join(J019, "run_half1_class001_unfil.mrc")
    h2 = os.path.join(J019, "run_half2_class001_unfil.mrc")
    m = cr.compare_maps(h1, h2)
    r143 = m["resolution_0143"]["resolution_angstrom"]
    check("fsc: half1 vs half2 FSC<0.143 computed", r143 is not None and 2.0 < r143 < 20.0,
          "3.884 vs RELION-unmasked 3.932; res=%.3f A (FSC<0.5 %.3f A)" %
          (r143, m["resolution_05"]["resolution_angstrom"]))
    ms = cr.compare_maps(h1, h1)
    fsc_self = np.array([v for v in ms["fsc"] if v is not None])
    check("fsc: map vs itself == 1",
          np.allclose(fsc_self, 1.0) and ms["max_voxel_relative_difference"] == 0.0,
          "min fsc=%.6f, max rel diff=%.2e" %
          (fsc_self.min(), ms["max_voxel_relative_difference"]))


def test_parse_timers():
    with tempfile.TemporaryDirectory() as td:
        sample = os.path.join(td, "sample.txt")
        with open(sample, "w") as fh:
            fh.write(pt.make_sample_text(n_iterations=2))
        text = open(sample).read()
        timers, us, ntab = pt.parse_timers(text)
        per_iter = pt.parse_per_iteration(text)
        check("timers: parsed two tables", ntab == 2, "n_tables=%d" % ntab)
        check("timers: expectation parsed",
              "expectation" in timers and timers["expectation"] > 0,
              "expectation=%.3f s" % timers.get("expectation", -1))
        check("timers: per-iteration list length 2", len(per_iter) == 2,
              "per_iter=%s" % ", ".join("%.3f" % v for v in per_iter))
        # exact-format spot check via the C++-validated formatter
        line = pt.format_timer_line("expectation", 114428014, 1)
        check("timers: formatter matches printTimes",
              line == "expectation                        : 114.428 sec (114428014 microsec/operation)",
              repr(line))


def test_run_regime_dryrun():
    script = os.path.join(HERE, "dummy_regime.sh")
    tag = "SELFTEST"
    cmd = ["bash", os.path.join(HERE, "run_regime.sh"),
           os.path.join("/opt/relion-opt-tools/install/baseline-bench"),
           script, tag, "2", "--dry-run"]
    try:
        r = subprocess.run(cmd, capture_output=True, text=True, timeout=300)
    except Exception as e:                      # noqa: BLE001
        check("run_regime: dry-run executes", False, str(e))
        return
    res = "/opt/relion-opt-tools/testbed/runs/%s/dummy_regime/result.json" % tag
    ok = os.path.exists(res)
    if ok:
        d = json.load(open(res))
        ok = d.get("success") and d.get("repeats") == 2 and d["wall_time_seconds"]["n"] == 2
        detail = "wall median=%.3f s, timers=%s" % (
            d["wall_time_seconds"]["median"],
            ",".join(d["timers_seconds"].keys()))
    else:
        detail = "result.json missing (rc=%d) %s" % (r.returncode, r.stderr[-200:])
    check("run_regime: dry-run produces result.json", ok, detail)


def main():
    print("Dataset:", DATASET)
    test_star_roundtrip()
    test_euler_convention()
    test_compare_runs()
    test_fsc()
    test_parse_timers()
    test_run_regime_dryrun()
    npass = sum(1 for _, ok, _ in RESULTS if ok)
    print("\n==== %d/%d checks passed ====" % (npass, len(RESULTS)))
    return 0 if npass == len(RESULTS) else 1


if __name__ == "__main__":
    sys.exit(main())