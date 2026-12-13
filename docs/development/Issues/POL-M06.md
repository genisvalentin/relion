---
type: issue
id: POL-M06
title: Decide whether to tile movie I/O or stream frames and particle work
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
base_sha: afdd81670886e26362bd9d6d006f3e06ab481765
---

# POL-M06 — Movie tiles, halos and the independent work unit

## Rationale

User proposed overlapping movie tiles to lower per-rank RSS and reach one rank per socket. Baseline motion fitting holds the processed float movie (`MicrographHandler::loadMovie`, `MovieLoader::readDense`) while extracting windows; at the supplied TIFF's geometry this is 10 GiB for 40 frames. Streamed recombination already reads one frame at a time (`FrameRecombiner::process:349–377`), 256 MiB for a full-size float frame excluding temporary copies. Actual production rank peak and format remain open in [[POL-M05]].

## Designs

Movie ROI/IO tiling can be exact if every particle belongs to one core and gets its full extraction window at every trajectory point. Overlap the input read regions by box radius plus maximum integer displacement per axis, or compute exact union of all windows for that tile. Clip/repeat pixels only at the original movie edge, not artificial tile boundaries. Apply gain, defect statistics and replacement in original full-frame semantics; a geometric halo alone does not preserve global mean/variance or RNG-based repair. Independent motion fits are not exact: `gp_motion_fit.cpp:51–66` forms a covariance over every particle pair and fits its eigenbasis. If needed, tile the I/O only and keep that global fit. On completed tracks, MPI across micrographs is already the natural rank split.

## Work package

`tile_footprint.py --window 1600 --cell 2048`: calculate actual native-grid geometry for the proxy centers and 40 real tracks; count failures without halos and compare real 1600² window pixels before gain/defect processing from full-frame and overlapped crops. This tests geometry only, not native TIFF ROI throughput or steady-state RSS. If fitting's retained movie is the RAM culprit, first test streaming corrected frames through extraction while retaining the exact all-particle fit and whole-track normalization. If recombination peaks, target simultaneously live Fourier windows/sums and real-output buffers rather than cropping one already-streamed raw frame.

## Evidence and decision

Park physical movie tiling as the first fix. [[EXP-POL-TILES]] found 44/47 particles need halo protection for at least one frame, and the aggregate union-crop area over the occupied cells is 1.40× full-frame area on this geometry. Tile data can be smaller but overlap has a cost, and duplicated reference/scratch allocations do not shrink. Reopen when the production phase shows the raw frame/multi-frame buffer dominates after simpler streaming/lifetime cuts, or when measured ROI I/O specifically pays. No independent-tile scientific mode or patch was shipped.
