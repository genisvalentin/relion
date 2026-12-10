---
type: issue
id: POL-M05
title: Reduce polishing peak RAM for one MPI rank per 20-core socket
area: cpu-polishing
state: active
decision: pending
milestone: now
priority: 1
owner: architect
blocked_by: []
work_packages: []
test_environment: "[[05-Test-Environment]]"
test_ids: []
fixture_id: FIX-POL-CPU-922371
base_sha: afdd81670886e26362bd9d6d006f3e06ab481765
---

# POL-M05 — Two ranks on 64 GB dual-socket nodes

## Rationale

User reports 34.2 GB per rank on a 64 GB node (40 cores, two 20-core sockets). Two ranks need under 32 GB each even without overhead; a 29–30 GB per-rank target leaves 4–6 GB for node overhead in the same units. The phase at which 34.2 GB occurs is not known, nor whether it is a peak or a steady-state scheduler sample. The earlier actual-1600³, pad-2, double estimate in [[POL-M04]] is not this job's measured footprint; find its actual reference geometry, pad, precision and phase before projecting.

## Designs

First test exact reference lifetime savings. `ReferenceMap::load` retains an input mask past applying it, first real half-map past its FFT, and uses a temporary masked copy. Inspect and release only dead buffers, with no change to arithmetic, padding, projector precision or per-particle FFTs. On a recombination-only resume, the bigger earlier win is to skip the projectors entirely ([[POL-M04]]). `FrameRecombiner::process` has separate live full-frame Fourier windows and sums; `MotionEstimator` retains multi-frame Fourier and correlation data. If the cluster peak is in either, measure that phase and target buffer lifetimes there rather than re-counting startup savings.

## Work package

Control `dae44126c96794b4804e2042cd8ec57b132d836c`; `motion/rank-ram` in a separate campaign worktree. Per-process peak RSS on the masked 256³ double/2× fixture in independent invocations (`ru_maxrss` across multiple subprocesses in one Python process would falsely carry a larger previous peak). Require exact tracks and all FCC payloads with same flags, plus native resume outputs unaffected. Compare saved bytes at the measured geometry, not one fixed cluster estimate. For cluster transfer require whole-node/job memory peak with both ranks and one per socket, phase-specific logging, exact job argv and a production check. Do not touch the active job or prescribe oversubscribed cold ranks.

## Evidence and decision

Accept `fa76a8dfcb8ce79c18251b373b7335edabc5bec9` in the isolated low-RAM candidate; [[EXP-POL-RAM]] verifies 3509.36→3253.51 MiB cold (255.85 MiB less) at a 256³, masked, double, pad-2 reference. Tracks and FCCs matched exactly, including MPI; recombination-only skip and particle outputs were unchanged. Stock vs previously patched resume on the same proxy fixture independently peaked at 3.427→0.675 GiB by avoiding unused projectors. That is not a new cold gain. [[EXP-POL-V14-RELEASE]] checks that the same path survives the archive build/install.

## Production observation and next gate

2026-12-10, user report: built and running v14 on the cluster with four MPI ranks per node, 13.7 GB reported memory, and about 400% CPU per rank versus about 100% previously. This is an in-progress observation, not a controlled comparison. The 13.7 GB metric's scope, time, units/accounting and peak versus snapshot are unknown; do not compare it directly with the earlier 34.2 GB/rank. Check the job's `note.txt` and log: `Skipping reference transforms (no motion fitting needed).` confirms that no projectors were allocated on an entirely recombination-only continuation; `Transforming references ...` and `Reference projectors ready.` confirm a full build, with `Reference FFTW threads: N` showing the requested/selected startup FFT path on the reporting rank. Cold v14 still keeps both Fourier projectors on every rank that builds them; the input lifetime savings depend on map geometry and do not remove the fitting or recombination peaks. Confirm whole-job-step peak on each node (scheduler or cgroup, not the largest task’s RSS) and log phase before increasing density or transferring it to a fresh run. The ~400% is consistent with four CPU-equivalents per busy rank, not evidence of a 4× end-to-end wall gain.

Source lifetime clarification: v13’s reference mask is a `ReferenceMap` member, so v14 also releases one unpadded volume that used to remain live during later phases of a masked fresh run (`reference_map.h:51`, `reference_map.cpp:134–151`, and the v13/v14 diff). The larger per-movie fitting/recombination buffers themselves are unchanged. No later-phase production RSS delta is measured.

The earlier 8×5 template (`MotionRefine-speedup/polish_submission_8mpi_5threads.sh`) passed local rendering/affinity checks but is superseded for this deployment: the GUI has no optional Extra fields enabled and the user requires `--ntasks-per-node=4 --cpus-per-task=3` to fit the site's memory request. Use `MotionRefine-speedup/polish_submission_4mpi_per_node_3threads.sh`. GUI MPI count is total (4 on one node, 8 on two), threads are 3, and Slurm derives the node count. Do not add a memory or exclusive-node override to this template.

`verify-polish-4mpi3.py` rejects the old Extra-dependent template, and checks one-/two-node renderings, undersized and wrong allocations, invalid task masks and failure propagation. Local Open MPI 5.0.7 widened a taskset-only launcher mask even with its binding disabled. The replacement obtains actual Slurm task masks in a non-MPI step and reapplies/checks them on the matching Open MPI rank instead of assuming contiguous CPU IDs. Four local Open MPI ranks actually ran within the supplied noncontiguous masks; Slurm itself was not exercised here. This is launch verification, not a memory or throughput result on the cluster.

Next RAM screens, conditional on the peak phase (v14 source):

- Recombination: fuse streamed window FFT/shift/dose accumulation to avoid materializing `fullFrame[p][0]` alongside `sumStack` (`motion/frame_recombiner.cpp:318–378`; `spa_extraction.h:132–142`). Keep the exact per-particle frame order; resize scratch per thread instead of per particle. For example, 100 × 1600 × 801 double-complex coefficients are 2.05 GB of current-frame output, before subtracting worker scratch; not a prediction for the cluster. A separate dense weight table is 0.410 GB at `s_out=1600`, 40 frames, double RFLOAT (`damage_helper.cpp:648–689`); explore exact reuse by geometry or radius-squared weights with [[POL-M07]]. The polished real output stack is a different peak candidate (`frame_recombiner.cpp:380–423`).
- Fitting: `micrograph_handler.cpp:441–483` and `movie_loader.h:102–135` retain a corrected raw stack during extraction; `motion_estimator.cpp:406–445` then holds multi-frame Fourier observations and correlation maps. Stream corrected pages through extraction first if that phase peaks; preserve gain/defect handling, whitening, FCC accumulation and the global motion prior. If the peak is later, target the fitting buffer overlap instead. Confirm non-default first-frame semantics before changing the stream ([[POL-M08]]).
- Cold reference build: quantify from actual half-map grid, `--pad`, and CPU precision; only then rank exact FFT scratch reuse versus sharing read-only projectors per node. See [[POL-M06]] for why physical tiling was parked.
