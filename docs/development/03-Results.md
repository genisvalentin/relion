# Comparison and evidence ledger

Imported results are prior records, not new validation. A positive scientific gate is not a wall gain or release approval; a negative run may still close a question. Compare only matching fixture/regime, protocol, and accounting class. An empty metric means not represented as a comparable scalar; see the evidence note and its receipt. Historical incomplete provenance is explicit.

**Latest completed classification result:** [[EXP-I95-PROJECTOR]] fixes transient-memory projector CPU fallback: same-binary full j8 wall −22.89%, all candidate final classes identical to control, native classification gates PASS, BG strict FSC/L2-MBSMOKE PASS. Shipped in v16 after archive/default/rollback qualification ([[EXP-I95-V16-RELEASE]]); installed default classification 190.6 s. [[EXP-X10-PROFILE]] (v7 runtime budget, round-trip census, `--j` sweep, microbenchmarks; source of the [[02-Roadmap#Path to 10× — X10 audit (2026-12-04)|10× plan]]; no performance claim).

**Order-7 H5 check:** [[EXP-H5-ORDER7]] measured a real selector gain (C1 43–50%, D2 5–11%) but no attributable full-refinement gain on D2 beta-gal. Matched default-on j8 median 66.4 s, strict FSC pass, 9.05× versus 601.0 s; no change to the 10× ledger or release.

**Fast paths:** [[EXP-A2-S1]] (batched global coarse SGEMM, default-on: RIB −25.1%, BG L3 −5%); [[EXP-DEF1]] (combined defaults −5.4% on top of −21.4%); [[EXP-Q6-O3]]; [[EXP-I55]] (−1.8%, opt-in); [[EXP-I54]] (−21.4% vs head); [[EXP-Q5B-S1]] (−3.34% vs v2); [[EXP-Q6-BG]] vs [[EXP-Q6-RIB]] vs [[EXP-Q6-GRID]]; [[EXP-Q5-CORRECT]]; [[EXP-T1-ACCURACY]]; [[EXP-S-COMBINED]], [[EXP-S1-RIB]], [[EXP-S2-RIB]]; [[06-Releases#v1 — relion-opt-v1|REL-v1]].

**Haswell/P100 host-path review:** [[EXP-I81-P100-HOST]] records the reported lower sampled GPU utilization with GEMM but similar iteration times, and source-backed next tests. No matched native trace, timing claim, or decision to change defaults.

**Cluster production runs:** [[EXP-I81-CLUSTER-WALL]] records original RELION job `660575` (`1-02:43:39`, 2 nodes / 60 allocated CPUs) and v11 job `672980` (`17:14:07`, 1 node / 30 allocated CPUs). The 1.551× observed elapsed ratio is across different allocations, not a code-only or scientific comparison. v12 is queued; no result yet.

**CPU polishing (separate from CUDA speedup accounting):** [[EXP-POL-RECOMBINE]] measures cropped and native movie resume; [[EXP-POL-TIFF]] isolates the additional 1.31× frame-stage gain from native TIFF strip workers; [[EXP-POL-REFERENCE]] separates skipping reference transforms from cold FFT scaling; [[EXP-POL-FINALIZE]] checks earlier particle availability, not PDF rendering speed. Stage parity on the proxy movie is not a production FSC gate. [[EXP-POL-RAM]] measures the reference input lifetime reduction separately from the existing resume skip, and [[EXP-POL-TILES]] tests the halo geometry on raw movies without claiming a throughput result.

**CPU polishing source archive:** [[EXP-POL-V14-RELEASE]] records the clean build/install and exact outputs from the installed CPU tools; this is an integration check, not a new benchmark or a production rank-density claim.

![[Experiments.base]]
