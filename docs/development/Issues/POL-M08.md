---
type: issue
id: POL-M08
title: Verify non-default first-frame indexing in streamed polishing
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

# POL-M08 — Streamed recombination and `--first_frame`

## Rationale

Source review found an inherited indexing mismatch when `--first_frame > 1`. In v14 `motion_refiner.cpp:107` converts the argument to a zero-based `firstFrame`. Full-movie fitting reads from `firstFrame` and initial trajectories use `firstFrame + f` (`micrograph_handler.cpp:441–477,519–561`). Streamed `FrameRecombiner::process` passes `f` relative to the selected range (`frame_recombiner.cpp:349–362`), but `MicrographHandler::loadMovie` uses that integer **instead of** adding `firstFrame` at line 449. For example, the first recombination read with `--first_frame 2` requests raw frame index 0 rather than 1. The dense TIFF/MRC and EER loader dispatches receive that same `frame0`. The whole-movie compressed-MRC recombination path does not use this branch. Default `--first_frame 1` is unaffected. The relevant dispatch is identical in `relion-opt-v13` and `relion-opt-v14`; the v14 TIFF strip decoder receives the same frame index as the old TIFF reader. The production job's first-frame setting is unknown.

## Designs

Make the relative-to-absolute frame conversion once at `MicrographHandler::loadMovie`, if the regression confirms all callers pass a relative index. Keep tracks and FCC/weight indices relative to the selected interval, movie indexing absolute, and leave EER grouping and the full-movie path unchanged. Avoid mixing assets generated with different frame selections on resume.

## Work package

Add a focused regression before editing: use source frames with distinct patterns (not just distinct DC; extraction zeros DC), select `--first_frame 2` and an explicit last frame, and verify the extracted Fourier window or recombined output against an independent read of the selected original frames. Verify `first_frame=1` exact parity, non-default first/last for TIFF and MRC, and valid EER grouping where a fixture exists. Check the TIFF fast and fallback paths receive the same corrected index and include resume using matched tracks/FCCs. Do not use the active cluster output as a test directory.

## Evidence and decision

**Closed 2026-12-16 — park (not verified).** v20 still does not test non-default `--first_frame`. The [[POL-M11]] loader indexes TIFF directories with the absolute frame `mh.firstFrame + b` (`m11_fit_loader.cpp:411–414,534,678`); the stock paths are unchanged from v14. v20 lists this as a known limit. Reopen with a new ID before relying on `--first_frame` > 1.

The pinned v13/v14 path is confirmed identical and the relative-index mismatch is demonstrated by source inspection; no frame-selection regression or production impact has been measured. No fix was included in v14.
