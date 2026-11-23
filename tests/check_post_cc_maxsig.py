"""Check job019 MPI output (4,501 particles) at iterations 2 and 3.

Use `on`/`off` for fresh runs without explicit --maxsig, `resume` for an
opt-in continuation, or `off` for a legacy checkpoint without the flag.
Use `override --maxsig VALUE` to check explicit precedence on either path.
"""
import argparse
from pathlib import Path
from statistics import median


MARKER = "_rlnDoPostCcMaxSig"
MAXSIG = "_rlnMaximumSignificantPoses"


def significant_counts(path):
    columns = {}
    with path.open() as star:
        for line in star:
            if line.strip() == "data_particles":
                break
        for line in star:
            fields = line.split()
            if not fields or fields[0] == "loop_" or fields[0].startswith("#"):
                continue
            if fields[0].startswith("data_"):
                break
            if fields[0].startswith("_"):
                columns[fields[0]] = len(columns)
            else:
                yield int(fields[columns["_rlnNrOfSignificantSamples"]])


def check(directory, mode, maxsig=-1):
    enabled = mode in ("on", "resume")
    for iteration in (2, 3):
        path = directory / f"run_it{iteration:03}_data.star"
        counts = list(significant_counts(path))
        if len(counts) != 4501:
            raise AssertionError(f"{path}: expected 4501 particles, found {len(counts)}")
        peak = max(counts)
        print(f"it{iteration}: N={len(counts)} median={median(counts)} max={peak}", flush=True)
        expected = 100 if enabled and iteration == 2 else maxsig
        if not (peak == expected if expected > 0 else peak > 100):
            raise AssertionError(f"{path}: expected maximum {expected if expected > 0 else '>100'}, found {peak}")

    # Continuations need not have their own iteration-1 file.
    for iteration in ((1, 2, 3) if mode == "on" else (2, 3)):
        path = directory / f"run_it{iteration:03}_optimiser.star"
        values = dict(line.split()[:2] for line in path.read_text().splitlines() if line.startswith("_rln"))
        if int(values[MAXSIG]) != maxsig:
            raise AssertionError(f"{path}: wrong saved explicit maximum")
        if values.get(MARKER) != ("1" if enabled else None):
            raise AssertionError(f"{path}: incorrect or unexpected restart intent")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("directory", type=Path)
    parser.add_argument("mode", choices=("on", "off", "resume", "override"))
    parser.add_argument("--maxsig", type=int, help="explicit maximum used by override, e.g. -1 or 37")
    args = parser.parse_args()
    if (args.mode == "override") != (args.maxsig is not None):
        parser.error("--maxsig is required for override and not valid in other modes")
    if args.maxsig is not None and args.maxsig != -1 and not 0 < args.maxsig < 100:
        parser.error("test --maxsig -1 or a positive cap below 100")
    check(args.directory, args.mode, -1 if args.maxsig is None else args.maxsig)
