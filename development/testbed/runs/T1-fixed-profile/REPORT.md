# T1 fixed-stage profile — beta-gal L3, no MPS

- Branch `wp/T1-fixed-profile`, diagnostics `1f9f840fbf9a9ab2dc1d264f660f91ee84b77d43` on `ac37b9d8`; no algorithm/default or vault changes.
- Built native `sm_89` with CUDA 13.2.86 and Benchmarking flags. Build log: `../../builds/T1-fixed-profile/build-native.log` (`BUILD_EXIT=0`); `cubins.txt` confirms native device code. The first configure used a stale /usr/local nvcc path; the successful retry used `/opt/cuda/current/bin/nvcc`.
- Exact C1 refinement flags confirmed against the two saved optimizer STAR headers after removing `--o`; one Ada GPU, 3 MPI ranks, 4 threads/rank, private nonexistent MPS pipe. `L3.log`: `EXIT_CODE 0`, converged after 21 passes including final Nyquist, launcher wall 236.750 s. All final and unfiltered maps present. One profiled run: stage attribution, not an A/B speed claim. Start load average `7.72 8.40 6.69`; the preceding CPU job released the shared lock first.
- Trace validation: 29 contiguous stages per rank per iteration, 798 particle jobs in total, plus expected accuracy and reconstruction/FFT records. All ranks reported `494efdd966db` / `time:[4026531834]` and all 189 checked MPI barrier groups were causal (minimum latest-entry to earliest-exit margin 221 ns). The trace window is 232.287 s; 4.463 s of launcher wall is outside it (launch, initialization, wrap-up, trace I/O, etc.).
- Same-mask FSC passes both gates against C1 (0.143/0.5 deltas −0.00005/−0.00007 Å) and against `baseline_pad1` (+0.00119/−0.00125 Å). Candidate masked crossings are 3.0099 and 3.4939 Å; mean FSC shells 60–120 is 0.49706. No bitwise claim.

## Additive stage budget

Each stage gets the advance to its latest rank end from the previous frontier. This partitions elapsed time once; it does not assert a fine-grained dependency graph or turn per-rank waiting into additive wall cost. The entry-barrier category can include iteration handoff. Temporary writes include input packing and an internal barrier on the final pass.

| Stage group | Seconds | Share of iteration window |
|---|---:|---:|
| Particle dispatch / follower work envelope | 186.295 | 80.20% |
| M-step reconstruction phase | 14.544 | 6.26% |
| Accuracy protocol | 12.204 | 5.25% |
| Setup: iteration, references, sampling, device | 7.934 | 3.42% |
| Ordinary output writes | 3.827 | 1.65% |
| Temporary reconstruction-input writes | 0.276 | 0.12% |
| Symmetrize weighted reconstructions | 2.146 | 0.92% |
| Post-M-step processing | 2.139 | 0.92% |
| Half-set FSC and joins | 1.657 | 0.71% |
| Explicit MPI barrier frontier advancement | 0.402 | 0.17% |
| Model/parameter exchange, combine, device drain, tail | 0.864 | 0.37% |
| **Total** | **232.287** | **100%** |

## Nested measured detail (not additive)

| Scope | Cross-rank union (s) |
|---|---:|
| `particle_work` | 186.2822 |
| `accuracy_compute` | 12.2002 |
| `particle_job_wait` | 0.4075 |
| `particle_receive_payload` | 0.0105 |
| `particle_send_result` | 0.0213 |
| `backproject_reconstruct` | 14.1106 |
| `window_inverse_fft` | 4.5958 |
| `unfiltered_map_write` | 0.1030 |

Only `window_inverse_fft` directly measures the inverse transform call, excluding FFTW plan setup/allocation, map windowing, and gridding correction. Two simultaneous ranks count once. The 4.596 s union is 1.94% of launcher wall, an opportunity bound on eliminating that call in this run, not a speedup estimate. The traced particle MPI calls report wait and host buffers as well as transport and can overlap particle work on the other rank.

## Recommendation

For the next **fixed-stage** experiment, target the rank-1 serial angular/shift accuracy estimator, not standalone GPU FFT or barrier removal. It contributed 12.200 s of the 12.204 s protocol, versus 4.596 s for the direct inverse FFT. First profile projection vs CTF application vs the shell/SNR loop in `MlOptimiser::calculateExpectedAngularErrors` (`src/ml_optimiser.cpp:9313`, probe loop `:9488–9657`). An isolated exact candidate is to reuse the unchanged nominal `F1` projection across probes **within this call**: keep the raw grid for the shift and the CTF-weighted reference for the SNR, preserving operation and reduction order. Check same-input per-particle decisions and the same L3 FSC gate before timing repeats. Particle work remains the larger overall opportunity; a full GPU reconstruction rewrite is not justified by the FFT number alone.

Artifacts: `L3.log`, `L3/fixed.rank{0,1,2}.tsv`, `L3/gpu.csv`, `stages.json`, `fsc-vs-C1.txt`, `fsc-vs-baseline-pad1.txt`, `execute.sh`. The committed source plus `tests/fixed-stage-profile.md` explain the trace and analyzer.
