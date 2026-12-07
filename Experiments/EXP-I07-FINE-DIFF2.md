---
type: "experiment"
id: "EXP-I07-FINE-DIFF2"
title: "Fine scoring replay on disjoint particles isolates hardware texture filtering"
issues: ["[[I07]]"]
kind: "diagnostic"
test_layer: "L2"
fixture_id: "FIX-BG-L2"
policy_id: "POL-GATES"
execution_state: "complete"
quality_verdict: "fine-raw-score-gate-failed"
performance_verdict: "not-scored"
provenance: "measured"
source_shas: ["d654812dfb9a9f43f7960ba05618d850878d5e78"]
harness_shas: []
artifact_paths: ["runs/I07/capture-diff2.sh", "runs/I07/replay_diff2.py", "runs/I07/probe_texture.py", "runs/I07/texture_probe.cu", "runs/I07/verify-diff2-failure.sh", "runs/I07/fine-diff2-v1/build.txt", "runs/I07/fine-diff2-v1/G3/run.log", "runs/I07/fine-diff2-v1/L5/run.log", "runs/I07/fine-diff2-v1/G3/reducer.txt", "runs/I07/fine-diff2-v1/L5/reducer.txt", "runs/I07/fine-diff2-verification/G3.json", "runs/I07/fine-diff2-verification/L5.json", "runs/I07/fine-diff2-verification/texture-comparison.jsonl"]
---

# Fine scoring replay on disjoint G3/L5 particles

On `wp/I07-posterior-capture` (`d654812d`), capture the actual packed projector, prepared complex Fourier image, per-pixel correction, phase ramps, Euler matrices, initial score, and fine candidate indices around the 3D-reference/2D-image CUDA fine scorer. Join the capture to the paired coarse and fine reducer data using the same rank/iteration/half/particle key. Particle IDs 250–257 per fixture are disjoint from the earlier first-eight development sample; this is still the same fixture family, not external transfer. Both subprocesses completed, all reducer gates passed, and seven focused unit tests passed.

| Regime | Calls / candidates | Max raw-score error | Max absolute pmax error | Max posterior L1 | Mask Jaccard | Raw gate ≤0.01 |
|---|---:|---:|---:|---:|---:|---:|
| G3 | 8 / 736 | 0.182129 | 0.004025 | 0.008134 | 1.0 | 0/8 |
| L5 | 8 / 256 | 0.240234 | 0.000617 | 0.001236 | 1.0 | 0/8 |

CPU residuals recompute their own minimum. All CUDA argmax identities and significant sets survived, but the prespecified raw-score gate failed. Adjusting FP32 contraction order or swapping floor/ceil/nearest coordinate snapping did not make the texture path agree. For particle 250, using the **same CPU coordinates, weighting and residual calculation**, but substituting actual `tex3D<float2>` samples from the captured volume, lowered max raw-score error from 0.182129 to 0.000244 in G3 and from 0.240234 to 0.002930 in L5. This isolates hardware texture interpolation as the dominant discrepancy on the two checked calls; it is not an independently calibrated CPU projector or evidence of a RELION scoring bug. No raw-score tolerance was relaxed.

Keep M0 open. Next qualify a faithful or explicitly bounded offline interpolation reference against the exact hardware samples and check near-cutoff cases; independently regenerated candidate grids and coarse scoring remain separate gates. [[I50]] is not unblocked by fine reducer parity or this hybrid diagnostic.
