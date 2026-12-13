---
type: experiment
id: EXP-POL-TILES
title: Native movie halo geometry and exact extraction pixels
issues: ["[[POL-M06]]"]
kind: diagnostic
test_layer: CPU geometry
fixture_id: FIX-POL-CPU-922371
execution_state: complete
quality_verdict: Exact raw pixels only; no corrected movie or independent motion-fit parity claim
performance_verdict: Footprint and overlap estimates only, no native TIFF ROI RSS or timing measurement
provenance: Real TIFF pages and Å-valued tracks, EPS-derived proxy centers, tested on CPU
---

# EXP-POL-TILES — Overlap screen on movie 922371

`tile_footprint.py --window 1600 --cell 2048`, `runs/tile-screen/receipt.json` relative to [[FIX-POL-CPU-922371]]. 1600 native movie pixels are an explicit model, not a claim that the actual cluster `--window` has that width. Copy the same native N×N samples as `SpaExtraction` integer center/shift/clamping and TIFF Y reversal, using full raw pages vs local tile crops. No gain or defect correction was applied in this geometry check; fitted shifts are real, and the centers are proxies.

- 1,760 of 1,880 frame-particle windows, 44 of 47 particles, crossed a core boundary without overlap. Largest integer shifts |X|=10, |Y|=11 native pixels; an 810×811-pixel halo per side (X/Y extents) bounds motion plus half the box. Exact per-tile unions can use less overlap.
- With the trajectory union, all 141 raw windows on pages 1, 20 and 40 matched pixel-for-pixel, including windows crossing internal tile edges. None of these particles reached a true movie edge, so movie-edge clamping was not exercised on this fixture. Unions over 15 occupied cells sum to 1.40× full-frame area. Largest rectangular tile modeled at float32: 43.98 MiB vs 256 MiB for one frame. Full 40-frame float storage is 10.0 GiB. These are array-size calculations, not measured process RSS or native partial TIFF I/O.
- Overlap protects extraction, not the global GP prior. Keep full-micrograph fitting semantics. First see if moving from the retained movie to one streamed frame avoids the need for spatial tiling; recombination already has this frame boundary.
