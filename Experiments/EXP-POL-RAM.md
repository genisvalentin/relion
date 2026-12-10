---
type: experiment
id: EXP-POL-RAM
title: Cold reference lifetime cut and measured resume memory
issues: ["[[POL-M05]]"]
kind: comparison
test_layer: CPU stage
fixture_id: FIX-POL-CPU-922371
execution_state: complete
quality_verdict: Exact cold tracks and FCCs and identical resume particle output; production FSC not tested
performance_verdict: Positive peak RSS; no one-off timing claim
provenance: Phase-separated independent process high-water measurements; same FFT planning flags
---

# EXP-POL-RAM — Per-rank local memory

On a masked 256³/pad-2 double build, pin eight reference FFT threads and `--j 8`, empty resume with actual motion fitting. Use independence of the Python parents for `RUSAGE_CHILDREN.ru_maxrss`; do not read its cumulative maximum across A/B subprocesses in one parent as the candidate's peak. The gate demands 128 MiB reduction (one input volume), with exact tracks and three FCC payloads. RED (old-vs-old) failed on RSS only.

- A `dae44126c96794b4804e2042cd8ec57b132d836c`, `runs/reference-final-cold/logs/B.json`; B `fa76a8dfcb8ce79c18251b373b7335edabc5bec9`, `runs/ram-reference/logs/B.json`. Paths relative to [[FIX-POL-CPU-922371]]. `build-ram-reference.sh` built both motion and both CTF targets. `bin/{tiff,ram}/{source.sha,executables.sha256}` pins the actual tested binaries. `ram_reference_gate.py` produced `runs/ram-reference/gate.log`.
- Peak **3509.36→3253.51 MiB (255.85 MiB saved)**. In-place masking avoids a temporary; the mask and first real-space half-map are dead by the second transform. The two missing ordinary input arrays explain the measured savings (256 MiB, not padded-grid volumes). The projector contents are computed at the same precision/padding. A two-rank/j4 cold smoke (`runs/ram-reference/mpi-cold`) produced the same tracks and FCC bytes. No wall-time conclusion from single-run samples.
- Separate recombination-only resume: independent stock (`afdd81670886e26362bd9d6d006f3e06ab481765`, `runs/stock-resume/logs/red.json`) and speed candidate (`62a3f77c2e00a931c73854b2519dfd856268c1cc`, `runs/integrated/logs/B.json`) peak **3.427→0.675 GiB**, at matching one rank/j8, crops, geometry, pixel/B-factor/STAR parity. Production programs exited 0; the stock harness's skip assertion intentionally failed. The latest RAM build confirmed the skip and exact resume outputs (`runs/ram-reference/crop-resume`). This is the prior exact skip, not additional savings from the cold buffer patch.

The cold cut scales as two unpadded real volumes for a masked FFT peak, one without a mask. Estimate from actual MRC dimensions and internal RFLOAT size, then measure the maximum of the whole job; if a different phase peaks the gain can be smaller or zero. No confirmation that the production 34.2 GB/rank moves below the node limit yet.
