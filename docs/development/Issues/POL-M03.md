---
type: issue
id: POL-M03
title: Bound and parallelize native TIFF decode for streamed movies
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

# POL-M03 — Native TIFF decode and remaining frame overhead

## Rationale

The original 8192², 40-frame LZW TIFF still recombines at 20.67 s versus 22.85 s stock at `--j 8` on the proxy small box ([[EXP-POL-RECOMBINE]]). Base `src/rwTIFF.h:201–255` has one serial strip loop and a post-decode row flip. The production loader's real strip census sees 1 worker on each sampled page (2731 strips/page, last strip partial). Long per-frame TIFF/file traversal, defect correction and I/O may also contribute; do not assign their costs to the decoder without isolation.

## Designs

Independent libtiff handles and scratch per worker, disjoint output rows, fuse Y reversal into native byte→float conversion. Restrict to an ordinary single-frame 8-bit unsigned stripped LZW movie; preserve original reader for other input formats, full-stack calls, `--j 1` and explicit `RELION_POLISH_SERIAL_TIFF=1`. Do not decode multiple super-resolution frames into a second movie buffer. No new dependencies.

## Work package

Control `62a3f77c2e00a931c73854b2519dfd856268c1cc`, test branch `motion/tiff-strips` in isolated campaign. `tiff_worker_test.cpp` must reproduce 1 decoder then see 4, including first/interior/last pages and the original partial tail strip. Require exact float frames, fallback and opt-out controls, and unprofiled alternating raw `bench.py` pairs with identical final particles, STARs and B factors. Compare candidate against prior candidate with TIFF loop as the only changed feature; do not count job layout, crop or reference skipping a second time. Accept only if the measured stage improves and the guard/parity checks pass. Shared filesystem and 40-CPU cluster transfer are separate.

## Evidence and decision

Accept `dae44126c96794b4804e2042cd8ec57b132d836c` in the isolated cluster-test candidate. [[EXP-POL-TIFF]] verifies 1→4 decoders, exact float and final particle outputs, both serial fallbacks, and a 1.31× frame-stage speedup on the native TIFF. Scratch is at most one 1-MiB strip per worker (up to 16) in addition to libtiff state, with no extra full movie buffer. On shared storage, reevaluate against the serial opt-out at matching layout. If the frame stage is still the production bottleneck, time movie open/IFD traversal, full-frame defect/gain work and large-window extraction separately; do not add unbounded multi-movie buffers or attribute the remainder to decode without evidence.
