# Comparison and evidence ledger

Imported results are prior records, not new validation. A positive scientific gate is not a wall gain or release approval; a negative run may still close a question. Compare only matching fixture/regime, protocol, and accounting class. An empty metric means not represented as a comparable scalar; see the evidence note and its receipt. Historical incomplete provenance is explicit.

**Hardware decision analysis:** [[EXP-HW-ROOFLINE]] records a local sm_89 roofline probe (DRAM 181 GB/s, cache-resident 874 GB/s, power-capped FP32 4.08 TFLOP/s) and the P100 → RTX 4060 Ti assessment: the shipped path is L1/TEX-, L2-, occupancy- and host-round-trip-bound, not HBM-bound (DRAM 0.5–2% in the hot kernels), so the decisive differences are tensor cores, Ada-only kernels, cache size and PCIe, not DRAM bandwidth. Diagnostic only; no cross-hardware timing claim, matched cluster A/B still required ([[I81]], [[C1]]).

**Latest completed classification result:** [[EXP-I95-PROJECTOR]] fixes transient-memory projector CPU fallback: same-binary full j8 wall −22.89%, all candidate final classes identical to control, native classification gates PASS, BG strict FSC/L2-MBSMOKE PASS. Shipped in v16 after archive/default/rollback qualification ([[EXP-I95-V16-RELEASE]]); installed default classification 190.6 s. [[EXP-X10-PROFILE]] (v7 runtime budget, round-trip census, `--j` sweep, microbenchmarks; source of the [[02-Roadmap#Path to 10× — X10 audit (2026-12-04)|10× plan]]; no performance claim).

**Order-7 H5 check:** [[EXP-H5-ORDER7]] measured a real selector gain (C1 43–50%, D2 5–11%) but no attributable full-refinement gain on D2 beta-gal. Matched default-on j8 median 66.4 s, strict FSC pass, 9.05× versus 601.0 s; no change to the 10× ledger or release.

**Fast paths:** [[EXP-A2-S1]] (batched global coarse SGEMM, default-on: RIB −25.1%, BG L3 −5%); [[EXP-DEF1]] (combined defaults −5.4% on top of −21.4%); [[EXP-Q6-O3]]; [[EXP-I55]] (−1.8%, opt-in); [[EXP-I54]] (−21.4% vs head); [[EXP-Q5B-S1]] (−3.34% vs v2); [[EXP-Q6-BG]] vs [[EXP-Q6-RIB]] vs [[EXP-Q6-GRID]]; [[EXP-Q5-CORRECT]]; [[EXP-T1-ACCURACY]]; [[EXP-S-COMBINED]], [[EXP-S1-RIB]], [[EXP-S2-RIB]]; [[06-Releases#v1 — relion-opt-v1|REL-v1]].

**Haswell/P100 host-path review:** [[EXP-I81-P100-HOST]] records the reported lower sampled GPU utilization with GEMM but similar iteration times, and source-backed next tests. No matched native trace, timing claim, or decision to change defaults.

**Native Pascal build screen:** [[EXP-I96-PASCAL-BP8]] built the unmodified v16 BP8 replay kernels for `sm_60` independently of their shipped host dispatch. No P100 runtime or timing claim. The same receipt re-aggregates archived Ada timings to separate early body preparation from late posterior/accumulation work ([[I96]], [[I97]]).

**v16 native P100:** [[EXP-I81-V16-P100]] (Slurm 680260, 4 P100s, Broadwell, 537,058 600-px particles). It22→23 E-bar 27.4→64.2 min at unchanged 564/564 Fourier widths; the four order-8 passes account for 36.2% of E-bar time. FP32 GEMM was active in the early global regime, not the late local searches. No measured code-only speedup or paired scientific gate.

**Cluster production runs:** [[EXP-I81-CLUSTER-WALL]] records original RELION job `660575` (`1-02:43:39`, 2 nodes / 60 allocated CPUs) and v11 job `672980` (`17:14:07`, 1 node / 30 allocated CPUs). The 1.551× observed elapsed ratio is across different allocations, not a code-only or scientific comparison. v12 is queued; no result yet.

**CPU polishing (separate from CUDA speedup accounting):** [[EXP-POL-RECOMBINE]] measures cropped and native movie resume; [[EXP-POL-TIFF]] isolates the additional 1.31× frame-stage gain from native TIFF strip workers; [[EXP-POL-REFERENCE]] separates skipping reference transforms from cold FFT scaling; [[EXP-POL-FINALIZE]] checks earlier particle availability, not PDF rendering speed. Stage parity on the proxy movie is not a production FSC gate. [[EXP-POL-RAM]] measures the reference input lifetime reduction separately from the existing resume skip, and [[EXP-POL-TILES]] tests the halo geometry on raw movies without claiming a throughput result.

**CPU polishing fit throughput (POL-M11):** [[EXP-POL-M11-FIT]] — on 4 real 8192²×40 LZW movies with the real 600 px reference, the deterministic fast fit path takes 3.47 s/movie at `--j 14` (stock 27.69; stock `--j 1` 59.70) and 2.73–2.84 s/movie with 4 workers. The exact path is bitwise = stock `--j 1`. The R430 projection of 1300–2800 movies/h is modelled, not measured; no FSC gate. Review fixes in `b63699b6` are bitwise-neutral ([[EXP-POL-M11-REVIEW]]). In `9cbd788c` ([[EXP-POL-M11-PLACEMENT]]), re-review fixes and socket-level worker placement leave outputs bitwise unchanged; per-core binding measured slower locally and is opt-in.

**CPU polishing source archive:** [[EXP-POL-V14-RELEASE]] records the clean build/install and exact outputs from the installed CPU tools; this is an integration check, not a new benchmark or a production rank-density claim.

**I100 per-node projector sharing:** [[EXP-I100-NODE-SHARE]] qualifies the v19 file-backed `mmap` sharing: a 400³ double pad-2 reproduction where the v18 `=0` control is OOM-killed at 4 ranks (23.875 GiB) but v19 stays flat (12.141 GiB), −47.5% transform-phase peak on the installed-archive 256³ fixture, and exact CTF/polishing output parity against the v18 binaries. Memory/robustness only: no wall-time, FSC or 10× credit.

**I99 single-rank reference transform:** [[EXP-I99-REF-BCAST]] qualifies the leader-only `Transforming references ...` transform + MPI broadcast for CTF refine and Bayesian polishing (v18): exact `particles_ctf_refine.star` / tracks / FCC / polished-stack parity across serial and 2/3/4-rank arms plus the `RELION_I99_REF_BCAST=0` control and the v17 binary, CTF transform-phase whole-node peak −35.3% at 2/3 ranks, and cold-polishing CPU −42.8% at 4 ranks. Memory/robustness only: no wall-time, FSC or 10× credit.

![[Experiments.base]]
