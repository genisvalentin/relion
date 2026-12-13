---
type: "experiment"
id: "EXP-I38"
title: "Fine scoring trace attribution and packed texture screen"
issues: ["[[I38]]"]
kind: "comparison"
test_layer: "L2"
fixture_id: "FIX-BG-L2"
quality_verdict: "reported-pass"
performance_verdict: "no-established-gain"
provenance: "reported"
source_shas: ["ac37b9d83430d4f4ade8265adea1c06aa3f90c16", "7c0369960fa0b86c2eda5f9c53649c006decb072"]
artifact_paths: ["runs/I38-local-counters", "runs/I38-fine-tex2"]
---

# Fine scoring trace attribution and packed texture screen

Evidence imported from [[SRC-03-Results]]; numbers/verdicts are historical, not rerun. 

**Issues:** [[I38]]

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
