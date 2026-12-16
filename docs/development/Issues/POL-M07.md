---
type: issue
id: POL-M07
title: Parallelize the global polishing FCC and B/k-factor stage
area: cpu-polishing
state: closed
decision: park
milestone: next
priority: 2
owner: architect
blocked_by: []
work_packages: []
test_environment: "[[05-Test-Environment]]"
test_ids: []
fixture_id: FIX-POL-CPU-922371
base_sha: 40481766e428415c70441417dc0f252c74285eb7
---

# POL-M07 — Parallelize global FCC/B/k-factor fitting

## Rationale

User flagged `Fitting B/k-factors for optics-group-1 using FCCs from all particles between ...` in the running v14 job. Only the leader prints that line (`src/jaz/single_particle/motion/motion_refiner_mpi.cpp:31–32`), but **every rank** calls `FrameRecombiner::init` before processing its assigned movies (`:118–158`). For each output optics group, every rank scans and sums available `_FCC_cc`, `_FCC_w0`, `_FCC_w1` triples from `allMdts`, normalizes the combined FCC, fits the B/k factors, builds dense frame weights and writes the same report names (`frame_recombiner.cpp:219–230,504–687`). The "between" range is a frequency band, not a particle range. The leader banner is printed *after* FCC I/O and normalization, so the apparent wait after it can also include weight construction and report writes; no production stage timing is available yet. Per-movie FCC generation is already distributed (`motion_refiner_mpi.cpp:50–88`); leave that assignment unchanged.

## Designs

1. Time FCC file discovery/read/sum, normalization, the fit, weight build and output writes separately. First eliminate rank duplication: aggregate once in stock micrograph order, preserve the same three independent NaN skips, normalize only after the global sum, and broadcast the compact fitted parameters for local weight generation. Publish `bfactors.star`, EPS and optional diagnostics from a single writer. Preserve the input subset and the shared FCC across optics labels; the label is not an input filter today. Do not silently switch to a different dose model or fit one result per rank’s particles.
2. If fitting is material, split frames across workers with the same global FCC/envelope. `damage_helper.cpp:361–424` alternates five independent per-frame fits with an envelope update that depends on all frames. Start with OpenMP on the designated fit rank; compare a follower-frame partition only if useful, gather per-frame results by original index at each iteration, and retain each frequency's original serial frame sum and candidate tie behavior. If file I/O dominates, use bounded parallel reads and feed a deterministic original-order adder; ordinary MPI reduction of rank-local sums changes the floating-point addition order and is not an exact drop-in. If dense weight expansion dominates, screen a radius-squared LUT or reuse tables across identical geometries rather than broadcasting the large grids (see [[POL-M05]]).

## Work package

Control `relion-opt-v14` at the pinned SHA above. Work in the isolated CPU-polishing campaign, never the active cluster job. Use [[FIX-POL-CPU-922371]] for exact full-stack/STAR parity; add multiple valid FCC triples, multiple optics labels, both fresh and partial resume, and compare serial / 2 / 4 MPI ranks, with idle ranks and the `--bfactors` input route as controls. Include missing triples, NaN bins, and a subset/resume that must still draw on the same complete triples outside the selected range. Require identical selected files and normalized FCC bins, B/k values, normalized weights, polished pixels and STARs; assert exactly one report writer. Score stage wall to first recombination plus FCC file read counts and peak RAM; keep MPI overhead and shared filesystem contention in the timings. Accept a measured stage gain with exact outputs and no material regression; if read/sum and fit are negligible, do not add collectives just for parallelism.

## Evidence and decision

**Closed 2026-12-16 — park (not implemented).** The global FCC/B-factor stage was not a limiting phase in the v20 cluster run of [[POL-M11]], and v20 ships it unchanged. Reopen with a new ID if a production log shows the `Fitting B/k-factors` stage limiting the job.

Open from v14 source inspection and the cluster observation in [[POL-M05]]. Not implemented in v14; no code or cluster job changed. See [[EXP-POL-V14-RELEASE]] for the tested pre-change output contract.
