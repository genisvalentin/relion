---
type: "experiment"
id: "EXP-Q5-D2H-TRACE"
title: "Fourier readback trace baseline and parity"
issues: ["[[I43]]"]
kind: "diagnostic"
test_layer: "L2"
fixture_id: "FIX-BG-L2"
quality_verdict: "reported-pass"
performance_verdict: "not-scored"
provenance: "reported"
source_shas: ["0116d71e7ba3784ab060c611c6ade8055d63b36b", "dd600ae29baeabe6c926ba4df7d069953cc0dfd1"]
artifact_paths: ["runs/Q5-translation-reuse", "runs/Q5-fourier-readback"]
---

# Fourier readback trace baseline and parity

Evidence imported from [[SRC-03-Results]]; numbers/verdicts are historical, not rerun. 

**Issues:** [[I43]]

Reanalyzed existing `runs/Q5-translation-reuse/{G3,L5}/trace/off/trace.sqlite` (sub200, j4, pad 1). The CUDA D2H size buckets consistent with the `d_Fimg` half-grid shape contained **400 pageable copies per regime** (two per image), **23,712 B** in G3 and **108,896 B** in L5. Each DMA record joined to `cudaMemcpyAsync` by correlation ID, followed by `cudaStreamSynchronize` as the next CUDA API on the same thread. Median host **copy-call plus following wait** was **95.531 µs G3 / 79.500 µs L5**; median DMA duration was **2.976 / 17.217 µs**. The intervals measure different things: the host call can wait for earlier GPU work and worker intervals can overlap. Size and API sequence identify candidate transfers, not instrumented call-site ground truth. Use this as a baseline for the three-mode readback pilot, not as staging or achievable wall savings.

### Q5-3 production readback parity

Native CUDA `dd600ae2`: G3/L5 sub200 masked and unmasked readback bytes matched the original in reused pageable and pinned modes; forced cap fallback was observed at both sites. The CUDA unit passed Compute Sanitizer memcheck (zero errors). The matched-image reconstruction fixture exercised the third production branch: each mode passed **189,042** readback comparisons, including **4,501** reconstruction readbacks, with no fallback on these parity runs. This is a byte-parity diagnostic, not a standard L3 FSC or timing result. The later scored timing is recorded separately. Raw: `runs/Q5-fourier-readback/{smoke.qQcFH7,reconstruct.SBUlS3,timing-launch.log}`.
