---
type: "experiment"
id: "EXP-S-BG"
title: "Beta-gal historical flags and opt-in schedule screens"
issues: ["[[I26]]", "[[S1]]", "[[S2]]", "[[S3]]"]
kind: "comparison"
test_layer: "L3"
fixture_id: "FIX-BG-L3"
quality_verdict: "mixed-by-variant-and-policy"
performance_verdict: "schedule-excluded"
provenance: "reported"
source_shas: ["b964494a6c2bf02914a2d2a9944a20f7dc7056b8"]
artifact_paths: ["runs/L3x", "runs/S1S2-repeat.DlkHS6"]
---

# Beta-gal historical flags and opt-in schedule screens

Evidence imported from [[SRC-03-Results]]; numbers/verdicts are historical, not rerun. 

**Issues:** [[I26]] · [[S1]] · [[S2]] · [[S3]]

Multiple cohorts; not one A/B and no common candidate SHA asserted. Retain strict and 0.10 Å outcomes separately.



| code | flags                                                | measured on baseline code                                                                           | resolution                                                 |
| ---- | ---------------------------------------------------- | --------------------------------------------------------------------------------------------------- | ---------------------------------------------------------- |
| S1   | `--maximum_angular_sampling 0.5 --auto_resol_angles` | 601 → 376 s; drops the three 0.23° iterations (63 s each)                                           | 3.0170 / 3.4862 / 0.49976: pass                            |
| S2   | `--maxsig 100`                                       | iteration 2 (broad posteriors after the CC iteration, median 237 significant samples): 16.8 → 5.2 s | pass (combined with S1)                                    |
| S3   | `--auto_local_healpix_order 3`                       | −8 % on top of S1 + S2                                                                              | mean FSC −0.006: rejected as a default                     |
| —    | `--maximum_angular_sampling 1.0`                     | 1.75×                                                                                               | FSC 0.5 +0.04 Å: fails old strict gate; see relaxed screen |
| —    | `--auto_ignore_angles`                               | 2.1×                                                                                                | premature convergence: fail                                |

Recomputed from saved corrected masked FSC curves using the unchanged job020 postprocessing. Reference for this screen: `runs/L3/baseline_pad1` (3.0087 / 3.4951 Å, mean 0.49726); the independent baseline repeat was 3.0103 / 3.4938 Å. Timing is historical, not a new paired measurement. Old strict failures remain visible; none of these rows is a new default or a code-only speedup.

| Archived run (`runs/L3x`) | Wall | FSC 0.143 / 0.5 (Å) | Mean FSC | 0.10 Å crossing gate | Historical strict gate |
|---|---:|---|---:|---|---|
| `C2_code_plus_S1S2` | 179.6 s | 3.0196 / 3.4912 | 0.49978 | Pass | Pass |
| `S1_maxang1` | 344.5 s | 3.0103 / 3.5317 | 0.48202 | Pass | Fail |
| `S2_maxang1_fast` | 287.5 s | 3.0180 / 3.5363 | 0.47889 | Pass | Fail |
| `D1e_S5_sub15v2` | 387.4 s | 3.1686 / 3.7398 | 0.42173 | Fail | Fail |

One same-binary L3 beta-gal MPI pair (`runs/S2-adaptive/{off,on}`, n3/j4, no MPS), changing only the experimental post-CC cap: wall **234.403 → 227.872 s** (−2.79%); iteration-2 expectation **16.473 → 7.761 s** (−52.89%). Both ran 20 iterations. Same-mask corrected FSC 0.143 **3.0093 → 3.0102 Å** and FSC 0.5 **3.4938 → 3.4921 Å**; mean FSC **0.49730 → 0.49762**. The pair passes both the 0.10 Å and historical strict gates. Single paired result; not a promoted default, and not included in the code-only headline. CUDA MPI continuation and explicit `--maxsig -1` / `37` precedence passed on `b964494a`; CPU runtime and cross-dataset quality are unverified (I26).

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
