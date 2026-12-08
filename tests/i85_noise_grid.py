#!/usr/bin/env python3
"""Verify an audited RELION refinement log (RELION_I85_NOISE_GRID=2).

Run a real 2D CUDA refinement with at least one likelihood iteration. For example,
run the testbed G3 fixture with RELION_I85_NOISE_GRID=2 and pass its stdout/stderr
log here. When MPI is used, pass --followers with the number of follower ranks.
The implementation's audit compares every applied grid against the legacy loop.
"""
import argparse
import re
from pathlib import Path


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("log", type=Path)
    parser.add_argument("--followers", type=int, default=1)
    parser.add_argument("--min-iterations", type=int, default=1)
    parser.add_argument("--min-grids", type=int, default=1)
    args = parser.parse_args()
    text = args.log.read_text(errors="replace")
    if not re.search(r"^EXIT_CODE 0$", text, re.M):
        raise SystemExit("refinement did not report a successful exit")
    rows = re.findall(
        r"^I85_NOISE_GRID rank=(\d+) iter=(\d+) grids=(\d+) bytes=(\d+) used=1 audited=1$",
        text, re.M,
    )
    if not rows:
        raise SystemExit("missing I85 audit: no real grid was compared against legacy")
    ranks = {}
    for rank, iteration, grids, size in rows:
        if int(grids) < args.min_grids or int(size) <= 0:
            raise SystemExit(f"insufficient grid coverage: {rank=} {iteration=} {grids=} {size=}")
        ranks.setdefault(rank, set()).add(iteration)
    if len(ranks) != args.followers or any(len(it) < args.min_iterations for it in ranks.values()):
        raise SystemExit(f"insufficient rank/iteration coverage: {ranks}")
    print(f"I85_AUDIT_PASS ranks={sorted(ranks)} comparisons_confirmed_in={len(rows)} rank-iterations")


if __name__ == "__main__":
    main()
