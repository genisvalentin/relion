---
type: "experiment"
id: "EXP-H7-COPYPAD"
title: "Local loop on opt/int9: H2D copy bytes are on the critical path (+1 MB per particle = +3.15 s local, 88% of the DMA time), copy count is not (+21 small copies = +0.54 s); copies take 36% of the GPU-busy timeline"
issues: ["[[H7]]"]
kind: "profile"
test_layer: "L3"
fixture_id: "FIX-BG-L3"
policy_id: "POL-GATES"
execution_state: "complete"
quality_verdict: "not-scored"
performance_verdict: "not-scored"
provenance: "measured"
source_shas: ["b797c800b57f5596a3931afa07b0e19168a2a9dc", "4c5b31a9fe6ada1e8f84965efcf0d8e939522414"]
harness_shas: []
artifact_paths: ["runs/H12/union_share.py", "runs/H12/census.sh", "runs/H12/census200.out", "runs/H12/census1g.out", "runs/H12/chain9.sh", "runs/H12/pad.out"]
---

# Local loop on opt/int9: copy bytes are on the critical path

**Issue:** [[H7]]. Diagnostic only. Build `builds/H12` = `opt/int9` + `RELION_H12_COPYPAD_KB/_N` (N pageable H2D copies of K KB on the worker stream at the coarse, fine and weighted-sum upload points of every local-search particle).

## GPU-busy timeline of follower 1 (`union_share.py`, nsys -t cuda, `census1g.out`)

Each instant of the kernel+copy union is split equally among the activities running at that instant.

| Window | Union / loop | H2D copies | D2H copies | BP8 | coarse diff2 | fine diff2 | wavg |
|---|---|---|---|---|---|---|---|
| local it11-20 (one follower at a time) | 85.6% (574 of 671 us per particle) | 26.0% (33 per particle, 260 us) | 10.0% (11, 108 us) | 15.7% | 13.1% | 10.1% | 3.0% |
| global it3-10 (both followers, time-sliced) | 41.6% per follower | 25.0% | 9.9% | 5.1% | (A2 GEMM path) | 7.3% | 1.2% |
| it2 (broad posterior) | 79.2% | 5.2% | 0.7% | 44.5% | — | 29.4% | 12.6% |

## Copy pad on the local loop (same session, `pad.out`)

| Arm | Wall (s) | Local it11-20 (s) |
|---|---|---|
| base-1 / base-2 | 79.5 / 79.0 | 30.96 / 30.79 |
| pad1m (3 x 340 KB per local particle) | 82.9 / 82.5 | 34.07 / 33.98 |
| pad21 (21 x 1 KB per local particle) | 79.9 / 79.8 | 31.49 / 31.35 |

- **+1 MB of H2D per particle costs +3.15 s of local time** (45,010 local particle-iterations: +70 us per particle, about 88% of the DMA time of 1 MB at PCIe 4.0 x8).
- **+21 small copies per particle cost +0.54 s** (0.57 us each).
- **Today's local particle uploads ≈ 1.1-1.5 MB** (current size 148-202 px of 256): raw image 262 KB, then the host rebuilds and re-uploads per pass the windowed image times pixel correction and the CTF²·Minvsigma2 filter (coarse ≈ 95 KB, fine ≈ 250 KB) and, for the weighted sums, masked + unmasked image, CTF and Minvsigma2 (≈ 500 KB at 202 px). The image was transformed on the GPU and downloaded before.

## Conclusion

The bytes, not the number of copies, make the copy engine a critical resource of the local loop. Next: [[H7]]-S10, build the per-pass arrays on the device from the GPU's own transform, one CTF upload per particle and a Minvsigma2 cache per optics group and image size.
