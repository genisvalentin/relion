#!/usr/bin/env python3
"""Check the rank-1 same-input audit for independent no-CTF and CTF jobs."""
import argparse
from pathlib import Path
import re


def check(log: Path, ctf: int) -> None:
    text = log.read_text()
    assert re.search(r"^EXIT_CODE 0$", text, re.M), f"{log}: refinement failed"
    matches = re.findall(
        rf"^T1_ACCURACY_VERIFIED ctf={ctf} particles=(\d+) angular=(\d+) shift=(\d+) "
        r"crossed=(\d+) control_nominal=(\d+) reused_nominal=(\d+)$", text, re.M
    )
    assert matches, f"{log}: missing same-input CTF={ctf} audit"
    for counts in matches:
        particles, angular, shift, crossed, control, reused = map(int, counts)
        assert particles > 1 and angular > particles and shift > particles and crossed > 0, counts
        assert control == angular + shift and reused == particles, counts
    print(f"{log}: CTF={ctf} verified {len(matches)} calls: {matches}")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("no_ctf", type=Path)
    parser.add_argument("ctf", type=Path)
    args = parser.parse_args()
    check(args.no_ctf, 0)
    check(args.ctf, 1)
