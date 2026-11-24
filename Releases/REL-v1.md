---
id: "REL-v1"
type: "release"
tag: "relion-opt-v1"
source_sha: "ac37b9d83430d4f4ade8265adea1c06aa3f90c16"
accounting: "historical-code-only"
---

# relion-opt-v1 — historical internal release

- **Peeled source:** `ac37b9d83430d4f4ade8265adea1c06aa3f90c16`; immutable historical annotated tag, not a moving branch. Scientific/code reference source label `opt/base` at `7fcce36385c9ea72f24cb2c102fad37190b2ffa2`. Historical exact build receipts are incomplete: [[EXP-V1-CODE]]. No new tag in this migration.
- **Code-only headline, reported:** beta-gal L3 n3/j4/no MPS, pinned flags, 601.2/603.4 s control versus one 234.3 s integrated measurement (~2.57×); corrected masked crossings 3.0099/3.4939 Å on v1. Do not sum isolated gains. The tag annotation’s 137 s / 4.39× is a different recipe (flags + MPS + extra ranks; [[EXP-V1-SETUP]]), not code-only accounting.

| Accepted change | Limitation / effect as reported | Evidence |
|---|---|---|
| [[Q0]] | Driver waits around per-allocation events; event recycling. Historical L5 isolated E-step −13% at j8, not integrated n3/j4 attribution. | [[EXP-V1-ISOLATED]] |
| [[Q5]] | Excess waits and copies; 63 → 17 syncs/particle in recorded scope, not a wall estimate. | [[EXP-V1-ISOLATED]] |
| [[H1]] | Serial angle-error setup; deterministic OpenMP path; no separate wall credit. | [[EXP-V1-ISOLATED]] |
| [[H2]] | Allocation-heavy local prior selection; L5 E-step −27% in the measured regime. | [[EXP-V1-ISOLATED]] |
| [[K1]] | Coarse CUDA scoring; isolated G3/L5 kernel and E-step gains do not add to the headline. | [[EXP-V1-ISOLATED]] |
| [[K2]] | Poor backprojection/wavg launch utilization; L5 E-step −13.8%; backprojection 659 → 29 µs and wavg 338 → 7.7 µs per particle in the reported fixture. | [[EXP-V1-ISOLATED]] |

These are the recorded integrated code changes. Schedule experiments mixed into the historical tag annotation are not accepted defaults; [[D1]] being in the tree is not acceptance of subset warm-start as a default. The later [[I14]] / [[I16]] combined qualification is on a descendant candidate, not in v1. [[I40]] bounded cache and [[I27]] accuracy reuse are not v1 claims.
