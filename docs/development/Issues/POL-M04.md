---
type: issue
id: POL-M04
title: Remove unused reference transforms and thread required 3D FFTs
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

# POL-M04 — Transforming references

## Rationale

User reports ~40 min in `Transforming references ...` with a 1600 px box. `ReferenceMap::load` initialized two CPU projectors per rank even on a recombination-only resume; `Projector::computeFourierTransformMap` uses padded real/Fourier work arrays and the normal FFTW build plans serially. Restart savings and cold FFT scaling are different claims.

## Designs

1. Exact skip after checking actual fitting/training needs: with all relevant tracks plus the three FCC files complete, only reference headers, geometry and the FSC are needed. Any unfinished fitting or training still builds projectors and uses the same fitting algorithm.
2. Precision-matched optional FFTW threads for true cold starts, default `--j`, override via `--reference_threads N` (`1` is serial). Scope process-wide FFTW thread settings to those plans; restore before ordinary per-particle OpenMP FFTs. The serial build stays supported and no FFT dependency is required beyond the optional companion.

## Work package

`6197e8ff96478f5553db70d77e8eb10ac6de01d4` (resume) and `79f902a4b5f042f136962b7c68221c7da2c4cb04` (cold). Require skip and regeneration controls, exact paired tracks/FCC on the 256³ cold fixture and exact polished outputs on resume, including MPI. Cold production transfer: collect actual half-map dimensions, mask, precision, `--pad`, allocation/RAM and rank bindings; isolate reference time from read/mask and motion. Do not add ranks blindly.

## Evidence and decision

**Closed 2026-12-16 — accept (shipped).** The resume skip and threaded reference FFTs shipped in v14 ([[EXP-POL-V14-RELEASE]]). The remaining cold-start memory concern was resolved by the leader-only transform ([[I99]], v18) and the per-node read-only projector copy ([[I100]], v19). No further work is planned under this ID.

Accept both changes for a local cluster-test candidate, pending production-sized transfer. [[EXP-POL-RECOMBINE]] verifies particle parity after skipping the reference transforms. [[EXP-POL-REFERENCE]] records the full resume skip and 6.14→3.13 s for the 256³ reference phase at 1→8 FFT threads; no 1600³ speedup asserted. At actual 1600³, pad 2, double precision, the major arrays alone are estimated to reach ~825 GiB peak per rank during the second FFT with a mask (~794 GiB without, ~490 GiB for both resident projectors). These are conditional size estimates, not measured cluster RSS. No change to precision, padding, or scientific acceptance.

[[EXP-POL-REFERENCE-FALLBACK]] verifies the combined candidate's eight-thread empty-resume control and its build-time serial fallback. The installed v14 archive ran the cold and complete-resume controls in [[EXP-POL-V14-RELEASE]].

For the next cold-start measurement, separate gridding/pad, FFT, and Fourier fill. `src/projector.cpp:295–339,509–530` still does serial gridding, pad copy and per-voxel spectrum accumulation; `ReferenceMap::load` holds a local `powSpec` it does not consume. Screen exact elimination of that unused accumulation before changing math or threading writes. If memory rather than compute is the limiting factor, quantify exact in-place FFT work buffers or per-node read-only projector sharing with the cluster's actual grids and RAM.
