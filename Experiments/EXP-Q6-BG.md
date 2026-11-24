---
type: "experiment"
id: "EXP-Q6-BG"
title: "Bounded CTF cache paired beta-gal qualification"
issues: ["[[I40]]", "[[I47]]"]
kind: "comparison"
test_layer: "L3"
fixture_id: "FIX-BG-L3"
quality_verdict: "reported-pass"
performance_verdict: "opt-in-gain"
provenance: "reported"
paired_n: 3
wall_delta_pct: -3.16
max_abs_fsc_0143_delta_a: 0.00187
max_abs_fsc_05_delta_a: 0.00084
source_shas: ["dd645d207bd51e68df01c51056689026f5703efe"]
artifact_paths: ["runs/Q6-ctf-cache/qualification.kO3T42"]
---

# Bounded CTF cache paired beta-gal qualification

Evidence imported from [[SRC-03-Results]]; numbers/verdicts are historical, not rerun. 

**Issues:** [[I40]] · [[I47]]

Built source as recorded in `source-revision.txt`: `dd645d207bd51e68df01c51056689026f5703efe`. Both arms use the same MPI digest recorded in `executables.sha256`. `390fb6c6` is a later qualification branch head, not the built SHA. Warm pair is unscored.



Same native sm_89 binary, opt-in bounded exact-key cache (implementation `dd645d20`), pinned beta-gal MPI. Both-follower diagnostic verified **152 cache-hit payloads byte-for-byte** against fresh calculation. All **200** no-CTF smoke calls bypassed the cache; the byte-parity audit forced recomputation when both switches were set. Padded bypass verified on host only.

One unscored warm pair completed with all four half-maps. Wall **234.5 → 227.0 s (−3.2%)**; summed expectation **190.7 → 184.2 s**. Cache-on vs same-binary off: corrected masked FSC Δ **+0.00017 / −0.00012 Å**; both 0.10 Å limits and strict gate passed, also versus pinned baseline. Warm-up is excluded from the scored verdict below. Raw: `runs/Q6-ctf-cache/qualification.kO3T42/`.

**Scored L3 verdict:** Three alternating same-binary pairs, cache-off **234.3 / 234.0 / 234.7 s**, cache-on **226.9 / 227.4 / 227.2 s**. Median paired wall reduction **3.16%**, range **2.82–3.20%**; median paired reduction in summed expectation time **3.35%**. All six native CUDA refinements completed the pinned schedule with both half-maps. All paired and pinned-reference comparisons passed both **0.10 Å** corrected masked FSC limits and the strict check. Maximum absolute paired crossing deltas **0.00187 Å (0.143)** and **0.00084 Å (0.5)**. This establishes a code-only opt-in gain on beta-gal, not a default change or cross-dataset result. Raw: `qualification.kO3T42/{l3-timing.txt,L3-pair*-fsc*.txt}`.
