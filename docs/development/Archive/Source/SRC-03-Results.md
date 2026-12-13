---
tags: [relion, results]
---
# 03 — Results (measured)

Benchmark: beta-galactosidase auto-refine (4501 particles, box 256, D2, job019 flags with `--pad 1`). Layout `mpirun -n 3`, `--j 4`, no MPS. RTX 2000 Ada Laptop. Acceptance rule and tools: [[SRC-05-Test-Environment|05-Test-Environment]].

## Headline (code changes only)

Code speedups below exclude flag changes and setup changes; L0–L3 and M0–M8 are defined in [[SRC-05-Test-Environment|05-Test-Environment]].

| run (L3)                         | code                         | flags    | wall s        | speedup                   | masked FSC 0.143 | masked FSC 0.5  | mean FSC 60–120   |
| -------------------------------- | ---------------------------- | -------- | ------------- | ------------------------- | ---------------- | --------------- | ----------------- |
| baseline (2 runs)                | `opt/base`                   | baseline | 601.2 / 603.4 | 1.00×                     | 3.0087 / 3.0103  | 3.4951 / 3.4938 | 0.49726 / 0.49723 |
| **code only**                    | `opt/int2` (`relion-opt-v1`) | baseline | **234.3**     | **2.57×**                 | 3.0099           | 3.4939          | 0.49706           |
| code + proposed defaults S1 + S2 | `opt/int2`                   | + S1, S2 | 179.6         | 3.35× (S not yet counted) | 3.0196           | 3.4912          | 0.49978           |

- **Code only: 2.57× end-to-end, the same resolution as the baseline.**
- E-step time summed over the run: 504 s → 190 s (2.65×).
- Per iteration (E-step, s), baseline → code only:
  - global order 2: 13.2 → 6.7;
  - global order 3: 24.3 → 15.8;
  - local 0.94°: 24.4 → 10.2;
  - local 0.23°: 63.6 → 13.1 (4.9×).
- The S1/S2 gain (234 → 180 s) counts only once the S cards in [[SRC-02-Roadmap|02-Roadmap]] are accepted.

## L1 enablement (legacy coarse replay)

The source branch `wp/L1-capture` (`1cff3ffb`) adds environment-gated capture at `runDiff2KernelCoarse`. With `RELION_L1_CAPTURE_DIR` unset, a follow-up L5 L2 run exited 0 and wrote no capture; captured L5 run also exited 0 (6.028 s vs 6.081 s uncaptured; single runs, not a timing claim).

The first working L1 slice captures only the first non-CC CUDA coarse-diff2 invocation (2D particle data, 3D projector): translation phase arrays, `corr_img`, particle Fourier input, Euler matrices, real/imag projector CUDA arrays, manifest, and golden diff2 output. The standalone harness invokes the same templated kernel and handles orientation tails. This is not yet general all-stage replay.

| capture | outputs replayed | max absolute error | max relative error | values > 1e-4 | result |
|---|---:|---:|---:|---:|---|
| G3 global | 774,144 | 0.05762 | 4.14e-5 | 0 | PASS |
| G3 automated-script smoke | 774,144 | 0.05811 | 3.90e-5 | 0 | PASS |
| L5 local/orientation-tail | 756 | 0.03516 | 3.25e-6 | 0 | PASS |

The 1e-4 threshold accommodates observed FP32 atomic accumulation differences. Capture recipe and limits: `/opt/relion-opt-tools/testbed/l1bench/README.md`. This is correctness replay, not a performance claim. Fine diff2, weight conversion, BP/wavg remain uncovered (I21 in [[SRC-04-Backlog|04-Backlog]]). This fixture comes from `opt/base`; it does not exercise the integrated K1 path used by A1.

## A1 — FP32 coarse diff2 tracer (opt-in; no speedup)

`wp/A1-fp32` at `89060e49`; base `ac37b9d8`. Native Ada build and production-linked coefficient test pass. In-process same-input diagnostics against K1 direct: G3 12,386,304 scores, max relative error `7.51e-7`; L5 15,792 scores, `1.24e-6`; no nonfinite scores. This is live comparison, not offline L1 replay.

| L2 regime | K1 direct median E-step | A1 median E-step | Pad-1 comparisons |
|---|---:|---:|---|
| G3 | 5.192 s | 6.069 s | 3/3 pass |
| L5 | 1.283 s | 1.355 s | 3/3 pass |

Interleaved sub1000 comparisons with unchanged flags/layout; poses and shifts unchanged. Independent lead rerun (`runs/A1/lead-L5.V6xlOt`) matched 200 particles and passed pad-1 thresholds, with max relative score error `1.33e-6` and no nonfinite scores. Raw artifacts and recipe: `testbed/runs/A1/README.md`, `summary.json`. The default remains K1 direct; no L3 speedup, wider mode coverage or scientific box changes claimed.

## Q5b/Q5-9 — Tiled coarse scratch reuse (opt-in)

`wp/Q5b-coarse-workspace` at `32ed43c2`; `RELION_Q5_COARSE_WORKSPACE=1` retains at most 4 MiB per CUDA worker. Two CUDA CTests, sanitizer stress, and all six interleaved single-class pad-1 L2 pairs passed. Independent lead L5 (200 particles) passed pad-1 gates with identical poses and shifts. L5 trace: event records 81,014 → 80,014; per-thread stream syncs unchanged (17,000), plus four teardown syncs. This is a reduction in **records**, not event creation.

| L2 regime | Median expectation off → on | Median wall off → on |
|---|---:|---:|
| G3 | 5.222 → 5.190 s | 8.432 → 8.401 s |
| L5 | 1.327 → 1.294 s | 4.505 → 4.559 s |

No end-to-end speedup established. Actual multi-class refinement, MPI/multi-GPU runtime and forced OOM were not tested; transient multi-class alignment remains open (I25 in [[SRC-04-Backlog|04-Backlog]]). Raw artifacts: `testbed/runs/Q5b-coarse-workspace/README.md`, `summary.json`, `trace-summary.json`.

## I25 — Multiclass scratch alignment

`wp/I25-align` (`3db84637`, tests `99cab921`, based on Q5b workspace) aligns transient class slices as well as the reused path. Real odd-translation (`T=21`) two-class workload: 578 pre-fix sanitizer errors; zero in six fixed direct/expanded cases covering workspace on, off, and over-cap fallback. Direct traces confirm simultaneous class-stream work; expanded was sanitizer-tested, not independently traced. All 18 pad-1 comparisons passed. Workspace-off wall medians were 8.368 → 8.293 s (G3) and 4.475 → 4.502 s (L5); no speedup established. Raw: `runs/I25-align/{pad1-score.json,verified-traces-timing.json}`. Not yet integrated.

## I17 — Remove accelerated image-constructor deep copies

`wp/I17-image-ref` (`db4c1775`) reads dimensions via const reference without retaining the source. The focused probe independently reproduced two payload copies (37,536 bytes) before the fix and zero after. Native `sm_89` binary inspection found all three production copies gone. Six paired G3/L5 L2 comparisons and twelve controls passed the pad-1 gates. Median expectation: 5.222 → 5.194 s (G3), 1.291 → 1.276 s (L5); median wall: 8.457 → 8.442 s and 4.552 → 4.534 s. No end-to-end gain established; MPI binary built, but MPI runtime and alternate masks not tested. Raw: `runs/I17-image-ref/summary.json` and `README.md`.

## T1 — Fixed-stage MPI profile

Diagnostics `1f9f840f`, based on `opt/int2`; native sm_89, beta-gal L3, n3/j4, no MPS, unchanged flags. The 232.287 s iteration window includes particle dispatch/work 186.295 s, M-step reconstruction phase 14.544 s, accuracy 12.204 s, setup 7.934 s, and output and temporary writes 4.103 s. The inverse FFT's measured cross-rank union was **4.596 s**, nested within reconstruction. This is stage attribution from one profiled run, not a speedup or a claim that all stage time can be removed. Both FSC gates pass versus C1 and the pinned baseline. Rank-1 accuracy work is the next fixed-stage target; particle work still dominates overall. Raw: `runs/T1-fixed-profile/{REPORT.md,stages.json,L3.log,L3/fixed.rank*.tsv}`.

## T1 — Nominal-projection reuse in the accuracy estimator

Opt-in `RELION_T1_ACCURACY_REUSE=1`, `wp/T1-accuracy-reuse` (`9ac12356`); rank-1 MPI, single-image non-tomographic 2D particles, 3D reference. Same-input audits with and without CTF matched probe arrays, SNR, decisions and estimates by byte fingerprint. Nominal projection calls: **1,084 → 100** (no CTF), **2,791 → 100** (CTF).

Same-binary beta-gal n3/j4 L3 pair: accuracy compute **12.388 → 7.460 s** (−39.8%), total **238.233 → 236.015 s**. Both corrected masked FSC deltas versus control (**+0.00063 / −0.00006 Å**) pass the strict and 0.10 Å gates. One pair with differing host load does not establish repeatable wall gain. Remains opt-in; unsupported paths retain baseline behavior. Raw: `runs/T1-accuracy-reuse/REPORT.md` and per-run artifacts.

**Second timed pair:** Same native binary and 21-iteration trace; both refinements exited 0 and wrote their final half-maps. Accuracy compute **12.036 → 7.714 s** (−35.9%; all 20 measured accuracy calls faster), but launcher wall **236.260 → 240.418 s**. The additive completion-boundary attribution shows **4.323 s less in the accuracy phase**, offset by **6.149 s more in particle dispatch/work** and smaller changes elsewhere. This is attribution, not evidence that reuse caused slower particle dispatch. Start load also differed (1-min load control 7.07, reuse 1.29). Across the first two pairs, the stage saving repeats but wall deltas have opposite signs. The final three-pair verdict follows. No promotion or end-to-end speedup credit. Raw: `runs/T1-accuracy-repeat/*-r2.{log,stages.json}`.

## Q5 integration — native workspace-off/on L3

`857f12cf` combines I25 and I17. Native `sm_89`, beta-gal n3/j4, baseline flags, no MPS, workspace off. L3 exit 0 in **235.2 s**; corrected masked FSC crossings **3.0089 / 3.4938 Å**, mean FSC **0.49704**. Versus C1, Δ **−0.00098 / −0.00019 Å**; versus pinned pad-1 baseline, Δ **+0.00026 / −0.00137 Å**. Both gates pass against both references. No new speedup established compared with C1's 234.3 s. The earlier CPU-only attempt is invalid. Raw: `runs/Q5-integration/native/`.

With the same native binary and `RELION_Q5_COARSE_WORKSPACE=1`, L3 exited 0 in **237.3 s**; corrected masked FSC **3.0098 / 3.4937 Å**, mean FSC **0.49736**. Versus workspace off, Δ **+0.00084 / −0.00007 Å**; versus pinned pad-1, Δ **+0.00110 / −0.00144 Å**. Both gates pass against both controls. One run per setting with different host load; no speedup or regression established. Reuse remains opt-in. Raw: `runs/Q5-integration/workspace-on/`.

## Q5-6d — Duplicate translation upload removal

Opt-in `RELION_Q5_TRANSLATION_REUSE=1`, `wp/Q5-translation-reuse` (`0116d71e`). Native G3/L5 verified 252 phase values bit-for-bit per particle (1,000 per regime); one fewer pooled device allocation and one fewer **1,008-byte H2D** per eligible particle, with unchanged CUDA stream waits. All 34 pad-1 comparisons passed, including skip-rotate and first-CC fallback tests. Median L2 expectation off → on: **5.187 → 5.198 s** (G3), **1.267 → 1.264 s** (L5). Within observed spread; no speedup established. Eligible CUDA mode is one ordinary 2D image/3D reference with one class/body and supported oversampling, with no reuse across particles. No MPI L3 claim. Raw: `runs/Q5-translation-reuse/{README.md,summary.json,trace-summary.json}`.

**T1 final replicated verdict (I27).** All three pairs used the same native binary, with complete half-maps. Median rank-1 accuracy compute **12.074 → 7.460 s (−38.2%)**; median launcher wall **236.930 → 236.015 s (−0.39%)**. Paired wall deltas **−2.218, +4.158, −4.956 s**; the small median wall difference is not a repeatable end-to-end gain. All three matched pairs and all six runs versus pinned pad-1 passed both corrected masked FSC limits and historical strict checks. Keep opt-in, no speedup credit. Raw: `runs/T1-accuracy-repeat/{summary.json,paired-gate-r2.txt,paired-gate-r3.txt,gate-vs-pinned.txt}` and `runs/T1-accuracy-reuse/`.

## I14 — accelerated significance cutoff initialization

`86dedc1c` initializes the scalar to zero where non-CC coarse selection passes a mask instead; CC and fine cutoffs are untouched. The production-path diagnostic's injected NaN sentinel reached the original epilogue in normal, single-hypothesis and no-oversampling cases; all four cases (including CC) passed after the fix. This demonstrates the missing assignment, not naturally occurring NaNs. Uninstrumented serial control and fixed serial/MPI binaries verified native `sm_89`. Pad-1 G3/L5 and CC/single L2 comparisons passed with no pose or shift differences and minimum paired-map FSC ≥ **0.9999999939**. No integrated L3 or speed claim. Raw: `runs/I14-significance/{red.log,green.log,qualification.log,L2/summary.json}`.

## I16 — helical noise-mask transfer ordering

`224d5577` adds a stream wait before the host read only on the helical noise-mask path. Native `sm_89` serial and MPI builds verified. The isolated GPU pinned-copy probe returned **1,024/1,024** stale values without a wait and the exact payload with the wait. All CUDA 2D smoke modes passed (helical noise, helical zero, nonhelical noise), including output identity and mode checks on 200 beta-gal particles. The first verifier failed because STAR scalar labels retain their leading underscores, not because RELION failed; the corrected verifier rechecked the existing result before running the controls. This exercises branch conditions, not scientific helical quality. No full helical FSC or performance result. Raw: `runs/I16-helical-noise/{pinned-check.log,smoke-resume.log,smoke/}`.

## Q5 correctness — combined I14/I16 qualification (I42)

`d85bcfdf` contains only those two fixes over `857f12cf`. Native CUDA serial/MPI and hashed controls verified. Fresh workspace-off beta-gal L3 used unchanged n3/j4 pad-1 flags and the pinned input and mask; both runs exited 0 with both half-maps. Fixed corrected masked FSC **3.0097 / 3.4936 Å**; deltas **+0.00015 / +0.00049 Å** versus matched Q5 control and **+0.00101 / −0.00156 Å** versus pinned baseline. Both 0.10 Å and strict checks pass. All three combined CUDA 2D branch smokes passed on the same 200 images: helical noise, helical zero, and nonhelical noise. This is not full helical-map FSC qualification. No default branch change or speedup claim. Raw: `runs/Q5-correctness/{qualification.log,fsc-paired.txt,fsc-pinned.txt,helical-smoke.log}`.

## Q6 — live 2D CTF profile (I37)

Native Ada MPI, pinned beta-gal L3 (n3/j4, pad 1, no MPS). Enabled smoke captured both followers; no-CTF and opt-out emitted nothing. Full refinement exited 0 with both final half-maps. Corrected masked FSC **3.0108 / 3.4939 Å** (Δ **+0.00214 / −0.00118 Å**; mean FSC Δ **−0.00027**): both 0.10 Å limits and the historical strict gate passed.

- **94,521** eligible calls recorded across 21 passes, none dropped. **42.86%** matched the same particle and exact key from an earlier iteration, close to the earlier 45% checkpoint estimate for retaining every per-particle grid (different coverage).
- **288 distinct exact keys per follower**; **98.93%** of records were in excess of one evaluation per distinct key per follower and iteration. This is an offline duplicate count, not a measured cache hit rate. All observed keys were ordinary unpadded, non-premultiplied CTF. Holding all distinct coefficient payloads would use **26.0 MiB per follower**, versus **1,134 MiB combined** for one largest grid per particle; excludes overhead and temporaries.
- Producer work totaled **37.39 worker CPU seconds** (19.02 s on exact prior-iteration key revisits). These are sums across workers, not wall-clock savings. No cache was enabled and no speedup is claimed. Next: prove coefficient-byte equality on identical effective keys before testing a bounded cache. Raw: `runs/Q6-live-ctf/L3/{summary.json,fsc-gate.txt,trace/}`.

## Q6 — live coefficient-byte parity (I39)

Opt-in diagnostic `8736155e`, native sm_89 MPI, pinned beta-gal L3. The producer still recomputed every call; the diagnostic compared each eligible repeated exact key against its first complete array on the same follower. Of **94,521** eligible calls, **93,945** were compared; **40,077** comparisons crossed both particle and iteration. **Zero byte mismatches or capacity/allocation drops**, 288 distinct keys and about 26 MiB of coefficient payload per follower. Both-follower smoke, no-CTF and opt-out passed. Results do not cover padding, premultiplication, multiple images, tomography, even aberrations or magnification matrices; unsupported-mode checks other than no-CTF were host classifier tests.

Corrected masked FSC **3.0097 / 3.4938 Å**, deltas **+0.00106 / −0.00134 Å** versus pinned baseline. Both 0.10 Å limits and the historical strict check passed. No production cache or performance claim. Raw: `runs/Q6-ctf-parity/qualification.0JUlS0/`.

## Q6 — bounded cache warm screen (I40)

Same native sm_89 binary, opt-in bounded exact-key cache (implementation `dd645d20`), pinned beta-gal MPI. Both-follower diagnostic verified **152 cache-hit payloads byte-for-byte** against fresh calculation. All **200** no-CTF smoke calls bypassed the cache; the byte-parity audit forced recomputation when both switches were set. Padded bypass verified on host only.

One unscored warm pair completed with all four half-maps. Wall **234.5 → 227.0 s (−3.2%)**; summed expectation **190.7 → 184.2 s**. Cache-on vs same-binary off: corrected masked FSC Δ **+0.00017 / −0.00012 Å**; both 0.10 Å limits and strict gate passed, also versus pinned baseline. Warm-up is excluded from the scored verdict below. Raw: `runs/Q6-ctf-cache/qualification.kO3T42/`.

**Scored L3 verdict:** Three alternating same-binary pairs, cache-off **234.3 / 234.0 / 234.7 s**, cache-on **226.9 / 227.4 / 227.2 s**. Median paired wall reduction **3.16%**, range **2.82–3.20%**; median paired reduction in summed expectation time **3.35%**. All six native CUDA refinements completed the pinned schedule with both half-maps. All paired and pinned-reference comparisons passed both **0.10 Å** corrected masked FSC limits and the strict check. Maximum absolute paired crossing deltas **0.00187 Å (0.143)** and **0.00084 Å (0.5)**. This establishes a code-only opt-in gain on beta-gal, not a default change or cross-dataset result. Raw: `qualification.kO3T42/{l3-timing.txt,L3-pair*-fsc*.txt}`.

## Q6 — EMPIAR-10028 transfer screen (I41)

One matched native MPI cache-off/on pair on the frozen 30k ribosome (same executable, n3/j4, no MPS, unchanged scientific settings). Both runs exited 0 and produced both final half-maps. Wall **2817.325 → 2822.814 s (+0.195%)**: the beta-gal gain did not appear in this pair, and a single pair does not establish a regression. Corrected masked FSC **3.7840 → 3.7753 Å (0.143)** and **4.8169 → 4.8103 Å (0.5)**; Δ **−0.00868 / −0.00658 Å**, mean FSC Δ **+0.00051**. Both 0.10 Å and strict checks passed against the same-binary control and historical baseline. No transfer speedup credit or default change. Raw: `runs/Q6-ctf-transfer/{paired-timing.json,same-binary-fsc.txt,historical-fsc.txt}`.

### Ribosome cache-capacity diagnosis (checkpoint proxy)

No new GPU run. Both transfer arms had the same 29 logged angular schedules; 28 printed expectation timers summed to **2526.212 s off / 2532.649 s on**. The initial STARs matched all 30,000 image/half-set assignments. Each half contained **308 distinct defocus U/V/angle triples**. The cache-off model checkpoints reported **18 distinct positive current sizes** across the 28 timed iterations, including **36, 106, 74, 146** in the first four. If all triples occur at each of those production grids and are eligible, these four alone need **at least 1,232 keys per follower**, exceeding the **1,024-key** cap; retaining the 18-grid cross-product would require about **617 MiB per follower** even with just one key per triple and grid (8-byte coefficients). This is a saved-checkpoint proxy, not a measured hit rate or a demonstrated cause of the timing result. The current cache never evicts admitted entries, so inspect live admissions and bypasses by grid before increasing caps, choosing an eviction policy, or repeating timing.

### Ribosome live cache-capacity verdict (I44)

Native MPI grid smoke and continuous frozen 30k diagnostic completed (`5504fac1`; no hit recomputation, but instrumented and untimed). Both followers retained **308 → 616 → 924 → 1,024 keys** in iterations 1–4. At grid 146 in iteration 4, only 100 entries per follower could be inserted; combined **19,971** calls bypassed the key cap. Retained payload was **31,361,280 bytes per follower**, below the 64 MiB cap. Across **870,000 eligible calls**, **97,980 hits (11.26%)**, **769,971 key-cap bypasses (88.50%)**, 2,048 insertions, one racing miss, no byte-cap bypasses. **Zero hits in iterations 5–29**. This confirms stale-grid capacity pressure, not that any particular retention change improves wall time or passes quality. Pilot an iteration-boundary retirement of inactive grids under the same caps; neither changing the grid nor increasing caps is required for that experiment. Raw: `runs/Q6-grid-diagnostics/full-30k/grid-summary.tsv`.

## Q6 — 2D CTF cache checkpoint screen

`runs/Q6-ctf-screen/{screen.py,C1.json}` replayed the model-size remap and exact-grid keys over **90,020** serialized C1 checkpoint particle records. The six input CTF metadata fields were unchanged at STAR precision. One retained grid per particle yielded **25%** modeled hits and **722 MiB** peak combined RFLOAT array payload; retaining every visited key yielded **45%** and **3,741 MiB**. Cache metadata and transient storage are excluded. These are offline checkpoint estimates, not actual L3 hit rate or time saved; the screen omits the unnumbered final pass and does not validate CTF equivalence or runtime input bits. Measure live result grids and CTF time before allocating a general cache.

## Q2 — Bound CUDA diff2 to nonempty pixel tiles

`wp/Q2-diff2-ceil` (`5bbf5c86`), native sm_89. Pass-count regression passed **16/16** (zero, exact multiples, tails, and integer limits); direct coarse/fine and CC kernel tests showed max relative score deviation **3.73e-7**. Legacy coarse real-input replay max relative change was **2.24e-7** (G3) and **1.77e-7** (L5). All six G3/L5 L2 pairs passed their pad-1 gates. The common K1 tiled coarse kernel and the shared soft-mask partitioning helper are untouched. Median wall G3 **8.497 → 8.533 s**; no gain established. Not integrated; no full MPI L3 qualification. Raw: `runs/Q2-diff2-ceil/{README.md,score.json,pass_count_green.log}`.

## Per work package (L2, 1000 particles, interleaved A/B, median of ≥3)
| WP | change | stage / kernel effect | E-step effect | correctness |
|---|---|---|---|---|
| Q0 | CUDA event pool | allocator lock waits removed | L5: 3.19 → 2.90 s (j4), 2.75 → 2.39 s (j8) | identical |
| Q5 | 25 same-stream syncs removed, 8 cross-stream pairs → events, scalars kept on the device, dead D2H removed | syncs 63 → 17 per particle, D2H 24 → 19 | L4 −5.0 %, L5 −1.3 %, G3 −1.3 % (j8) | identical poses |
| H1 | parallel `calculateExpectedAngularErrors` | per-iteration overhead | small | deterministic (thread-private RNG replica) |
| K2 | `backproject3D` / `wavg`: one block per orientation → pixel tiles | BP 659 → 29 µs, wavg 338 → 7.7 µs per particle (L5); 12.6–44× | L5 −13.8 %, L4 −9.5 % | map FSC ≥ 0.9999999939 |
| K1 | coarse diff2: per-particle translated images, 3×7 register tiles, 48-orientation blocks, pipelined float2 texture | G3 5.85 → 3.65 ms; L5 0.88 → 0.10 ms per particle | G3 −33 %, L5 −12 %, L4 −8 % | max relative diff2 deviation 1e-6; identical poses |
| H2 | local-search prior selection: cached direction / symmetry-mate vectors, no per-direction allocations | prep: 4 ms → ≈0 per particle (order 5) | L5 −27 % | identical poses and significant-sample counts |

Each change can be switched back to the original at run time: `RELION_D2C_IMPL=0`, `RELION_BP_IMPL=orig`, `RELION_WAVG_IMPL=orig`, `RELION_H2_OFF=1`, `RELION_ACC_SERIAL=1`.

## Proposed default-flag changes (track S, not counted yet)
| code | flags                                                | measured on baseline code                                                                           | resolution                                                 |
| ---- | ---------------------------------------------------- | --------------------------------------------------------------------------------------------------- | ---------------------------------------------------------- |
| S1   | `--maximum_angular_sampling 0.5 --auto_resol_angles` | 601 → 376 s; drops the three 0.23° iterations (63 s each)                                           | 3.0170 / 3.4862 / 0.49976: pass                            |
| S2   | `--maxsig 100`                                       | iteration 2 (broad posteriors after the CC iteration, median 237 significant samples): 16.8 → 5.2 s | pass (combined with S1)                                    |
| S3   | `--auto_local_healpix_order 3`                       | −8 % on top of S1 + S2                                                                              | mean FSC −0.006: rejected as a default                     |
| —    | `--maximum_angular_sampling 1.0`                     | 1.75×                                                                                               | FSC 0.5 +0.04 Å: fails old strict gate; see relaxed screen |
| —    | `--auto_ignore_angles`                               | 2.1×                                                                                                | premature convergence: fail                                |

## Historical schedule runs screened at the 0.10 Å resolution gate

Recomputed from saved corrected masked FSC curves using the unchanged job020 postprocessing. Reference for this screen: `runs/L3/baseline_pad1` (3.0087 / 3.4951 Å, mean 0.49726); the independent baseline repeat was 3.0103 / 3.4938 Å. Timing is historical, not a new paired measurement. Old strict failures remain visible; none of these rows is a new default or a code-only speedup.

| Archived run (`runs/L3x`) | Wall | FSC 0.143 / 0.5 (Å) | Mean FSC | 0.10 Å crossing gate | Historical strict gate |
|---|---:|---|---:|---|---|
| `C2_code_plus_S1S2` | 179.6 s | 3.0196 / 3.4912 | 0.49978 | Pass | Pass |
| `S1_maxang1` | 344.5 s | 3.0103 / 3.5317 | 0.48202 | Pass | Fail |
| `S2_maxang1_fast` | 287.5 s | 3.0180 / 3.5363 | 0.47889 | Pass | Fail |
| `D1e_S5_sub15v2` | 387.4 s | 3.1686 / 3.7398 | 0.42173 | Fail | Fail |

## Scoped post-CC cap (S2 development, opt-in)

One same-binary L3 beta-gal MPI pair (`runs/S2-adaptive/{off,on}`, n3/j4, no MPS), changing only the experimental post-CC cap: wall **234.403 → 227.872 s** (−2.79%); iteration-2 expectation **16.473 → 7.761 s** (−52.89%). Both ran 20 iterations. Same-mask corrected FSC 0.143 **3.0093 → 3.0102 Å** and FSC 0.5 **3.4938 → 3.4921 Å**; mean FSC **0.49730 → 0.49762**. The pair passes both the 0.10 Å and historical strict gates. Single paired result; not a promoted default, and not included in the code-only headline. CUDA MPI continuation and explicit `--maxsig -1` / `37` precedence passed on `b964494a`; CPU runtime and cross-dataset quality are unverified (I26).

## S1/S2 sweep — angular-sampling limit with scoped post-CC cap

Same binary (`runs/S1S2-sweep.StT4qP/binary.sha256`), beta-gal n3/j4, no MPS, same postprocessing. Both candidates used `--auto_resol_angles --post_cc_maxsig`. Deltas below are against the pinned `runs/L3/baseline_pad1`; both also pass the 0.10 Å gate against the same-binary `runs/S2-adaptive/off` reference (234.403 s).

| Angular limit | Wall | Iterations | FSC 0.143 (Δ) | FSC 0.5 (Δ) | Mean FSC (Δ) | Gate / strict |
|---|---:|---:|---:|---:|---:|---|
| 0.5° | 189.7 s | 16 | 3.0211 Å (+0.01240) | 3.4877 Å (−0.00742) | 0.49978 (+0.00253) | pass / pass |
| 1.0° | 171.6 s | 15 | 3.0547 Å (+0.04600) | 3.5483 Å (+0.05313) | 0.48209 (−0.01516) | pass / fail |

Two additional same-binary runs per limit (`runs/S1S2-repeat.DlkHS6`) reproduced the difference. The table below combines the original pair and the alternating-order repeats. Deltas are versus the pinned pad-1 baseline; the strict/relaxed verdicts also hold against the same-binary off run.

| Limit | Wall median (range), s | FSC 0.143 Δ, Å | FSC 0.5 Δ, Å | Mean FSC Δ | 0.10 Å / strict |
|---|---:|---:|---:|---:|---|
| 0.5° | 181.0 (180.2–189.7) | +0.00249 to +0.01240 | −0.00742 to −0.00724 | +0.00223 to +0.00321 | 3/3 pass / 3/3 pass |
| 1.0° | 169.0 (167.5–171.6) | +0.04529 to +0.05013 | +0.05186 to +0.05571 | −0.01516 to −0.01500 | 3/3 pass / 0/3 pass |

On this dataset the 1.0° setting reduced median wall by **6.6%** versus 0.5°. Host load varied across runs. Keep both experimental until a second-dataset check; use 0.5° when retaining historical strict quality. These scheduling gains do not count toward the code-only headline.

## TRPV5–CaM transfer fixture — 50 Å-start baseline screen

EMPIAR-10256 C1 subset (4,821 deposited particles, same fixed mask/reference strategy; native n3/j4 CUDA, S2 disabled). First baseline completed in **260.701 s** with both half-maps. Corrected masked FSC crossings **7.0114 / 9.1317 Å**, mean FSC shells 60–120 **−0.00184**. The finest logged angular sampling was **1.875°**: the run cannot distinguish 0.5° and 1.0° angular limits, so it is not a transfer-quality benchmark. The 15 Å-start repeat reached 0.9375° and yielded 6.5670 / 8.4610 Å; reconstruction at deposited poses yielded 4.0019 / 7.3780 Å. User retired this fixture; no schedule variants were run. Raw: `runs/EMPIAR-10256/`.

## EMPIAR-10028 — 10,000-particle baseline

Native CUDA MPI (`n3/j4`, no MPS, pad 1, 60 Å low-pass start, no S1/S2 shortcuts). Selective HTTP ranges supplied exactly 10,000 images from 105 stacks (5,184,000,000 payload bytes); RELION seeded the split (5,087/4,913). Exit 0 in **1,231.015 s** over 29 iterations; both final half-maps verified. Corrected masked FSC crossings were **4.4694 Å at 0.143 / 7.1844 Å at 0.5**. Finest logged sampling was **0.234375°**, so the angular limits could matter, but the subset missed the near-3 Å target. Raw: `runs/EMPIAR-10028/baseline-10k-r1/`. Neither new subset qualifies; refinement-flag testing paused at user direction.

## EMPIAR-10097 — 10,000-particle baseline

Single-gold-standard CUDA MPI baseline (`n3/j4`, no MPS, pad 1, fresh 30 Å start, no S1/S2 shortcuts) on exactly 10,000 particles obtained by HTTP range (2,621,440,000 image bytes). Deposited split 5,016/4,984 retained. Exit 0 after 18 iterations in **375.662 s**, both final half-maps verified. Corrected masked FSC crossings **6.5413 Å at 0.143 / 8.2421 Å at 0.5**; finest logged angular sampling **1.875°**. This is a completed subset baseline, not a near-3 Å transfer fixture and not an angular-limit test. Raw: `runs/EMPIAR-10097/baseline-10k-r1/`.

## EMPIAR-10028 and EMPIAR-10097 — 30,000-particle baselines

Each subset retains the manifest-verified original 10,000 and adds 20,000 unique images via selective HTTP ranges (new payload: 10,368,000,000 bytes and 5,242,880,000 bytes respectively). These are fresh native CUDA MPI `n3/j4` refinements, using the matching 10k reference, mask and settings, not continuations or S1/S2 variants. Both exited 0 and produced both final half-maps.

| Dataset | Wall (s) | Iterations | Corrected masked FSC 0.143 / 0.5 (Å) | Finest logged sampling |
|---|---:|---:|---|---:|
| EMPIAR-10028 | 2803.133 | 29 | 3.7799 / 4.8118 | 0.234375° |
| EMPIAR-10097 | 1395.064 | 17 | 4.8040 / 7.0129 | 0.9375° |

EMPIAR-10028 is the stronger candidate, and it samples finely enough to exercise both angular limits, but neither baseline reaches the near-3 Å target. Refinement-flag testing remains paused. Raw: `runs/EMPIAR-10028/baseline-30k-r1/` and `runs/EMPIAR-10097/baseline-30k-r1/`.

## EMPIAR-10097 — accepted 50,000-particle HA-trimer baseline

Native CUDA MPI (`n3/j4`, no MPS, pad 1, unchanged 30 Å start/reference/mask from HA-30k; no experimental schedule switches). Exactly 50,000 distinct source images, including all prior 30,000 and 20,000 new ones (5,242,880,000 image bytes), deposited half-sets **25,061 / 24,939** preserved. Exit 0, **2,422.217 s**, 17 iterations; both half-maps verified. Corrected masked FSC **4.7588 Å (0.143) / 6.2227 Å (0.5)**; mean FSC shells 60–120 **0.06034**. Finest logged sampling **0.9375°**. This accepted baseline is the matched quality reference for future HA candidates; verify schedule engagement rather than assuming both angular caps will matter. Raw: `runs/EMPIAR-10097/baseline-50k-r1/`.

## EMPIAR-10028 30k — combined S1/S2 transfer screen (quality fail)

Same frozen 30k input, binary, mask/reference and MPI layout as the baseline; only `--maximum_angular_sampling 0.5 --auto_resol_angles --post_cc_maxsig` differed. The scoped cap was logged and the finest sampled angle changed from 0.234375° to 0.46875°. Both runs exited 0 with both half-maps. Wall **2803.133 → 2487.088 s (−11.3%)**, 29 → 27 iterations. Corrected masked candidate FSC **3.8091 / 4.9867 Å**: deltas **+0.02915 / +0.17492 Å** and mean FSC delta **−0.00942**. FSC 0.5 failed the **0.10 Å** limit; neither gate passed. The wrapper exited 1 for the quality gate, not MPI/refinement failure. No accepted speedup or default change. Raw: `runs/S1S2-ribosome-transfer/angle-0.5-r1/`.

## EMPIAR-10028 30k — isolated S2 checkpoint check (I36)

Joined the completed iteration 1–4 particle STARs by image identity: all 30,000 images and half-set assignments match the baseline at every checkpoint. The cap logged exactly once, at iteration 2. Iteration 1 populations were identical (one significant sample per particle). At iteration 2, **14,506 → 0** particles exceeded 100 significant coarse samples and the maximum changed **24,397 → 100**. At iteration 3, **2,066** candidate particles exceeded 100 again, confirming the cap was not sustained. Later counts can differ because the iteration-2 intervention changes refinement state. This verifies scope and engagement, not runtime savings or final-map quality. Raw: `runs/S2-ribosome-transfer/post-cc-maxsig-r1/`.

**Final outcome: quality fail.** Both refinements exited 0 with complete half-maps; wall **2803.133 → 2722.370 s (−2.88%)**, 29 → 27 iterations, finest sampling unchanged at **0.234375°**. Corrected masked crossings **3.8083 / 4.9881 Å** (deltas **+0.02837 / +0.17627 Å**); mean FSC delta **−0.00988**. FSC 0.5 exceeds the 0.10 Å limit. The runner exited 1 on the quality gate, not a refinement error; the missing Ghostscript PDF did not affect maps or FSC metadata. The cap alone can account for a loss of this magnitude on this fixture without angular flags, but this comparison does not qualify S1 alone. A replay of the two-pass log shows the realized angular schedule first diverged at iteration **12** for S2 alone despite the same finest angle, and at **26** in the combined S1/S2 screen. Thus unchanged angular flags are not an unchanged realized schedule. The checker and three passing tests are under `runs/S1-ribosome-transfer/`. No accepted speedup.

## EMPIAR-10028 30k — isolated S1 angular schedule (I45)

Same binary, fixture, mask/reference and MPI layout; only `--maximum_angular_sampling 0.5 --auto_resol_angles` added. No post-CC cap logged. The two-pass schedule diverged at iteration 13: fine sampling **7.5° → 3.75°** there, with **36,864 → 294,912** fine orientations. Finest sampling over the full run was **0.234375° → 0.46875°**. Both refinements exited 0 with complete half-maps. Despite **29 → 27** iterations, wall **2803.133 → 4026.835 s (+43.65%)**. Corrected masked FSC **3.8137 / 4.9924 Å** (Δ **+0.03382 / +0.18057 Å**; mean FSC Δ **−0.01246**). FSC 0.5 failed the 0.10 Å gate; the launcher exited 1 for quality, not refinement failure. Neither isolated shortcut nor the combination qualifies on this fixture. Raw: `runs/S1-ribosome-transfer/angle-0.5-r1/`.

## CUDA kernel triage — G3/L5 trace evidence (I38)

Read-only reanalysis of the sub200, single-process `j4`, pad-1 G3/L5 Nsight Systems traces (`runs/Q5-translation-reuse/{G3,L5}/trace/off/trace.sqlite`). Both L2 runs completed; translation reuse was disabled. Source `0116d71e`; the three measured kernel bodies are unchanged from `opt/int2` (`ac37b9d8`). Durations below are **summed CUDA kernel activity**, not wall time or critical-path savings.

| Kernel | G3 time / share of kernel activity | L5 time / share of kernel activity |
|---|---:|---:|
| Fine diff2 | 8.603 ms / 0.90% | 25.039 ms / 18.45% |
| Tiled backprojection | 3.201 ms / 0.33% | 11.364 ms / 8.37% |
| Tiled wavg | 1.084 ms / 0.11% | 2.383 ms / 1.76% |

Fine diff2 is the first local-search counter target: 166 of 200 L5 launches had 8 blocks × 256 threads and accounted for 20.715 ms of fine diff2 activity. That is fewer blocks than the GPU's 24 SMs, but geometry alone cannot establish the limiting resource. The all-kernel interval union occupied 27.4% of the L5 kernel span (83.7% on G3), so local kernel activity shares should not be interpreted as attainable wall savings. No candidate code or speedup; profile representative L5 launches before choosing a design.

### L5 hardware counters (I38)

Native `opt/int2`, same pad-1 sub200 L5 command (`j4`), six profiled launches per kernel. All fine launches matched `<true,false,256,7>` with 8 × 256 threads (eight blocks of 256); both tiled controls used a 107 × 8 grid with 128 threads/block. Median fine achieved occupancy **16.6%**, DRAM throughput **2.26% of peak**. Median issue-normalized stall ratios: long scoreboard **3.724**, barrier **0.617**, short scoreboard **0.315**. Tiled BP/wavg achieved medians **82.7% / 76.5%** occupancy; they are geometry controls, not equivalent work. This supports investigating latency hiding and identifying the L1TEX dependency, not a bandwidth-saturation diagnosis or a barrier-first patch. Long scoreboard can include texture, global or local memory dependencies; aggregates cannot identify the instruction. A follow-up SASS capture on two matching launches found the hottest long-scoreboard sample location at kernel PC offset `0xb80`, immediately consuming a 3D texture result: **274/587** and **259/548** long-scoreboard samples. The next hottest PC (`0x1350`: **153/587**, **149/548**) is not attributed here. The sample supports targeting projection latency but does not measure a speedup or attribute all stalls. Raw: `fine-sass/sass.csv`. Replay timings are not performance benchmarks. Raw: `runs/I38-local-counters/`.

### I38 packed-texture candidate — parity pass, no established wall gain

`7c036996` reuses the existing packed GPU texture only on the opt-in CUDA FP32 non-CC fine path for 2D data/3D reference. No additional upload; the opt-out kernel matches the original SASS. Native sm_89 edge and seeded-score smoke passed, with zero Compute Sanitizer memcheck errors. Live same-input scores were bitwise equal across **4,224 G3** and **2,304 L5** comparisons. Missing-texture fallback and all six pad-1 L2 timing pairs passed output gates.

Three interleaved unprofiled pairs per regime (sub1000, j4) gave median paired wall changes of **−1.02% G3** and **−0.50% L5**, with mixed signs in both regimes. No repeatable wall gain established; isolated kernel duration and full MPI L3 FSC were not measured. No default change or credited speedup. Raw: `runs/I38-fine-tex2/{REPORT.md,parity.ETs1Ot/,timing.YGeKWc/}`.

## Q5-3 — pageable Fourier readback trace baseline (I43)

Reanalyzed existing `runs/Q5-translation-reuse/{G3,L5}/trace/off/trace.sqlite` (sub200, j4, pad 1). The CUDA D2H size buckets consistent with the `d_Fimg` half-grid shape contained **400 pageable copies per regime** (two per image), **23,712 B** in G3 and **108,896 B** in L5. Each DMA record joined to `cudaMemcpyAsync` by correlation ID, followed by `cudaStreamSynchronize` as the next CUDA API on the same thread. Median host **copy-call plus following wait** was **95.531 µs G3 / 79.500 µs L5**; median DMA duration was **2.976 / 17.217 µs**. The intervals measure different things: the host call can wait for earlier GPU work and worker intervals can overlap. Size and API sequence identify candidate transfers, not instrumented call-site ground truth. Use this as a baseline for the three-mode readback pilot, not as staging or achievable wall savings.

### Q5-3 production readback parity

Native CUDA `dd600ae2`: G3/L5 sub200 masked and unmasked readback bytes matched the original in reused pageable and pinned modes; forced cap fallback was observed at both sites. The CUDA unit passed Compute Sanitizer memcheck (zero errors). The matched-image reconstruction fixture exercised the third production branch: each mode passed **189,042** readback comparisons, including **4,501** reconstruction readbacks, with no fallback on these parity runs. This is a byte-parity diagnostic, not a standard L3 FSC or timing result. Interleaved unprofiled G3/L5 timing queued. Raw: `runs/Q5-fourier-readback/{smoke.qQcFH7,reconstruct.SBUlS3,timing-launch.log}`.

### Q5-3 three-mode L2 timing verdict

Same native Release executable (`dd600ae2`), sub1000, j4, six interleaved timed blocks per regime after warmups; all 36 scored jobs completed. Median **launcher wall** for transient pageable / reused pageable / reused pinned was **11.936 / 11.529 / 11.636 s** on G3 and **8.415 / 8.303 / 8.497 s** on L5. Based on matched blocks rather than a ratio of medians, reused pageable vs transient was **−3.23% G3 / +1.18% L5**; pinned vs reused pageable was **+1.24% G3 / +2.07% L5**, with mixed signs. The G3 reuse signal did not generalize to L5; no evidence that pinning adds a wall gain. No matched copy+wait profiling across modes or standard L3 final-map gate run; no default change or speedup credit. Raw: `runs/Q5-fourier-readback/timing.wxB8Zo/wall.json`.

## Setup experiments (track O, out of scope; information only)
CUDA MPS let 2 follower processes overlap on the GPU (−25 %). 4 followers + MPS reached 137 s with code + S1 + S2, which shows the GPU still has idle capacity at the baseline layout. Not counted.

## Rejected / parked (measured)
| WP | result |
|---|---|
| H3 multi-threaded FFTW | 138.3 s vs 137.0 s: the per-iteration overhead is not FFT-bound |
| K3 projection library | G3 kernel 1.13× (FP32, bit-identical); FP16 storage flipped 1/1000 particles by ~180°; no L3 gain |
| D1 subset warm-start | without catch-up: masked 3.17 Å (fail); with catch-up: pass but 455 s vs 376 s |

## Where the time goes now (code-only run, 234 s)
- E-step particle loops: ≈170 s; global order-2/3 iterations are GPU-bound in coarse diff2.
- Fixed per-iteration overhead: ≈2.4 s × 20 iterations (expectation setup, accuracy estimate, M-step, write).
- Final iteration and startup.
- ncu on K1 (G3, base clock): SM 58.6 %, L1/TEX 44.9 %, L2 22.6 %, DRAM 0.5 % → issue/latency bound.
- Next steps: [[SRC-02-Roadmap|02-Roadmap]].

## Baseline profile (P0, before any change; L2 j4, pad 1)
| regime | E-step s | M-step s | dominant |
|---|---|---|---|
| G2 | 1.67 | 0.57 | host-bound (GPU busy 19 %) |
| G3 | 7.76 | 0.58 | `diff2_coarse` 92 % of kernel time |
| L4 | 2.10 | 0.56 | coarse diff2, BP, wavg; host prep |
| L5 | 3.41 | 0.62 | host prep (prior selection 4 ms per particle), BP, wavg |

GPU kernel shares in L3 before K1/K2: coarse diff2 45 %, BP 25 %, wavg 13 %, memcpy 11 %, fine diff2 6 %.

## Links
[[SRC-00-Index|00-Index]] · [[SRC-02-Roadmap|02-Roadmap]] · [[SRC-04-Backlog|04-Backlog]] · [[SRC-05-Test-Environment|05-Test-Environment]]
