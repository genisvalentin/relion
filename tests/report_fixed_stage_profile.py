#!/usr/bin/env python3
"""Validate and summarize the single-host CUDA n3 beta-gal C1 L3 trace."""
import argparse
from collections import defaultdict
import csv
import json
from pathlib import Path
import re
from typing import NamedTuple


STAGES = """iteration_entry_barrier iteration_setup reference_setup reference_setup_barrier
reference_exchange accuracy sampling_setup sampling_barrier pre_device_setup device_setup_barrier
device_setup particle_dispatch device_drain expectation_end_barriers expectation_cleanup
post_expectation_barrier weighted_sums_combine combine_barrier symmetry temporary_writes half_fsc_join
max_reconstruction_phase reconstruction_barrier max_parameters_exchange max_model_broadcast max_barrier post_max_processing output_writes iteration_tail""".split()
BARRIERS = [s for s in STAGES if s.endswith(("_barrier", "_barriers"))]
PARENTS = {"particle_work": "particle_dispatch", "accuracy_compute": "accuracy",
           "particle_job_wait": "particle_dispatch", "particle_receive_payload": "particle_dispatch",
           "particle_send_result": "particle_dispatch", "backproject_reconstruct": "max_reconstruction_phase",
           "window_inverse_fft": "backproject_reconstruct", "unfiltered_map_write": "max_reconstruction_phase"}


class Event(NamedTuple):
    begin: int
    end: int

    def contains(self, other):
        return self.begin <= other.begin <= other.end <= self.end


def need(condition, message):
    if not condition:
        raise ValueError(message)


def union_ns(events):
    end = total = 0
    for a, b in sorted(events):
        total += max(0, b - max(a, end))
        end = max(end, b)
    return total


def read_trace(path, rank):
    result = defaultdict(lambda: (dict(), defaultdict(list)))
    with path.open() as inp:
        schema, file_rank, host, ns = inp.readline().rstrip("\n").split("\t")
        need(schema == "# fixed-stage-v1" and int(file_rank) == rank and host and
             re.fullmatch(r"time:\[\d+\]", ns), f"{path}: invalid clock metadata")
        reader = csv.DictReader(inp, delimiter="\t")
        need(reader.fieldnames == ["iteration", "kind", "stage", "begin_ns", "end_ns"],
             f"{path}: invalid headings")
        for row in reader:
            iteration, kind, stage = int(row["iteration"]), row["kind"], row["stage"]
            event = Event(int(row["begin_ns"]), int(row["end_ns"]))
            need(0 < event.begin <= event.end, f"{path}: invalid timestamp: {row}")
            top, nested = result[iteration]
            if kind == "stage":
                need(stage not in top, f"{path} iteration {iteration}: duplicate stage {stage}")
                top[stage] = event
            else:
                need(kind == "nested" and stage in PARENTS, f"{path}: unknown event {row}")
                nested[stage].append(event)
    return (host, ns), result


def summarize(prefix, log):
    text = log.read_text(errors="replace")
    need(re.findall(r"^EXIT_CODE (\d+)$", text, re.M) == ["0"], "missing successful EXIT_CODE")
    need("Refinement has converged, stopping now" in text, "missing convergence")
    walls = re.findall(r"^WALL_SECONDS (\d+(?:\.\d+)?)$", text, re.M)
    need(len(walls) == 1, "missing unique wall time")
    expected = list(map(int, re.findall(r"Auto-refine: Iteration=\s*(\d+)", text)))
    need(bool(expected) and expected == list(range(1, len(expected) + 1)), "invalid L3 iteration log")

    host = None
    ranks = []
    for rank in range(3):
        clock, trace = read_trace(Path(f"{prefix}.rank{rank}.tsv"), rank)
        if host is None:
            host = clock
        need(host == clock, "ranks do not share a host/time namespace")
        need(sorted(trace) == expected, f"rank {rank}: trace does not match the iteration log")
        ranks.append(trace)
    total, child_total = defaultdict(int), defaultdict(int)
    local_total = [defaultdict(int) for _ in ranks]
    barrier_min_margin = None
    iterations = []
    frontier = min(r[1][0][STAGES[0]].begin for r in ranks)
    origin = frontier
    for i in expected:
        rank_iter = [r[i] for r in ranks]
        for rank, (top, nested) in enumerate(rank_iter):
            case = f"iteration {i} rank {rank}"
            need(list(top) == STAGES, f"{case}: unexpected stage sequence {list(top)}")
            need(all(top[a].end == top[b].begin for a, b in zip(STAGES, STAGES[1:])),
                 f"{case}: top-level partition not contiguous")
            final = i == expected[-1]
            # On the last iteration each follower also reconstructs its unfiltered half-map;
            # only rank 1 reconstructs the joined regularized map.
            reconstructions = int(rank != 0) + int(rank == 1 and final)
            expected_count = {"accuracy_compute": int(rank == 1 and i != 1),
                              "backproject_reconstruct": reconstructions,
                              "window_inverse_fft": reconstructions,
                              "unfiltered_map_write": int(rank != 0 and final),
                              "particle_job_wait": len(nested["particle_work"]) + int(rank != 0),
                              "particle_receive_payload": len(nested["particle_work"]),
                              "particle_send_result": len(nested["particle_work"])}
            need(bool(nested["particle_work"]) == (rank != 0), f"{case}: missing/unexpected particle jobs")
            for label, count in expected_count.items():
                need(len(nested[label]) == count, f"{case}: unexpected {label} count {len(nested[label])}")
            for label, parent in PARENTS.items():
                parents = [top[parent]] if parent in top else nested[parent]
                events = nested[label]
                need(all(sum(p.contains(e) for p in parents) == 1 for e in events),
                     f"{case}: misplaced {label}")
                need(union_ns(events) == sum(e.end - e.begin for e in events), f"{case}: overlapping {label}")
            for stage, e in top.items():
                local_total[rank][stage] += e.end - e.begin
            for label, events in nested.items():
                local_total[rank][label] += union_ns(events)
        for barrier in BARRIERS:
            events = [top[barrier] for top, _ in rank_iter]
            margin = min(e.end for e in events) - max(e.begin for e in events)
            need(margin >= 0, f"iteration {i}: barrier causality failed at {barrier} ({margin} ns)")
            barrier_min_margin = margin if barrier_min_margin is None else min(margin, barrier_min_margin)
        stages = {}
        for stage in STAGES:
            end = max(top[stage].end for top, _ in rank_iter)
            need(end >= frontier, f"iteration {i}: nonmonotone frontier at {stage}")
            stages[stage] = end - frontier
            total[stage] += stages[stage]
            frontier = end
        children = {label: union_ns(e for _, nested in rank_iter for e in nested[label]) for label in PARENTS}
        for label, ns in children.items():
            child_total[label] += ns
        iterations.append({"iteration": i, "frontier_ns": stages, "nested_union_ns": children,
                           "particle_jobs_by_rank": [len(nested["particle_work"]) for _, nested in rank_iter]})
    span = frontier - origin
    need(sum(total.values()) == span <= float(walls[0]) * 1e9, "invalid wall reconciliation")
    return {"clock": host, "minimum_barrier_margin_ns": barrier_min_margin,
            "ranks": len(ranks), "wall_s": float(walls[0]), "iteration_span_ns": span,
            "frontier_ns": total, "nested_union_ns": child_total, "local_ns_by_rank": local_total,
            "iterations": iterations}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("prefix", type=Path)
    parser.add_argument("log", type=Path)
    args = parser.parse_args()
    print(json.dumps(summarize(args.prefix, args.log), indent=2))


if __name__ == "__main__":
    main()
