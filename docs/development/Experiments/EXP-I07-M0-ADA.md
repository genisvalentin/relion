---
type: "experiment"
id: "EXP-I07-M0-ADA"
title: "M0: same-call coarse and fine posterior calibration on Ada"
issues: ["[[I07]]"]
kind: "diagnostic"
test_layer: "L2"
fixture_id: "FIX-BG-L2"
policy_id: "POL-GATES"
execution_state: "complete"
quality_verdict: "M0 pass on pinned sm_89 2D SPA likelihood fixtures"
performance_verdict: "not-scored"
provenance: "measured"
source_shas: ["b17dbefe952913df8bc1c8ca36c85927ee2eedf0", "d654812dfb9a9f43f7960ba05618d850878d5e78"]
harness_shas: []
artifact_paths: ["runs/I07/m0-artifacts.sha256", "runs/I07/m0-ada-qualified.txt", "runs/I07/coarse-scoring-qual", "runs/I07/global-coarse-grid-verified", "runs/I07/local-coarse-grid-verified", "runs/I07/global-orientation-seed-final", "runs/I07/local-orientation-seed-final", "runs/I07/trpv5-it18-fine-250-am/checkpoint.sha256", "runs/I07/trpv5-it18-fine-250-am/scoring.txt", "runs/I07/trpv5-it18-fine-250-am/cutoff.json"]
---

# M0 — same-call posterior calibration on Ada

The CPU harness re-evaluates likelihoods from the prepared Fourier data and priors at the actual CUDA call boundary. It uses its own reproduced scores and minima for the posterior; production scores, weights and decisions are comparison targets. Both precision and candidate identity were checked before interpreting pmax. The branches are diagnostic only; no release or runtime default changed.

| Stage / fixture | Calls | Max raw score error (nats) | Max pmax error | Max posterior L1 | Min Jaccard |
|---|---:|---:|---:|---:|---:|
| Direct K1 coarse, beta-gal G3 | 16 | 0.000977 | 0.0000113 | 0.000140 | 1.0 |
| Direct K1 coarse, beta-gal L5 | 16 | 0.002930 | 0.0001504 | 0.000301 | 1.0 |
| Fine with regenerated grids, beta-gal G3 | 24 | 0.004150 | 0.0000787 | 0.000157 | 1.0 |
| Fine with regenerated grids, beta-gal L5 | 24 | 0.008789 | 0.0009850 | 0.001970 | 1.0 |
| Fine from captured grids, TRPV5 it18 | 8 | 0.008789 | 0.0000433 | 0.000625 | 1.0 |

Every argmax matched. The unchanged limits were raw error ≤0.01, pmax error ≤0.005, posterior L1 ≤0.01 and Jaccard ≥0.999. The four coarse L2 refinements completed and the coarse reducer's captured weight mask replayed exactly. The fine cutoff matched for all eight frozen TRPV5 calls; six had a cutoff log-gap ≤0.02 and the minimum was 0.002930 nats. The G3 near-winner tie (0.010986 nats) is documented in [[EXP-I07-ADA-TEXTURE]]. The retained replay suite passed all 19 unit tests.

**Grid evidence.** The direct coarse score comparison uses the captured FP32 ramps/Eulers so it tests the score calculation separately from candidate geometry. Regenerating the entire K1 candidate grid on the same windows (`112`, `640`) matched the complete index maps, all 589,824 G3 and 804 L5 Euler matrices within 6.56e-7, and the phases within 5.22e-8 rad/pixel. The bundle-precomputed NOPRIOR coarse plan has no left magnification transform (`cuda_ml_optimiser.cu:184–225`); the on-the-fly local coarse plan does. For fine scoring, start with the production coarse significant mask, expand all children, regenerate the original seeded perturbation and independently compute the G3 or L5 grid. L5 derives each local window from the input STAR's previous pose and prior width (`ml_optimiser.cpp:6223–6266`). In all 48 calls the full child inventory matched, 584 Euler matrices matched bitwise in FP32, and translation ramps agreed to 5.96e-8 rad/pixel. The decisive fix was reading reference magnification from the original MRC header and doing the same multiply-then-invert operation as the fine host generator (`acc_helper_functions_impl.h:250–261`); a one-ULP angle-matrix difference from rounded STAR magnification crossed Ada's texture bins and caused 10/24 L5 raw-score failures.

**Decision:** accept [[POL-GATES#M0 — Posterior calibration|M0]] for these pinned single-class Ada likelihood paths and the same-call posterior method. This is not a raw stack-to-pose replica: Fourier preparation and prior values are captured, fine starts from the production coarse mask, the TRPV5 check does not regenerate its grids, and the legacy tutorial approximation is not promoted. No transfer to CC, other hardware, or arbitrary schedules/fixtures is implied. [[I50]] additionally checks the A2 production reducer on its own same-call arrays; [[E0]] is out of scope.
