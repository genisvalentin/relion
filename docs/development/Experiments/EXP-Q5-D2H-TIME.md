---
type: "experiment"
id: "EXP-Q5-D2H-TIME"
title: "Transient/pageable/pinned Fourier readback timing"
issues: ["[[I43]]"]
kind: "comparison"
test_layer: "L2"
fixture_id: "FIX-BG-L2"
quality_verdict: "see-linked-parity"
performance_verdict: "no-established-gain"
provenance: "reported"
paired_n: 6
source_shas: ["dd600ae29baeabe6c926ba4df7d069953cc0dfd1"]
artifact_paths: ["runs/Q5-fourier-readback/timing.wxB8Zo/wall.json"]
---

# Transient/pageable/pinned Fourier readback timing

Evidence imported from [[SRC-03-Results]]; numbers/verdicts are historical, not rerun. 

**Issues:** [[I43]]

Same native Release executable (`dd600ae2`), sub1000, j4, six interleaved timed blocks per regime after warmups; all 36 scored jobs completed. Median **launcher wall** for transient pageable / reused pageable / reused pinned was **11.936 / 11.529 / 11.636 s** on G3 and **8.415 / 8.303 / 8.497 s** on L5. Based on matched blocks rather than a ratio of medians, reused pageable vs transient was **−3.23% G3 / +1.18% L5**; pinned vs reused pageable was **+1.24% G3 / +2.07% L5**, with mixed signs. The G3 reuse signal did not generalize to L5; no evidence that pinning adds a wall gain. No matched copy+wait profiling across modes or standard L3 final-map gate run; no default change or speedup credit. Raw: `runs/Q5-fourier-readback/timing.wxB8Zo/wall.json`.

Six matched blocks per regime; no single pooled wall delta. See [[EXP-Q5-D2H-TRACE|EXP-Q5-D2H-TRACE]].
