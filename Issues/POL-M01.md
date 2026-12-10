---
type: issue
id: POL-M01
title: Use available workers for streamed-frame particle extraction
area: cpu-polishing
state: closed
decision: accept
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

# POL-M01 — Streamed-frame particle extraction

## Rationale

The user reported a roughly two-week polishing job with one core busy during combining on a 40-CPU allocation. `src/jaz/single_particle/motion/frame_recombiner.cpp:287–362` reads TIFF and uncompressed MRC one frame at a time. In `src/jaz/single_particle/spa_extraction.h:73–139` at the base revision, OpenMP distributed the outer frame loop, giving particle cropping, forward FFTs and shift bookkeeping to one worker. Weighted summation and the inverse FFT already distribute over particles. This is not the leader-only EPS/STAR join ([[POL-M02]]).

## Designs

When `fc == 1`, assign distinct particles to existing OpenMP workers with their own FFT scratch. Leave multi-frame scheduling and per-particle arithmetic/order intact. MPI already distributes separate movies; rank placement may help but does not count as a code gain.

## Work package

`28caee6` in `MotionRefine-speedup/source`, pinned base in frontmatter, independent of the CUDA testbed. Census on the production extraction helper plus exact Fourier sample and signed residual-shift comparison for single-frame and multi-frame controls. Paired frame-stage timings and output parity on [[FIX-POL-CPU-922371]]. Cluster qualification is out of this local decision; check allocation/binding, actual particle STAR and gain before projecting throughput. Do not touch the user’s running job.

## Evidence and decision

Accept in the isolated cluster-test candidate, not in a released CUDA tag. [[EXP-POL-RECOMBINE]] has 1→4 forward FFT workers, precise output parity and 1.61× cropped frame-stage speedup. The larger full resume gain also includes [[POL-M04]] and cannot be credited to extraction alone. The native TIFF test showed a smaller gain and motivated [[POL-M03]].
