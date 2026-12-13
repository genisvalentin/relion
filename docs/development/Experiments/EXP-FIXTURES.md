---
type: "experiment"
id: "EXP-FIXTURES"
title: "Recorded baseline acquisition and transfer-fixture selection"
issues: ["[[I34]]", "[[I32]]", "[[I26]]"]
kind: "diagnostic"
test_layer: "L3"
fixture_id: null
quality_verdict: "not-applicable"
performance_verdict: "not-scored"
provenance: "reported"
artifact_paths: ["runs/EMPIAR-10028", "runs/EMPIAR-10097"]
---

# Recorded baseline acquisition and transfer-fixture selection

Evidence imported from [[SRC-03-Results]]; numbers/verdicts are historical, not rerun. 

**Issues:** [[I34]] · [[I32]] · [[I26]]

Fixture acceptance is separate from feature engagement and matched scientific qualification.



EMPIAR-10256 C1 subset (4,821 deposited particles, same fixed mask/reference strategy; native n3/j4 CUDA, S2 disabled). First baseline completed in **260.701 s** with both half-maps. Corrected masked FSC crossings **7.0114 / 9.1317 Å**, mean FSC shells 60–120 **−0.00184**. The finest logged angular sampling was **1.875°**: the run cannot distinguish 0.5° and 1.0° angular limits, so it is not a transfer-quality benchmark. The 15 Å-start repeat reached 0.9375° and yielded 6.5670 / 8.4610 Å; reconstruction at deposited poses yielded 4.0019 / 7.3780 Å. User retired this fixture; no schedule variants were run. Raw: `runs/EMPIAR-10256/`.

Native CUDA MPI (`n3/j4`, no MPS, pad 1, 60 Å low-pass start, no S1/S2 shortcuts). Selective HTTP ranges supplied exactly 10,000 images from 105 stacks (5,184,000,000 payload bytes); RELION seeded the split (5,087/4,913). Exit 0 in **1,231.015 s** over 29 iterations; both final half-maps verified. Corrected masked FSC crossings were **4.4694 Å at 0.143 / 7.1844 Å at 0.5**. Finest logged sampling was **0.234375°**, so the angular limits could matter, but the subset missed the near-3 Å target. Raw: `runs/EMPIAR-10028/baseline-10k-r1/`. Neither new subset qualifies; refinement-flag testing paused at user direction.

Single-gold-standard CUDA MPI baseline (`n3/j4`, no MPS, pad 1, fresh 30 Å start, no S1/S2 shortcuts) on exactly 10,000 particles obtained by HTTP range (2,621,440,000 image bytes). Deposited split 5,016/4,984 retained. Exit 0 after 18 iterations in **375.662 s**, both final half-maps verified. Corrected masked FSC crossings **6.5413 Å at 0.143 / 8.2421 Å at 0.5**; finest logged angular sampling **1.875°**. This is a completed subset baseline, not a near-3 Å transfer fixture and not an angular-limit test. Raw: `runs/EMPIAR-10097/baseline-10k-r1/`.

Each subset retains the manifest-verified original 10,000 and adds 20,000 unique images via selective HTTP ranges (new payload: 10,368,000,000 bytes and 5,242,880,000 bytes respectively). These are fresh native CUDA MPI `n3/j4` refinements, using the matching 10k reference, mask and settings, not continuations or S1/S2 variants. Both exited 0 and produced both final half-maps.

| Dataset | Wall (s) | Iterations | Corrected masked FSC 0.143 / 0.5 (Å) | Finest logged sampling |
|---|---:|---:|---|---:|
| EMPIAR-10028 | 2803.133 | 29 | 3.7799 / 4.8118 | 0.234375° |
| EMPIAR-10097 | 1395.064 | 17 | 4.8040 / 7.0129 | 0.9375° |

EMPIAR-10028 is the stronger candidate, and it samples finely enough to exercise both angular limits, but neither baseline reaches the near-3 Å target. Refinement-flag testing remains paused. Raw: `runs/EMPIAR-10028/baseline-30k-r1/` and `runs/EMPIAR-10097/baseline-30k-r1/`.

Native CUDA MPI (`n3/j4`, no MPS, pad 1, unchanged 30 Å start/reference/mask from HA-30k; no experimental schedule switches). Exactly 50,000 distinct source images, including all prior 30,000 and 20,000 new ones (5,242,880,000 image bytes), deposited half-sets **25,061 / 24,939** preserved. Exit 0, **2,422.217 s**, 17 iterations; both half-maps verified. Corrected masked FSC **4.7588 Å (0.143) / 6.2227 Å (0.5)**; mean FSC shells 60–120 **0.06034**. Finest logged sampling **0.9375°**. This accepted baseline is the matched quality reference for future HA candidates; verify schedule engagement rather than assuming both angular caps will matter. Raw: `runs/EMPIAR-10097/baseline-50k-r1/`.

*Storage note (2026-11-24):* raw runs and datasets of the retired EMPIAR-10256 and EMPIAR-13510 attempts were deleted in the testbed cleanup ([[05-Test-Environment#Storage and retention (cleanup 2026-11-24)]]). The numbers above remain the recorded evidence.
