# T1 rank-1 nominal projection reuse — beta-gal L3 qualification

- Source: `wp/T1-accuracy-reuse` at `9ac12356f6b035b5aadbada939f59aef48b57c2e` (clean worktree), on `wp/T1-fixed-profile` `1f9f840f`. Opt-in only: `RELION_T1_ACCURACY_REUSE=1`, MPI rank 1, single-image non-tomographic 2D data and 3D reference. The Fourier shift reads raw F1; SNR/histogram read CTF-weighted F1 when CTF is enabled. No retry/step, RNG, reduction-order, or default-path decision changes.
- Fresh build: `../../builds/T1-accuracy-reuse/build-native.log` ends `BUILD_EXIT=0`; `cubins.txt` identifies six native `sm_89` cubins, and all four run logs carry SHA-256 `dee239c09a6a2cea638a2fc8ec727937983a46363728047771c70f3335864877`. No baseline rebuild or overwrite.
- Same-input checks: both single-iteration jobs exited 0. Each compares fingerprints of every raw/scored nominal and perturbed Fourier grid, ordered SNR and threshold decisions, selected probes, particle/class/final estimates and histograms. The CTF-off job exercised 791 angular + 293 shift probes; the CTF-on job 1,747 angular + 1,044 shift probes. In each job both mode thresholds were reached for all 100 estimator particles. Nominal projections dropped from 1,084 to 100 with no CTF and from 2,791 to 100 with CTF. See `audit.txt`, `audit-no-ctf.log` and `audit-ctf.log`.
- L3: same binary, n3/j4, one Ada GPU without MPS, exact C1/pad1 flags (`Extract/job018/particles.star`, D2, random seed 1). Both runs completed 21 passes including final Nyquist, recorded `EXIT_CODE 0`, and wrote the joined map, both final unfiltered half-maps and final data STAR. The stage analyzer accepted both traces (20 rank-1 accuracy calls each); audit was off. Each timed job held the shared build/benchmark lock and nested the GPU lock.

| Time | Control | Reuse |
|---|---:|---:|
| Rank-1 `accuracy_compute` total | 12.3884 s | 7.4599 s |
| Median accuracy call within this run | 0.6200 s | 0.3555 s |
| Accuracy protocol frontier | 12.3918 s | 7.4633 s |
| Launcher wall | 238.233 s | 236.015 s |

Rank-1 compute fell 39.8% in this pair, with all 20 matched iteration calls shorter. Launcher wall fell 0.93% in the same pair; this is a timing screen, not a repeatable end-to-end speed claim. Start load averages: control `6.36 7.21 6.87`, reuse `7.64 7.81 7.22`.

Same-mask postprocessing produced corrected masked crossings of 3.0097 Å (0.143) and 3.4938 Å (0.5) with reuse. Deltas vs the control were **+0.00063 Å** / **−0.00006 Å**, with mean FSC delta −0.00003 over shells 60–120. Both ±0.10 Å gates and the historical strict check passed. Both variants also passed both gates and strict versus `baseline_pad1`; reuse deltas there were +0.00099 Å / −0.00138 Å, mean FSC delta −0.00017. This is not a bitwise claim about final GPU results.

Raw evidence: `execute.sh`, `control.log`, `reuse.log`, `*.stages.json`, `*/fixed.rank{0,1,2}.tsv`, `*/gpu.csv`, `*/pp/postprocess.star`, `fsc-vs-control.txt`, `fsc-vs-baseline-pad1.txt`. Reproduction notes in `tests/accuracy-reuse.md` in the worktree. No vault changes.
