---
tags: [relion, finding]
code: F11
status: PARKED
wp: [D2]
---
# F11 — Per-particle adaptive budget and certified support reuse (R0/R1/R2)

## Summary
Particles whose posteriors no longer change still pay for a full search every iteration. Three mechanisms were proposed: R0, a per-particle quality state; R1, certified support reuse (re-score only a stored per-particle support and accept if a drift bound proves the excluded mass ≤ δ); R2, excluding chronically unstable particles from the convergence statistic. R1 is unsound as specified and is parked behind M6, with a no-go expected; R0 is dropped unless R1 is built; R2 moves into D2 ([[SRC-F05-Schedule-and-Convergence|F05-Schedule-and-Convergence]]) as the fallback statistic.

## Evidence
Code at afdd816:
- Search width comes from dataset-wide `sigma2_rot/tilt/psi` (`healpix_sampling.cpp:695`, called at `ml_optimiser.cpp:5983, 6030`).
- Per-particle pmax, drift and norm signals are computed in `monitorHiddenVariableChanges()` (`9177`), averaged into scalars (`9263-9272`; accumulators `9251-9255`) and discarded.

Why R1 fails as specified:
1. **Cannot certify by construction.** With S_i = the adaptive_fraction support, the excluded set carries ≈(1 − adaptive_fraction)·Z ≈ 1e-3·Z, equal to δ_reuse; charging every excluded sample at the best excluded diff2 makes the bound exceed δ even with zero drift.
2. **Grid changes every iteration.** The orientation grid is randomly perturbed each iteration (`--perturb 0.5` default, `ml_optimiser.cpp:735, 4014`; `healpix_sampling.cpp:167-174, 1910-1930`), translations too (`healpix_sampling.cpp:1810-1827`); images are pre-shifted by the rounded previous offset (`ml_optimiser.cpp:6105, 6267`) and local windows re-centre on the current angles (`5994-6013`). The "excluded set" therefore contains poses never evaluated.
3. **Missing drift terms.** Norm correction rescales X every iteration (`6245-6260`); scale correction enters the effective CTF (`acc_ml_optimiser_impl.h:1244-1268`, `acc_helper_functions_impl.h:191-195`), so |CTF_eff| ≤ scale_correction, not 1; trilinear interpolation needs the per-shell max over the widened band [k−1, k+1].
4. **σ² and size changes.** Scaling the whole d_excl by r_min loses (1 − r_min)·N nats, because d_excl is mostly noise floor (≈100 nats for a 2 % σ² rise in one shell at N = 5000). A growing coarse size adds ≈N_new nats to d_S and fails the certificate.
5. **√N wall.** Even after all fixes, certification needs 2√(N·D) ≲ Δ_store − ln(Π/δ); with N ≈ 5×10³–2×10⁴ the worst-case reference + norm drift D must stay below ≈0.05–0.5 nats, i.e. only in quasi-static late iterations (model).

Not admissible (they break the EM framework): per-particle sigma narrowing (counts the particle's own history as a second prior), a top-K throttle and a pose freeze (both feed the M-step stale posteriors).

## Proposed change / implementation
Only if M6 is a go:
1. A run-level "perturbation epoch": re-randomise the grid only at iterations that force a full search anyway (grid step-downs); A/B its effect on resolution.
2. A deeper stored support S_i = {z : d(z) ≤ d_min + Δ_store}, Δ_store ≥ ln(Π/δ) + drift budget, in absolute poses, plus a 32–64-bin tail histogram (prior mass, lower diff2 edge); gathered over MPI so it survives dynamic rank assignment.
3. A per-half-set model-history ring per band: max|ΔV| over the widened band, σ², scale, average norm.
4. Certificate on d = ½‖X‖²_w + ρ(z): scale only ρ per band, bound sign changes via |ρ_b| ≤ a_b·B_b + ½B_b², include norm and scale drift.
5. Two-phase scheduling: certify, otherwise a full search in the same iteration. Forced full search on any grid step-down, offset-range change, rounded-offset change, window move admitting new orientations, current/coarse size change, class-count change, or k_lim change ([[SRC-F06-CTF-Envelope-Cutoff|F06-CTF-Envelope-Cutoff]]).
R0 (cohort-normalised composite score) may only decide which particles attempt R1 and in what order. Without R1, previous poses serve only as seeds inside [[SRC-F20-Branch-and-Bound|F20-Branch-and-Bound]].

## Expected impact
Model estimates: as specified 0 (never certifies; unsound under perturbation). Fixed version 0–5 % overall, concentrated in the last 1–3 iterations; with a quasi-static reference it could save 30–60 % of those iterations' coarse and fine work. After H2 and K1 the late local iterations take ≈7 s each in the 137 s benchmark, which bounds the absolute gain.

## Gate / tests
- **M6:** pairs of consecutive iterations at constant HEALPix order (≥3 pairs at L4/L5, 1–2 at G3), on a fixed and on a perturbed grid. Report pass rate per regime, saved fraction Σ(1 − |S_i|/N_s), the breakdown of D_t (reference, norm, scale, σ²), and |S_i| vs Δ_store. **Go:** ≥30 % pass rate at L4/L5 with ≥20 % saved work (fixed grid).
- If built: L2 discarded-mass audit against a flag-off run on identical inputs (true excluded mass ≤ bound for 100 % of accepted particles; report max and 99.9th percentile), pose agreement, significant-set Jaccard; L3 with the epoch flag on in both arms plus one default-perturbation baseline.

## Links
[[SRC-02-Roadmap|02-Roadmap]] · [[SRC-03-Results|03-Results]] · [[SRC-F05-Schedule-and-Convergence|F05-Schedule-and-Convergence]] · [[SRC-F20-Branch-and-Bound|F20-Branch-and-Bound]] · [[SRC-F06-CTF-Envelope-Cutoff|F06-CTF-Envelope-Cutoff]] · [[SRC-F24-TensorCore-GEMM-Batching|F24-TensorCore-GEMM-Batching]]
