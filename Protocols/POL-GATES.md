# POL-GATES — adopted historical comparison rules

- **L2 parity:** pad-1 thresholds in `fixtures/thresholds_pad1.json`; reported baseline contract includes poses identical, map FSC 1.0, Δpmax ≤ 4.5e-4 and Δloglik ≤ 0.1. Do not use final-map L3 tolerance to relax arithmetic parity. Scope tolerances to dispatch and regime.
- **L3 matched scientific quality:** identical fixture/postprocessing, two interpolated corrected masked FSC crossings (0.143 and 0.5), each Δ = candidate − reference ≤ +0.10 Å (**one-sided, user rule 2026-11-28:** a crossing at a finer resolution than the reference, Δ < 0, is always a pass; only a coarser crossing is limited to +0.10 Å). Missing/nonfinite crossing or mismatched grid fails. Report both deltas, mean corrected FSC over shells 60–120, and the historical strict verdict (both crossings ≤0.02 Å and mean FSC absolute Δ ≤0.005). A relaxed-only pass is not equivalent or unchanged quality. Verify mask provenance separately: the scorer does not do it.
- **Performance:** warm-up excluded; matched pinned flags/layout for code-only comparisons; ≥3 scored alternating/reversed pairs for a full-refinement performance claim; report paired estimator, spread, host load, exact executable and scope. A single pair is a screen. Reject invalid run conditions independently from scientific verdict. Exclude setup changes from code-only ledger and identify schedule/flag policies separately.

- **Run budget (user direction, 2026-11-25):** three alternating pairs are usually unnecessary. Default for a code change: **two candidate runs** compared with **existing reference runs of the base commit**: the same fixture, build recipe, layout and host-load conditions, recorded in a campaign directory. Re-run the base only if it is stale (different commit, build recipe or host conditions) or if the two candidate runs disagree beyond the known run-to-run spread (≈0.5–1% wall on [[FIX-BG-L3]]). Quality gates are unchanged.
- **HA-50K use (user direction, 2026-11-25):** [[FIX-HA-50K]] (~30 min/run) is too slow for iterative development. Use it only when strictly necessary, with a written justification, e.g. a final transfer/quality check of a candidate already settled on [[FIX-BG-L3]], or a mechanism that beta-gal cannot exercise. Minimise full HA runs, and prefer beta-gal and replay/partial diagnostics.
- **Merge vs. performance claim:** see [[POL-INTEGRATION]]. Full-refinement timing is reported as measured; a credible local win does not need a full-refinement wall win to justify integration.

## Research gates

These are evidence criteria, not executable tests. See [[05-Test-Environment#Available tests]] for recipes.

### M0 — Posterior calibration
[[I07]] owns the per-particle posterior calibration prerequisite. Pose or median agreement alone is insufficient.

### M1 — Partial-shell bounds
For the sampled-pose arm of [[E0]] only, M1 compares deterministic and probabilistic partial-shell bounds; it does not qualify region pruning and requires calibrated [[POL-GATES#M0 — Posterior calibration|M0]] output.

### M2 — Precision and significance margin
[[I50]] owns reduced-precision significance-margin calibration, using calibrated [[POL-GATES#M0 — Posterior calibration|M0]] output. This gate does not block FP32-only work.

### M3 — Reference PCA rank
[[B3]] owns the singular-spectrum and retained-rank check on whitened coarse reference projections (job019 maps, including local direction caps). The proposed screen is r/N ≤ 0.3 at local orders 4–5 for a documented error budget. This gate exists as a planned test criterion, not a passed run.

### M4 — Polar psi-FFT recall
[[B1]] owns the Cartesian-vs-polar coarse significant-set and pose comparison. The proposed initial criterion is recall ≥ 0.999 with a significant set no larger than 1.5× the comparator in global orders 2/3. Planned, not passed.

### M5 — Orientation sharing
[[A6-BIN]] measures sharing in stage-matched backprojection replay supplied by [[I51]], not legacy coarse replay. Effective transforms and destination backprojectors must match; orientation labels alone do not establish sharing.

### M6 — Certified support reuse
[[R1]] rejected the proposed cross-iteration support certificate. Any new support-reuse design still needs a bound on omitted mass over the current iteration's candidate support, including poses introduced by sampling changes.

### M7 — Schedule replay
[[D2]] owns saved-state replay and the prediction of where the proposed triggers would alter the refinement schedule.

### M8 — Metadata-only CTF cutoff
[[E2]] compares work saved against loss of M-step weight on declared fixtures; it is not the partial-shell pruning gate.
