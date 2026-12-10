---
type: issue
id: POL-M02
title: Publish polished particles before compiling the optional PDF
area: cpu-polishing
state: closed
decision: accept
milestone: now
priority: 2
owner: architect
blocked_by: []
work_packages: []
test_environment: "[[05-Test-Environment]]"
test_ids: []
fixture_id: FIX-POL-CPU-922371
base_sha: afdd81670886e26362bd9d6d006f3e06ab481765
---

# POL-M02 — STAR availability vs PDF assembly

## Rationale

`motion_refiner_mpi.cpp:124–158,244–249` divides frame recombination by movie; `motion_refiner.cpp:455–558` and `src/CPlot2D.cpp:29–75` at the base show serial final joining and a single Ghostscript process on the leader. This can look like a one-core extraction issue but is a different log banner, `Combining all EPS and STAR files ...`. `MetaDataTable::append` requests an exact-size reserve on every merge unless already preallocated.

## Designs

Reserve accumulated rows once. Publish `shiny.star` before invoking the independent report conversion. CLI `--skip_log_pdf` omits final PDF only; default retains the original report and per-movie plots. No rank barriers or scientific data changed.

## Work package

Use [[FIX-POL-CPU-922371]] and a non-rendering `gs` spy to assert STAR availability at the actual report-child invocation. Opt-out must make no `gs` call and produce exactly the same particles and both STARs. Compare real renderer throughput only when Ghostscript is available and the cluster log shows this boundary is costly.

## Evidence and decision

Accept `62a3f77c2e00a931c73854b2519dfd856268c1cc` for earlier STAR availability and opt-out in the isolated candidate. [[EXP-POL-FINALIZE]] records exact scope and checks. No native PDF speedup is measured. If the production job still spends appreciable time at this banner after excluding PDF rendering, profile metadata read/merge at its real micrograph count before proposing concurrency.
