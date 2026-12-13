#!/usr/bin/env python3
"""
parse_timers.py -- parse the RELION timer table printed by ``Timer::printTimes``
(src/time.cpp) when RELION is built with ``-DTIMING``, into JSON
(label -> seconds).  Also derives per-iteration wall clock from repeated tables.

Exact output format (from time.cpp)::

    std::cout.width(35);
    std::cout << std::left << tags[i] << ": "
              << (times[i]/1000)/1000.0 << " sec ("
              << times[i] / counts[i] << " microsec/operation)" << std::endl;

so each line is::

    <tag padded/left to 35 chars>: <seconds> sec (<microsec> microsec/operation)

``times`` is a vector<long int> of microseconds and ``counts`` an int vector, so
the seconds field is ``(times//1000)/1000.0`` (millisecond granularity) and the
per-op field is an integer (``times//counts``).

A -DTIMING run calls ``timer.printTimes(false)`` once per iteration, which *zeros*
the counters afterwards, so each printed table is one iteration's timings.  The
runner therefore reports the last table as the run timers and the per-table total
as the per-iteration wall clock.

CLI::

    parse_timers.py STDOUT_FILE [--json OUT.json] [--total-tag expectation]
    parse_timers.py --make-sample OUT.txt     # write a synthetic sample
"""

import argparse
import json
import re
import sys

# a floating point number as printed by C++ default ostream (6 sig digits) or sci.
_NUM = r"[-+]?(?:\d+\.?\d*|\.\d+)(?:[eE][-+]?\d+)?"
_LINE_RE = re.compile(
    r"^(?P<tag>.+?)\s*:\s*(?P<sec>" + _NUM + r")\s*sec\s*"
    r"\(\s*(?P<us>" + _NUM + r")\s*microsec/operation\)\s*$")

__all__ = ["parse_timers", "parse_timer_tables", "parse_per_iteration",
           "format_timer_line", "make_sample_text"]


def format_timer_line(tag, times_us, count):
    """Reproduce ``Timer::printTimes`` for one entry (times in microseconds)."""
    if count <= 0:
        return None
    sec = (times_us // 1000) / 1000.0          # (times/1000)/1000.0, integer step
    us_per_op = times_us // count              # integer division, as in C++
    return "%s: %g sec (%d microsec/operation)" % (tag.ljust(35), sec, us_per_op)


def parse_timer_tables(text):
    """Return a list of dicts, one per contiguous timer table found in ``text``.

    Values are seconds.  A parallel list of microsec/operation dicts is attached
    under key ``"__microsec_per_operation__"``.
    """
    tables = []
    cur = None
    for raw in text.splitlines():
        line = raw.rstrip("\r\n")
        m = _LINE_RE.match(line)
        if m:
            if cur is None:
                cur = {"sec": {}, "us": {}}
            tag = m.group("tag").rstrip()
            cur["sec"][tag] = float(m.group("sec"))
            cur["us"][tag] = float(m.group("us"))
        else:
            if cur is not None:
                tables.append(cur)
                cur = None
    if cur is not None:
        tables.append(cur)
    return tables


def parse_timers(text, merge=False):
    """Parse the timer table(s).

    Returns ``(timers, microsec_per_operation, n_tables)`` where ``timers`` maps
    label -> seconds.  By default the *last* table is used (the final iteration);
    with ``merge=True`` all tables are summed.
    """
    tables = parse_timer_tables(text)
    if not tables:
        return {}, {}, 0
    if merge:
        sec, us = {}, {}
        for t in tables:
            for k, v in t["sec"].items():
                sec[k] = sec.get(k, 0.0) + v
            for k, v in t["us"].items():
                us[k] = v
        return sec, us, len(tables)
    last = tables[-1]
    return dict(last["sec"]), dict(last["us"]), len(tables)


def parse_per_iteration(text, total_tag="expectation"):
    """Return a list of per-iteration wall-clock seconds (one per timer table).

    Uses ``total_tag`` from each table if present, otherwise the sum of the
    values in that table.
    """
    tables = parse_timer_tables(text)
    out = []
    for t in tables:
        sec = t["sec"]
        if not sec:
            continue
        if total_tag in sec:
            out.append(sec[total_tag])
        else:
            out.append(sum(sec.values()))
    return out


# --------------------------------------------------------------------------- #
# synthetic sample exactly per printTimes
# --------------------------------------------------------------------------- #
# realistic RELION ml_optimiser TIMING tags (src/ml_optimiser.cpp)
_SAMPLE_TAGS = [
    ("expectation", 1000 * 123456),
    (" - EXP: metadata shuffling", 1000 * 2345),
    (" - EXP: monitor changes hidden variables", 1000 * 3456),
    ("expectationSomeParticles", 1000 * 110000),
    (" - EOP: getAllSquaredDifferences1", 1000 * 60000),
    (" -  - EOPdiff2: project", 1000 * 40000),
    (" -  - EOPdiff2: diff2", 1000 * 15000),
    (" - EOP: convertDiff2ToWeights1", 1000 * 12000),
    (" - EOP: storeWeightedSums", 1000 * 25000),
    (" -  - EOPwsum: backproject", 1000 * 18000),
    ("maximization", 1000 * 9876),
    ("flatten solvent", 1000 * 4321),
    ("reconstruction", 1000 * 7654),
]


def make_sample_text(n_iterations=2, seed=1):
    """Generate a synthetic stdout with ``n_iterations`` timer tables."""
    import random
    random.seed(seed)
    chunks = []
    for it in range(1, n_iterations + 1):
        chunks.append(" Expectation iteration %d" % it)
        for tag, base_us in _SAMPLE_TAGS:
            us = int(base_us * random.uniform(0.9, 1.1))
            count = 4501 if "EOP" in tag or "EXP" in tag else 1
            chunks.append(format_timer_line(tag, us, count))
        chunks.append("")
    return "\n".join(chunks) + "\n"


# --------------------------------------------------------------------------- #
def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__,
                                 formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("stdout_file", nargs="?", default=None)
    ap.add_argument("--json", default=None)
    ap.add_argument("--merge", action="store_true",
                    help="sum all tables instead of using the last")
    ap.add_argument("--total-tag", default="expectation")
    ap.add_argument("--make-sample", default=None,
                    help="write a synthetic sample stdout to this path")
    args = ap.parse_args(argv)

    if args.make_sample:
        text = make_sample_text()
        with open(args.make_sample, "w") as fh:
            fh.write(text)
        print("wrote synthetic sample to %s" % args.make_sample)
        return 0

    if not args.stdout_file:
        ap.error("need STDOUT_FILE (or --make-sample)")
    with open(args.stdout_file, "r", errors="replace") as fh:
        text = fh.read()

    timers, us, n = parse_timers(text, merge=args.merge)
    per_iter = parse_per_iteration(text, total_tag=args.total_tag)
    result = {
        "timers": timers,
        "microsec_per_operation": us,
        "n_tables": n,
        "per_iteration_seconds": per_iter,
        "per_iteration_total_tag": args.total_tag,
    }
    print("parsed %d timer table(s), %d labels" % (n, len(timers)))
    if per_iter:
        print("per-iteration seconds: %s" % ", ".join("%.3f" % v for v in per_iter))
    if args.json:
        with open(args.json, "w") as fh:
            json.dump(result, fh, indent=2)
        print("wrote %s" % args.json)
    else:
        print(json.dumps(result, indent=2))
    return 0


if __name__ == "__main__":
    sys.exit(main())
