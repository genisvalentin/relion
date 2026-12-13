---
type: "experiment"
id: "EXP-V1-ISOLATED"
title: "Historical isolated changes by CUDA regime"
issues: ["[[Q0]]", "[[Q5]]", "[[H1]]", "[[H2]]", "[[K1]]", "[[K2]]"]
kind: "comparison"
test_layer: "L2"
fixture_id: "FIX-BG-L2"
quality_verdict: "reported-pass"
performance_verdict: "stage-only"
provenance: "legacy-incomplete"
---

# Historical isolated changes by CUDA regime

Evidence imported from [[SRC-03-Results]]; numbers/verdicts are historical, not rerun. Some exact historical arm or build provenance is not recovered.

**Issues:** [[Q0]] · [[Q5]] · [[H1]] · [[H2]] · [[K1]] · [[K2]]

| WP | change | stage / kernel effect | E-step effect | correctness |
|---|---|---|---|---|
| Q0 | CUDA event pool | allocator lock waits removed | L5: 3.19 → 2.90 s (j4), 2.75 → 2.39 s (j8) | identical |
| Q5 | 25 same-stream syncs removed, 8 cross-stream pairs → events, scalars kept on the device, dead D2H removed | syncs 63 → 17 per particle, D2H 24 → 19 | L4 −5.0 %, L5 −1.3 %, G3 −1.3 % (j8) | identical poses |
| H1 | parallel `calculateExpectedAngularErrors` | per-iteration overhead | small | deterministic (thread-private RNG replica) |
| K2 | `backproject3D` / `wavg`: one block per orientation → pixel tiles | BP 659 → 29 µs, wavg 338 → 7.7 µs per particle (L5); 12.6–44× | L5 −13.8 %, L4 −9.5 % | map FSC ≥ 0.9999999939 |
| K1 | coarse diff2: per-particle translated images, 3×7 register tiles, 48-orientation blocks, pipelined float2 texture | G3 5.85 → 3.65 ms; L5 0.88 → 0.10 ms per particle | G3 −33 %, L5 −12 %, L4 −8 % | max relative diff2 deviation 1e-6; identical poses |
| H2 | local-search prior selection: cached direction / symmetry-mate vectors, no per-direction allocations | prep: 4 ms → ≈0 per particle (order 5) | L5 −27 % | identical poses and significant-sample counts |

Each change can be switched back to the original at run time: `RELION_D2C_IMPL=0`, `RELION_BP_IMPL=orig`, `RELION_WAVG_IMPL=orig`, `RELION_H2_OFF=1`, `RELION_ACC_SERIAL=1`.
