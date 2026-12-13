#!/usr/bin/env python3
"""res_by_iter.py - per-specimen side-by-side per-iteration resolution table for D4.

Reads the per-run JSON produced by `refine_report.py table` (reports/<sp>/tables/<flat>.json)
and writes reports/<sp>/resolution_by_iteration.md:

  rows    = iteration number (from the common fork point it003 onward)
  columns = one representative run per strategy
  cell    = res_A (hp)   res_A = half1 rlnCurrentResolution, hp = HEALPix order
            '*'  marks a local-search iteration (orientational prior on)
            bold marks the last global (non-local) iteration of that run

Usage: python3 reports/res_by_iter.py [--from-iter 3]
"""
import argparse
import json
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))

# specimen -> list of (column label, run path relative to runs/D4, note)
SPECIMENS = {
    "bg": [
        ("native", "pass3b/bg2/cnf-1", "native cont repeat (cnf-1)"),
        ("native-trunk2", "fp3/trunk/bg", "native trunk rebuilt 2026-11-28 (fork parent of FP3)"),
        ("p3g", "pass3b/bg2/p3g-1", "pass 3 global"),
        ("p3f", "pass3b/bg2/p3f-1", "pass 3 global + local (no flags)"),
        ("F", "fm/bg/F", "flags F"),
        ("M2", "m2/bg/M2", "mover M2"),
        ("MG2", "m2/bg/MG2", "mover MG2"),
        ("FL", "fl/bg/FL", "continued from N2 it010"),
        ("PL", "ladder/bg/PL-v", "ladder only"),
        ("PLF", "ladder/bg/PLF-v", "ladder + auto flags"),
        ("FP3", "fp3/bg/FP3", "flags + pass 3 global+local"),
        ("GO", "global/bg/GO", "global-only pass ladder (D4G)"),
        ("GOF", "global/bg/GOF", "global-only ladder + auto flags (D4G)"),
    ],
    "ha": [
        ("native", "pass3c/ha/cont", "native cont repeat"),
        ("native-trunk2", "fp3/trunk/ha", "native trunk rebuilt 2026-11-28 (fork parent of FP3)"),
        ("p3g", "pass3c/ha/p3g", "pass 3 global"),
        ("p3f", "pass3c/ha/p3f", "pass 3 global + local (no flags)"),
        ("F", "fm/ha/F", "flags F"),
        ("M2", "m2/ha/M2", "mover M2"),
        ("MG2", "m2/ha/MG2", "mover MG2"),
        ("FL", "fl/ha/FL", "continued from N2"),
        ("PL", "ladder/ha/PL", "ladder only"),
        ("PLF", "ladder/ha/PLF-b", "ladder + auto flags, fixed build (PLF-b)"),
        ("FP3", "fp3/ha/FP3", "flags + pass 3 global+local"),
        ("GO", "global/ha/GO", "global-only pass ladder (D4G)"),
        ("GOF", "global/ha/GOF", "global-only ladder + auto flags (D4G)"),
        ("native-trunk3", "global/trunk/ha", "native trunk re-run 2026-11-28 (GO fork parent)"),
    ],
    "rib": [
        ("native", "pass3c/rib/cont", "native cont repeat"),
        ("native-trunk2", "fp3/trunk/rib", "native trunk rebuilt 2026-11-28 (fork parent of FP3)"),
        ("p3g", "pass3c/rib/p3g", "pass 3 global"),
        ("p3f", "pass3c/rib/p3f", "pass 3 global + local (no flags)"),
        ("F", "fm/rib/F", "flags F"),
        ("M2", "m2/rib/M2", "mover M2"),
        ("MG2", "m2/rib/MG2", "mover MG2"),
        ("FL", "fl/rib/FL", "continued from N2"),
        ("PL", "ladder/rib/PL", "ladder only"),
        ("PLF", "ladder/rib/PLF", "ladder + auto flags"),
        ("FP3", "fp3/rib/FP3", "flags + pass 3 global+local"),
        ("GO", "global/rib/GO", "global-only pass ladder (D4G)"),
        ("GOF", "global/rib/GOF", "global-only ladder + auto flags (D4G)"),
        ("native-trunk3", "global/trunk/rib", "native trunk re-run 2026-11-28 (GO fork parent)"),
    ],
}


def flat(run):
    return run.replace("/", "_")


def load(sp, run):
    fn = os.path.join(HERE, sp, "tables", flat(run) + ".json")
    with open(fn) as f:
        rows = json.load(f)
    out = {}
    for r in rows:
        it = r.get("iter")
        if not isinstance(it, int):
            continue  # skip the 'final' joined-iteration row
        out[it] = r
    return out


def fmt(r):
    if r is None:
        return ""
    res = r.get("res_A")
    hp = r.get("hp")
    if res is None or (isinstance(res, float) and res != res) or res in ("inf",):
        txt = "inf"
    elif isinstance(res, (int, float)):
        txt = "inf" if res > 1e6 else "%.3f" % res
    else:
        txt = str(res)
    cell = "%s (%s)" % (txt, "-" if hp is None else hp)
    if str(r.get("local", "")).lower() in ("yes", "true", "1"):
        cell += "*"
    return cell


def last_global(rows):
    """Highest iteration that was NOT a local search (the last global update)."""
    g = [it for it, r in rows.items() if str(r.get("local", "")).lower() not in ("yes", "true", "1")]
    return max(g) if g else None


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--from-iter", type=int, default=3)
    a = ap.parse_args()

    for sp, cols in SPECIMENS.items():
        data = {lbl: load(sp, run) for lbl, run, _ in cols}
        lg = {lbl: last_global(d) for lbl, d in data.items()}
        its = sorted({it for d in data.values() for it in d if it >= a.from_iter})
        if not its:
            print("no iterations for", sp, file=sys.stderr)
            continue

        lines = []
        lines.append("# %s - per-iteration resolution by strategy" % sp.upper())
        lines.append("")
        lines.append("Cell = `res_A (hp)`: half1 `rlnCurrentResolution` in A and HEALPix order from "
                     "`run_it<NNN>_sampling.star`, taken from `%s/tables/*.json`." % sp)
        lines.append("")
        lines.append("- `*` = local-search iteration (orientational prior on)")
        lines.append("- **bold** = last global (non-local) iteration of that run")
        lines.append("- iterations from it%03d (common fork point of the continued runs); a blank cell means "
                     "the run had no such iteration" % a.from_iter)
        lines.append("")
        lines.append("| column | run | what it is | last global it |")
        lines.append("|---|---|---|---|")
        for lbl, run, note in cols:
            lines.append("| %s | `runs/D4/%s` | %s | %s |" % (
                lbl, run, note, "-" if lg[lbl] is None else "it%03d" % lg[lbl]))
        lines.append("")
        lines.append("| iter | " + " | ".join(lbl for lbl, _, _ in cols) + " |")
        lines.append("|---|" + "---|" * len(cols))
        for it in its:
            cells = []
            for lbl, run, _ in cols:
                c = fmt(data[lbl].get(it))
                if c and lg[lbl] == it and not c.endswith("*"):
                    c = "**%s**" % c
                cells.append(c)
            lines.append("| %d | %s |" % (it, " | ".join(cells)))
        lines.append("")

        out = os.path.join(HERE, sp, "resolution_by_iteration.md")
        with open(out, "w") as f:
            f.write("\n".join(lines))
        print("wrote", out, "(%d iterations x %d strategies)" % (len(its), len(cols)))


if __name__ == "__main__":
    main()
