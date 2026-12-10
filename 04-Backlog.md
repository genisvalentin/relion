# Issues

**One live decision per issue and one owning issue per work package.** Use Bases to browse state, priority and prerequisites. If two issues share a deliverable, merge them or assign its package to one owner and link its consumers. Sharing only an experiment creates no implementation dependency.

New issue: use [[Issue-template]]; add a legacy pointer if replacing a historical ID. `tracking` = non-dispatchable portfolio. `ready` = actionable handoff, not permission to allocate compute. `closed` = decision recorded, not necessarily shipped. Assigned agents update their own issue and evidence records; the integrator owns releases.

For the coordinated scoring work, start at [[02-Roadmap#Scoring portfolio — decision sequence against K1–K3]]. The issue records distinguish standalone entry gates from cross-particle integration requirements; no performance decision was closed by the design update.

For iteration reduction, start with [[D0]] and see [[02-Roadmap#Next research — fewer full map updates at matched quality]]: [[D4]] owns paired particle monitoring and [[D4-Statistical-Policy]]; [[D2]] and [[D3]] are closed, [[D1]] remains parked. [[I80]] is a narrowly scoped follow-up on rebounds that delay costly global-order advances; [[EXP-I80-GLOBAL-STALL]] records the user log and shadow diagnosis. No reopening of the broader schedule policies or change to local entry/final convergence.

[[D5]] owns the two per-particle `adaptive_fraction` decisions: which parents enter pass 2, and which fine samples enter M-step sums. Compare each selector alone and both together at matched quality. No compute dispatch or default change.

[[H5]] is closed on a qualified branch for narrow order-8+ C1/D2 local priors. See [[EXP-H5-BLOCK-TREE]] for the host-stage gain and live quality coverage. It is outside the v11 tag and does not count toward the beta-gal 10× result. The [[EXP-H5-ORDER7|order-7 branch]] remains experimental: it helps tight priors, but the width screen did not establish reliable payoff near the cap limit. Keep the qualified order-8+ policy and flat BB1 below it. No release or 10× ledger change.

- [[I60]] — completed: log the actual coarse and fine Fourier windows per iteration and optics group. [[EXP-I60-FOURIER-BOX-LOG]] verifies serial CPU/CUDA, mixed optics and all 21 MPI beta-gal updates.
- [[I61]] — separate backlog item: an inherited CUDA abort with zero oversampling on the small likelihood fixture.

### Haswell/P100: unchanged iteration time despite lower GEMM utilization

[[I85|Inverse-noise grid reuse]] shipped in [[06-Releases#v12 — relion-opt-v12]] after three strict local FSC passes and a 600 px extraction smoke. [[I81|Production-only handoff]] is the normal 600 px, ~500k-particle ribosome refinement on P100; [[EXP-I81-CLUSTER-WALL]] records the two completed jobs on different allocations and v12 queued. No separate cluster profiling is required. [[I82|Ordered bitmap fine-job setup]] and [[I60|actual Fourier-window logging]] shipped in [[06-Releases#v13 — relion-opt-v13]] after exact live parity and local scientific qualification; no crop change or credible wall gain claimed. [[A7]] owns exact packing/layout tuning; [[I87]] tracks a separate bounded coarse snap-down only if a measured batching crossover justifies changing bandwidth. Defer [[I84|device CTF]] and [[I83|device coarse-to-fine handoff]] until the stage evidence justifies them. Keep GEMM, rescoring, sampling and layout fixed during comparisons. [[C1]] owns portability.

### Multi-body ribosome refinement

The accepted [[FIX-RIB-MB6K|6k three-body ribosome fixture]] and two native baseline repeats are in [[I62]] and [[EXP-I62-BASELINE-288]]. The [[I63|stage and dispatch census]] is complete ([[EXP-I63-MB-CENSUS]]); the numbers in [[03-Results]] for consensus refinement are not a multi-body baseline. The I62 timing receipts used CPU fallback reconstructions ([[I79]]). The source reviewed is `relion-opt-v11` (`3701edcc`), except for the separate I60 logging branch and H5 donor explicitly named in their issues.

- **Done, in the `opt/int16` candidate:** [[I66]], [[I77]], [[I78]] slices 1–2, [[I67]] and the [[I72]] host slice. The `opt/int15` subset ran L3-MBRIB in 1,299.8 and 1,297.2 s against 2,485.0 s for the control (1.91×), and both runs pass every per-body gate ([[EXP-INT14-MB]]). [[I71]] is closed: `--j` is guidance only.
- **Now:**
  - **`opt/int17` candidate** (`77d41fe2`) = `opt/int16` + [[I86]] slices 2/2b + the [[I88]] dispatch guard, both merged cleanly.
    - **I86 slices 2/2b** are exact and gain 7.7–8.2% of the J14 update in the same session ([[EXP-I86-SHIFT-TABLES]]).
    - **Qualified** ([[EXP-INT17-MB]]): L3-MBRIB 1,105.3 and 1,113.2 s against the same-session native's 2,304.7 s (2.09×, 2.07×), and 1.98× / 1.97× against the 2,193.6 s control. Every per-body gate passes against both controls, and the U1 table check is exact.
    - **Before release:** merge the [[I86]] slice-2 shared-memory guard (`a9e71d1c`). Without it, runs with more than 3,072 fine translations abort (`KERNEL_ERROR: invalid argument`; reproduced at ≈ 3,220).
    - **Known minor waste:** for T > 512 (BB7 by the I88 guard), storeWeightedSums still builds BP8's table. At that T the tables usually exceed `RELION_I86_TAB_MAXMB` and are skipped, and the builder is 0.2% of profiled time.
  - **`opt/int18` qualified** ([[EXP-INT18-MB]]), @ `d0c66fe7` = `opt/int17` + the [[I86]] slice-2 guard + slice 3 + slice 4 (wavg groups of 8):
    - L3-MBRIB 1,017.9 / 1,021.9 s against 1,085.2 s for INT17 in the same session (−6.2% / −5.8%);
    - 2.26× against the session native and 2.16× / 2.15× against the control;
    - all per-body gates pass, and both exactness checks are clean.

    It replaces `opt/int17` as the multi-body candidate. The joined pass is now 460 of 1,018 s (45%).
  - **FIX-RIB-MB6K v3 built** ([[EXP-I62-RESTART-V3]]) and the harness default (`FIX_RIB_VERSION`). Native-a: 12 updates, joined pass at 12. In a same-mask comparison the head improves and the LSU is about 0.1 Å coarser.
    - **Profiled** on v3 J12: BP8 56%, fine diff2 32%, grouped wavg 11% ([[I86]]).
    - **Slice 5 (BP8 occupancy) rejected:** every higher-occupancy variant is 1.29–1.56× slower in isolation. BP8 is limited by memory-pipe throughput, not latency. Next candidate: slice 6, fewer shared loads per pair (exact).
    - **Slice 6 accepted:** BP8 keeps each pixel's translated values in shared memory (`RELION_I86_BP8COL=2`), J12 v3 −26.0 s (−5.6%), exact pairs and checks 0 mismatches. `opt/int19` L3 qualification queued.
  - [[I88]] (new, priority 2): BP8's 512-pair shared buffer overflows when one orientation has more than 512 significant translations. Every BP8 release has it, but it needs a very broad translational posterior: a G3 wide-search probe at T = 2,452 peaked at 9 significant translations per orientation. The exact dispatch guard (`wp/I88-bp8-cap` @ `d04e51d3`) joins the next integration branch.
  - [[I64]] closed (accept). Against an exact accumulation of the same float contributions, BP8 is the most accurate back-projection kernel: head body 2.1e-6, against BB7 2.2e-5 and scalar 2.5e-5 ([[EXP-I64-BP-EXACT]]). The map difference to upstream is the atomic kernels' accumulation error, and the identical-launch "floor" understates it about 100×.
- **New, from user review:** [[I89]] (priority 2). All bodies share one sampling, set by the best body. On FIX-RIB-MB6K the head (about 6° accuracy) is frozen for it6–13, then searched at 0.234° in the final pass, where it dominates the joined-pass cost. Per-body auto-refine sampling, with the diameter estimated from the body mask, is a scientific-behaviour change and must pass per-body gates.
- **New, from user review:** [[I90]] (priority 2): a per-body image box.
- **New, from I90 S0b:** [[I91]] (priority 1): projector maps held twice on the device (K1 copy plus the separate arrays); 288 px final iterations run out of memory with two followers on 8 GB.
  - **Code reading:** each body is already body-centred, both the reference (`ml_model.cpp:1660–1669`) and the image (`ml_optimiser.cpp:6231–6247`). Its alignment image is masked to the body radius plus offset range (`6625`), yet all Fourier work runs on the full 288 box.
  - **Limit:** CTF delocalization. At the joined pass (Δf p95) the head's alignment box can shrink to about 0.65 of the pixels, 0.5 earlier. Reconstruction needs the full box unless it is cropped by the body's own resolution.
  - **Estimate** (v2 shares): about 16% less joined-pass GPU work from alignment only, about 36% with the head's reconstruction cropped too. Not exact, so opt-in and gated.
  - **Next:** S0 is a stock-RELION proxy (`relion_particle_subtract --recenter_on_mask --new_box`, then focused head refinements at 288 vs the D1 box) on FIX-RIB-MB6K v3.
- **Next, by remaining cost** (the joined pass is 52% of the INT15 L3 wall and device-saturated): [[I86|wavg]] and BP8 in the joined pass, [[I65|fine diff2]], the [[I72|CUDA other-body projection]] (56% of worker time at U7), [[I78]] slice 3 (leader concurrency across bodies; the leader is 9.25 s of the 9.8 s U1 FSC phase), [[I75|omit GPU uploads of host-only overlap variants]] and [[I68|H7-S10 scoring-input residency]].
- **Already engaged; qualify rather than re-port:** [[I65|FD3 and related fine-path policies]] run in every body pass. [[I70|I60 logging]] needs a multi-body regression test.
- **Low on this fixture:** [[I73|exact within-particle slice reuse]] (0 exact repeats; every pair has an overlap variant), [[I69|H14 raw-image reuse]] (reads < 1%), [[I74|A2 batching]] (not engaged) and [[I76|I59 accuracy overlap]] (0.9–2.7 s per update). All subtraction issues preserve the stock in-place target-body order and `pointer_body_overlap` semantics.

![[Issues.base]]
