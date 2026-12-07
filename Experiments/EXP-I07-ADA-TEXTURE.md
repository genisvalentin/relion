---
type: "experiment"
id: "EXP-I07-ADA-TEXTURE"
title: "Packed Ada texture coefficients and software-only fine-score parity"
issues: ["[[I07]]"]
kind: "diagnostic"
test_layer: "L2"
fixture_id: "FIX-BG-L2"
policy_id: "POL-GATES"
execution_state: "complete"
quality_verdict: "sm89-captured-fine-input-gate-pass"
performance_verdict: "not-scored"
provenance: "measured"
source_shas: ["d654812dfb9a9f43f7960ba05618d850878d5e78"]
harness_shas: []
artifact_paths: ["runs/I07/verify-ada-replay.sh", "runs/I07/audit-fine-inventory.py", "runs/I07/texture_basis.py", "runs/I07/fine-diff2-ada-700/build.txt", "runs/I07/ada-replay-qual/hardware.txt", "runs/I07/ada-replay-qual/basis.json", "runs/I07/ada-replay-qual/tests.txt", "runs/I07/ada-replay-qual/G3-250.txt", "runs/I07/ada-replay-qual/L5-250.txt", "runs/I07/ada-replay-qual/G3-700.txt", "runs/I07/ada-replay-qual/L5-700.txt", "runs/I07/ada-replay-qual/inventory-250.jsonl", "runs/I07/ada-replay-qual/inventory-700.jsonl", "runs/I07/screen-cutoff.sh", "runs/I07/summarize-cutoff.py", "runs/I07/cutoff-screen-v1/cutoff.json", "runs/I07/fine-diff2-ada-480/G3/scoring.txt", "runs/I07/fine-diff2-ada-480/L5/scoring.txt", "runs/I07/cutoff-screen-L4/cutoff.json", "runs/I07/replay_translations.py", "runs/I07/verify-translation-replay.py", "runs/I07/translation-replay-qual/summary.json"]
---

# Software-only fine-score replay on Ada

[[EXP-I07-FINE-DIFF2]] isolated texture filtering as the main source of the software scorer's disagreement. An independent packed `float2` probe recovered weights from eight one-hot texels rather than fitting residuals to any particle scores. On the tested RTX 2000 Ada (`sm_89`, driver `595.99.02`), clipping to the sampleable texel range **before** quantization, then splitting integer weight in Z–X–Y order, reproduced all **245,832 coefficients** at **30,729 held-out points** (30,000 random coordinates and 729 clamp/tie/carry combinations), with zero mismatches. This is an empirical model of the tested CUDA path, not a hardware-independent guarantee. The CPU scorer does not query CUDA textures or substitute production scores or minima.

All 10 focused unit tests passed. The unchanged absolute fine-score gate (≤0.01) passed for the earlier 250–257 block and a disjoint 700–707 block. The sorted captured candidate inventory was exactly the complete expansion of the same-call production coarse mask in each of the 32 calls. That inventory check takes the coarse mask as given; it does not generate the grid or the parent mask independently.

| Fixture / first particle | Calls / candidates | Max raw-score error | Max absolute pmax error | Max posterior L1 | Mask Jaccard | Smallest cutoff log-gap |
|---|---:|---:|---:|---:|---:|---:|
| G3 / 250 | 8 / 736 | 0.004150 | 0.000074 | 0.000148 | 1.0 | 1.077 |
| G3 / 700 | 8 / 608 | 0.003174 | 0.000039 | 0.000078 | 1.0 | 3.107 |
| L5 / 250 | 8 / 256 | 0.007813 | 0.000454 | 0.000908 | 1.0 | 1.376 |
| L5 / 700 | 8 / 288 | 0.008789 | 0.000784 | 0.001568 | 1.0 | 3.565 |

All argmax identities matched. The cutoff log-gap is `log(min retained weight / max positive rejected weight)` for calls with positive rejected weight. The sample leaves a wide margin, so it does not validate near-cutoff behavior. This clears the captured-input fine scoring step only: near-cutoff cases, an independent coarse scorer, and candidate-grid generation still gate M0. [[I50]] remains blocked.

## Cutoff and argmax screen

`runs/I07/screen-cutoff.sh` collected eight fixed disjoint blocks with reducer-only capture on the same binary. All 16 runs completed and `runs/I07/cutoff-screen-v1/cutoff.json` accounts for 64 calls per fixture. None of the 128 had a cutoff log-gap ≤0.02 (twice the absolute score limit): the closest were G3 particle 920 (0.156250) and L5 particle 321 (2.377930). The screen did find a near-tie for the winner: G3 particle 484 (top-two log-gap 0.010864). This is a distinct test from measuring the retention cutoff.

Recapture the 480–487 block using `bash capture-diff2.sh "$PWD/fine-diff2-ada-480" 480 ada` from `runs/I07`. Both fixtures passed all 16 software-only score and posterior checks (worst raw-score error G3 0.003296, L5 0.008789; every Jaccard 1.0). In the recapture the G3 particle 484 weights were not bitwise identical to the reducer-only run, but its top-two log-gap was still 0.010986. The independently computed score matched the **recaptured** argmax, with maximum raw-score error 0.003296, posterior L1 error 0.000061 and Jaccard 1.0. Reports: `runs/I07/fine-diff2-ada-480/{G3,L5}/scoring.txt`. A broader posterior is needed to exercise the cutoff; this result does not change the M0 verdict.

The broader beta-gal local search L4 (`--healpix_order 4 --sigma_ang 2.5 --ini_high 7`) completed all eight reducer-only runs. Across 64 additional calls, the closest cutoff log-gap was **0.622559** (particle 402, half 2); none met ≤0.02. Together G3, L4 and L5 screened 192 calls and found no near-cutoff case at the production fraction.

## Regenerated fine translation grid

Rebuilt the ordered non-helical 2D translation ramps from each run's sampling, optimiser and optics STAR, including the saved perturbation and the 2D parent-disk tolerance (`healpix_sampling.cpp:399–440,1931–2037`). The production ramp arrays were used only as a verification target. The 84 ordered ramps per call matched to **5.96×10⁻⁸ rad/pixel** absolute error over the 48 retained G3/L5 captures. Using regenerated ramps in the CPU residuals, all 48 calls still passed the unchanged scoring and posterior gates: maximum absolute raw-score error 0.008789, maximum pmax error 0.000985, every argmax identical and mask Jaccard 1.0. All 13 focused tests passed. This is translation-grid parity on one optics group and oversampling order; it does not regenerate orientations, coarse candidate decisions, or prepared images.
