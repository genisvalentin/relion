---
type: "experiment"
id: "EXP-V1-CODE"
title: "Historical v1 matched-layout accounting"
issues: ["[[Q0]]", "[[Q5]]", "[[H1]]", "[[H2]]", "[[K1]]", "[[K2]]"]
kind: "comparison"
test_layer: "L3"
fixture_id: "FIX-BG-L3"
quality_verdict: "reported-pass"
performance_verdict: "historical-code-only"
provenance: "legacy-incomplete"
source_shas: ["7fcce36385c9ea72f24cb2c102fad37190b2ffa2", "ac37b9d83430d4f4ade8265adea1c06aa3f90c16"]
artifact_paths: ["runs/L3/baseline_pad1", "runs/L3x/C1_code_only"]
---

# Historical v1 matched-layout accounting

Evidence imported from [[SRC-03-Results]]; numbers/verdicts are historical, not rerun. Some exact historical arm or build provenance is not recovered.

**Issues:** [[Q0]] · [[Q5]] · [[H1]] · [[H2]] · [[K1]] · [[K2]]

Recorded source refs are historical labels resolved to current known anchors; this is not a recovered build receipt. One candidate timing in the headline. The schedule row remains separate accounting.



Code speedups below exclude flag changes and setup changes; L0–L3 and M0–M8 are defined in [[05-Test-Environment|05-Test-Environment]].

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
- The S1/S2 gain (234 → 180 s) counts only once the S cards in [[02-Roadmap|02-Roadmap]] are accepted.

- E-step particle loops: ≈170 s; global order-2/3 iterations are GPU-bound in coarse diff2.
- Fixed per-iteration overhead: ≈2.4 s × 20 iterations (expectation setup, accuracy estimate, M-step, write).
- Final iteration and startup.
- ncu on K1 (G3, base clock): SM 58.6 %, L1/TEX 44.9 %, L2 22.6 %, DRAM 0.5 % → issue/latency bound.
- Next steps: [[02-Roadmap|02-Roadmap]].
