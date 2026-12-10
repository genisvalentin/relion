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

Accept `fa76a8dfcb8ce79c18251b373b7335edabc5bec9` in the isolated low-RAM candidate; [[EXP-POL-RAM]] verifies 3509.36→3253.51 MiB cold (255.85 MiB less) at a 256³, masked, double, pad-2 reference. Tracks and FCCs matched exactly, including MPI; recombination-only skip and particle outputs were unchanged. Stock vs previously patched resume on the same proxy fixture independently peaked at 3.427→0.675 GiB by avoiding unused projectors. That is not a new cold gain. [[EXP-POL-V14-RELEASE]] checks that the same path survives the archive build/install; there is no new production memory measurement.

Cluster transfer is open: per-rank savings in the masked reference case are two unpadded real volumes at the second FFT peak, not a fixed GB reduction. If the 34.2 GB peak is in fitting or recombination after startup, check the actual large allocation independently. See [[POL-M06]] for the real-movie overlap screen and the distinction between streaming pixels and independent motion fits. Do not recommend two cold ranks per node until verified with phase and node memory evidence.
