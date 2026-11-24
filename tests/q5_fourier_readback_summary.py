#!/usr/bin/env python3
"""Generate disjoint release-wall and profiled copy+wait reports."""
import json
from pathlib import Path
import re
import sqlite3
import statistics as st
import sys

MODES = ("transient", "pageable", "pinned")
REGIMES = ("G3", "L5")


def wall(log):
    text = log.read_text(errors="replace")
    matches = re.findall(r"^WALL_SECONDS ([0-9.]+)$", text, re.M)
    assert len(matches) == 1 and "EXIT_CODE 0" in text, log
    return float(matches[0])


def timing(root):
    report = {}
    for r in REGIMES:
        samples = {m: [wall(root / f"{r}-{i}-{m}" / "refine.log") for i in range(6)] for m in MODES}
        report[r] = {
            "end_to_end_seconds": {
                m: dict(samples=v, median=st.median(v), iqr=st.quantiles(v)[2] - st.quantiles(v)[0])
                for m, v in samples.items()
            },
            "matched_percent_delta": {
                f"{b}_vs_{a}": [100 * (y / x - 1) for x, y in zip(samples[a], samples[b])]
                for a, b in (("transient", "pageable"), ("transient", "pinned"), ("pageable", "pinned"))
            },
        }
    return report


def copy_ranges(trace):
    # text can be stored inline or assigned a StringIds entry.
    with sqlite3.connect(f"{trace.as_uri()}?mode=ro", uri=True) as db:
        result = db.execute("""
            SELECT n.end - n.start FROM NVTX_EVENTS n
            LEFT JOIN StringIds s ON s.id = n.textId
            WHERE COALESCE(n.text, s.value) = ? AND n.end > n.start
        """, ("Q5 Fourier D2H+wait",)).fetchall()
    assert result, f"no Q5 Fourier NVTX ranges: {trace}"
    ns = [row[0] for row in result]
    return dict(count=len(ns), summed_thread_ms=sum(ns) / 1e6, median_per_copy_wait_us=st.median(ns) / 1e3)


def profile(root):
    report = {r: {m: copy_ranges(root / f"{r}-{m}" / "trace.sqlite") for m in MODES} for r in REGIMES}
    for r in REGIMES:
        counts = {sample["count"] for sample in report[r].values()}
        assert len(counts) == 1, (r, counts)
    return report


def add_reconstruct_column(source, output):
    lines = source.read_text().splitlines()
    i = lines.index("data_particles") + 1
    while not lines[i].startswith("_rln"):
        i += 1
    start = i
    while lines[i].startswith("_rln"):
        i += 1
    names = [line.split()[0] for line in lines[start:i]]
    assert "_rlnReconstructImageName" not in names
    image = names.index("_rlnImageName")
    rows = 0
    with output.open("x") as dst:
        dst.write("\n".join(lines[:i]) + f"\n_rlnReconstructImageName #{len(names) + 1}\n")
        for line in lines[i:]:
            if line.strip():
                fields = line.split()
                assert len(fields) == len(names) and "@" in fields[image], line
                line = line.rstrip() + " " + fields[image]
                rows += 1
            dst.write(line + "\n")
    assert rows == 4501, rows
    return {"same_image_reconstruction_rows": rows, "output": str(output)}


if __name__ == "__main__":
    phase, *args = sys.argv[1:]
    if phase == "add-reconstruct":
        report = add_reconstruct_column(*map(Path, args))
    else:
        [root] = args
        report = {"timing": timing, "profile": profile}[phase](Path(root).resolve())
    print(json.dumps(report, indent=2))
