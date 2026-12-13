# D4 pass 3b — restart parity, pass 3 in local searches, delayed-onset fork (beta-gal L3)

Branch `wp/D4-pass3` (worktree `src/wt/D4P3`), base before this work `58a31bd8`. All numbers below are measured; all
GPU runs under `flock /tmp/relion-opt-build-or-bench.lock` + `gpu_lock.sh`, n3/j4, `LD_LIBRARY_PATH=/opt/cuda/current/lib64`,
`OPENBLAS_NUM_THREADS=1`, uninstrumented (no `RELION_D4_TRACE`, no dump) for every timed BG arm.

## Commits

| commit | content |
|---|---|
| `d268a7db` | restart parity 1: `--continue` restores perturbation instance, `*_ori` sampling values, `has_fine_enough_angular_sampling` (new optimiser label `rlnHasFineEnoughAngularSampling`); pre-loop `updateCurrentResolution()` no longer counts the restart as an iteration without resolution gain; particle order drawn with the iteration-1 seed. `RELION_CONTINUE_PARITY=0` = upstream behaviour |
| `51ed2b68` | pass 3 also in local-search updates (`PRIOR_ROTTILT_PSI`); dump writes the per-coarse-orientation prior; `tests/d4p3_check.py` check 5 (prior) ; `src/d4_pass3.h` design comment |
| `abe6a11f` | restart parity 2: perturbation instance saved at full precision (`rlnSamplingPerturbInstanceExact`, `%.17g`), restored on `--continue`; `tests/d4p3_parity.py` |
| `cd7d0a7a` | opt-in diagnostic `RELION_CHECKPOINT_EXACT=<k>|all`: full-precision model/data sidecars (`src/d4_exact_ckpt.{h,cpp}`), loaded on `--continue` |
| `f95396cb` | restart parity 3 (the decisive one): on `--continue`, follower 1's `sigma2_noise` is no longer broadcast to all ranks |
| `344dcb8e` | `d4p3_parity.py` criterion: abs(arm − trunk) <= native repeat spread |
| `8f58e4d8` | `RELION_D4_PASS3_LOCAL=0` measurement switch (pass 3 in global updates only); default stays global + local |

Builds (recipe from the task, `BUILD_DIR` variant of `runs/D4/pass3b/build.sh`; `source.sha` written in the locked step,
tree clean):

| build | source | executables (sha256 prefix) |
|---|---|---|
| builds/D4P3b | d268a7db | relion_refine 8bf6e253f42c34da; relion_refine_mpi f559e1597cb9d46a |
| builds/D4P3c | 51ed2b68 | relion_refine 327a2e96b6341b0b; relion_refine_mpi a0e9bcf0fb3e5ddc |
| builds/D4P3d | abe6a11f | relion_refine 048002186ba064c6; relion_refine_mpi d9d743186d47df51 |
| builds/D4P3e | cd7d0a7a | relion_refine c29100ac8c88e3e0; relion_refine_mpi 50f7f0072a209ea3 |
| builds/D4P3f | f95396cb | relion_refine 2cda80cc4ad853e2; relion_refine_mpi 23606e6d900fac70 |
| builds/D4P3g | 8f58e4d8 | relion_refine ceb300bee65e0a2d; relion_refine_mpi c54c8770190a9dd2 |

## A. Restart parity

### Causes found (write vs read audit + first-update log comparison)

1. **Sampling perturbation instance not restored** (`HealpixSampling::read` ignores `rlnSamplingPerturbInstance`), and
   `sampling.initialise()` in `initialiseGeneral` adds a fresh random increment after the read. Fixed: restore after
   `sampling.initialise()` when `iter > 0`. STAR keeps only 5 decimals for negatives (`%12.5f`: `-0.24525`), which shifted
   every pose by ~1e-5° → full-precision copy `rlnSamplingPerturbInstanceExact` (`abe6a11f`).
2. **Restart counted as an iteration without resolution gain**: `iterate()` calls `updateCurrentResolution()` before the
   loop; on a continue it recomputes the same resolution and increments `nr_iter_wo_resol_gain` (trunk log `no gain for 0
   iter` vs continuation `no gain for 1 iter` at update 4). This is what made the old continuations step the grid
   2 updates early (17 instead of 20 updates). Fixed by keeping the saved counters when `iter > 0` (serial and MPI).
3. **Particle order** (`Experiment::randomiseParticlesOrder` shuffles once per process with `random_seed+iter` of its first
   call): the continuation drew it with seed+4 instead of seed+1 → different first-100 particles for the accuracy estimate
   (trunk `Estimated accuracy angles= 2.532`, old continuation `2.47`) and a different follower assignment. Fixed: seed of
   iteration 1 when no subsets are used (fresh runs unchanged).
4. **Half 2 continued with half 1's noise spectra**: `MlOptimiserMpi::initialise` broadcasts follower 1's
   `sigma2_noise` to all ranks (correct only at iteration 0, where rank 1 computes it). Evidence: after fixes 1–3 the
   continuation still differed at update 4 in 23 poses; NormCorrection differed in 1239 half-2 vs 28 half-1 particles.
   Fixed in `f95396cb`.
5. Also restored for completeness: `has_fine_enough_angular_sampling` (not written upstream; new label, absent in older
   checkpoints → false, which is the correct value at it003 of these trunks), `healpix_order_ori/psi_step_ori/
   offset_range_ori/offset_step_ori` (only used by classification/gradient paths). Audited and already restored by
   upstream: `nr_iter_wo_large_hidden_variable_changes`, `best_resol_thus_far`, `acc_rot/acc_trans`, `current_changes_*`,
   `smallest_changes_*`, `has_high_fsc_at_limit`, `has_large_incr_size_iter_ago`, `sigma2_offset`/`sigma2_rot/tilt/psi`,
   prior mode, helical scalars (not exercised). Not restored and irrelevant here: informational orientability spectra.
6. Diagnostic: the exact sidecars (`cd7d0a7a`, `RELION_CHECKPOINT_EXACT=3`) did **not** change the update-4 result before
   fix 4 (23 differing poses either way), i.e. the remaining STAR/MRC rounding (float32 maps, 6-digit spectra/poses) is not
   the cause; after fix 4 the exact-sidecar continuation and the plain continuation are both at native level. The sidecar
   stays opt-in and is not needed.

### Verification (no-intervention continuation from it003 of a native trunk)

Trunk: fresh native run `bg2/trunk` with builds/D4P3d (needed because only that binary writes the exact perturbation;
src diff of D4P3d vs the old builds/D4P3 trunk is confined to optimiser-STAR write/read and continue paths, fresh-run
E/M code unchanged; schedule and final FSC equal to the other native repeats). Native repeat set for the spread:
A2k kc-r1/r2, A2c def-r1/r2, pass3/bg/trunk, pass3b/bg3/trunk + the trunk itself.

| arm (from bg2/trunk it003) | build | updates | schedule | abs(arm − trunk) > native spread (122 per-update+final values) | strict gate vs trunk |
|---|---|---|---|---|---|
| pass3/bg cont-native-1 (old, before fixes; from pass3/bg/trunk) | D4P3 | 17 | 22222233445566777 | 88 of 101 + schedule mismatch | FAIL (Δ0.5 −0.0101, ΔmeanFSC +0.0055) |
| pass3b/bg cont-native-1/-2 (fixes 1–3, 5-decimal perturbation; from pass3/bg/trunk) | D4P3b | 20 | 22222222334455566777 | 30 / 30 | PASS / PASS |
| bg2 cont-native-1 (fixes 1–3, exact perturbation) | D4P3d | 20 | 22222222334455566777 | 32 | PASS (Δ0.143 −0.0048) |
| **bg2 cnf-1** (fixes 1–4) | D4P3f | 20 | 22222222334455566777 | **0** | **PASS** (−0.0003 / +0.0005 / +0.0001) |
| **bg2 cnf-2** (fixes 1–4) | D4P3f | 20 | 22222222334455566777 | **0** | **PASS** (−0.0003 / +0.0005 / +0.0001) |
| bg3 cont-exact-f (fixes 1–4 + exact sidecars, from bg3/trunk) | D4P3f | 20 | 22222222334455566777 | 2 (both at the spread edge: 0.00334 vs 0.00331; 0.0636 vs 0.0636) | PASS |

Per-update model resolution (the schedule driver) equals the trunk at every update for all fixed continuations.
Data-star column differences at update 4 vs trunk: native repeat vs native repeat = poses 0–2, NormCorrection 70–83;
fixed continuation without sidecars (cnf-1) = offsets 5/4, NormCorrection 98, no angle changes through update 8;
with exact sidecars (cont-exact-f) = offsets 5/4, NormCorrection 60, no angle changes through update 8.
Files: `bg2/parity_f.md`, `bg3/parity.md`, `bg/parity.md` (D4P3b continuations from the old trunk), tool `tests/d4p3_parity.py`.

**Parity holds with builds/D4P3f** (schedule exact, every per-update and final value within native repeat spread, strict
gate PASS). C was (re)run on D4P3f/D4P3g; the earlier D4P3d C arms (`bg2/p3from4-*`, `bg2/cont-native-*`) carry the
half-2 `sigma2_noise` restart bug in both arms and are superseded.

## B. Pass 3 in local searches

Design (`src/d4_pass3.h`): eligibility no longer requires `NOPRIOR`; still excluded: first-iteration CC update, final
joined all-data update (`do_join_random_halves`), multi-body, helical, tomo, grad, skip-align. Children are generated by
the same `HealpixSampling::getOrientations(idir, ipsi, A+1, …)` call native pass 2 uses at level A: the local (prior-list)
`idir/ipsi` maps to the absolute HEALPix pixel/psi; children are its nested sub-pixels × psi halves, independent of
which coarse directions the prior list selected. Prior: native pass 2 gives each oversampled orientation the density of
its coarse orientation (`pdf_orientation` at the coarse index = `directions_prior[idir]·psi_prior[ipsi]` in local
searches); pass-3 leaves keep that coarse index (`rot_id = iorientclass % (nr_dir·nr_psi)`), so each child carries its
parent's density; children partition the parent cell into 8 equal parts and the common 1/8 cancels in the single
normalisation. Only code change: the eligibility condition (+ dump of per-parent prior, + `RELION_D4_PASS3_LOCAL=0`).

Dump check (`tests/d4p3_check.py`, new check 5: within each translation, log w + diff2 − log prior(coarse orientation)
constant over significant pass-2 samples and over pass-3 leaves), builds/D4P3c, `RELION_D4_PASS3_ALLOW_NONAUTO=1`:

| regime | prior mode | particles | PASS | max abs(Σw/S − 1) | min significant mass | partition / n-children | children misassigned | prior D maxdev | prior2 / prior3 dev | max log-prior range over parents |
|---|---|---|---|---|---|---|---|---|---|---|
| L5 (order 5, σ 1.2°) | 1 (local) | 12 | 12/12 | 6.9e-8 | 0.99952 | all True | 0 | 9.1e-5 | 5.6e-5 / 9.5e-5 | 0.048 |
| L4 (order 4, σ 2.5°, 6/thread) | 1 (local) | 24 | 24/24 | 7.7e-8 | 0.99913 | all True | 0 | 1.1e-5 | 1.1e-4 / 1.2e-4 | 1.52 (3 particles > 0.1) |
| G3 (global) | 0 | 12 | 12/12 | 5.0e-8 | 0.99927 | all True | 0 | 8.5e-6 | 7.2e-6 / 9.9e-6 | 0 |

L4 was added because L5 posteriors are so sharp (1–3 parents in 1–3 coarse orientations) that the prior check is weak
there; on L4 parents span coarse orientations whose priors differ by up to e^1.52 and the child/parent prior consistency
holds to 1.2e-4 in log weight. Files: `B/{L5,L4,G3}.dump.check.json`, `B/L4.dump.check.md`.

Off-switch invariance (`tests/a2_colcmp.py`, run_it001_data.star, builds/D4 head vs builds/D4P3c env unset):

| regime | comparison | differing columns |
|---|---|---|
| L5 | head vs head | NormCorrection=6, LogLikeli=3, MaxValueProb=76 |
| L5 | head vs D4P3c off | NormCorrection=5, LogLikeli=2, MaxValueProb=76 |
| G3 | head vs head | NormCorrection=6, LogLikeli=323, MaxValueProb=291 |
| G3 | head vs D4P3c off | NormCorrection=6, LogLikeli=292, MaxValueProb=263 |

Pass 3 engages on L5: `D4P3 it=1 active=1 parents=1296 children=10368 particles=1000 leaves=11160` (G3: 2013/16104,
28976 leaves). Off-switch passes on both. (D4P3d–g differ from D4P3c only in continue/restart paths and the
default-on `RELION_D4_PASS3_LOCAL` switch, not in fresh-run or pass-3 code.) Files: `B/invariance.md`, `B/*/results.tsv`.

## C. Delayed-onset fork from trunk it003 (pass 3 from update 4, global + local)

Trunk `bg2/trunk` (D4P3d, native, 162.7 s full run). Arms (each to normal completion, timed, sequential, nothing else
holding the lock): native continuation ×2 (`cnf-*`, D4P3f), `RELION_D4_PASS3=1 RELION_D4_PASS3_FROM=4` ×2 (`p3f-*`,
D4P3f, global+local), and the attribution arm `… RELION_D4_PASS3_LOCAL=0` ×2 (`p3g-*`, D4P3g, global updates only).
Updates counted as in d0_fork (len(trajectory)−1; the final joined iteration is extra in every arm).

| arm | updates | schedule | suffix wall s | masked 0.143 Å | 0.5 Å | mean FSC 60–120 | vs trunk Δ0.143/Δ0.5/ΔmeanFSC, 0.10 Å / strict | vs INT3 frozen Δ0.143/Δ0.5/ΔmeanFSC, 0.10 Å / strict |
|---|---|---|---|---|---|---|---|---|
| trunk | 20 | 22222222334455566777 | (130.0 from it003) | 3.0104 | 3.4934 | 0.4973 | – | +0.0007/−0.0003/+0.0002, PASS/PASS |
| cnf-1 | 20 | 22222222334455566777 | 130.1 | 3.0101 | 3.4939 | 0.4973 | −0.0003/+0.0005/+0.0001, PASS/PASS | +0.0004/+0.0002/+0.0003, PASS/PASS |
| cnf-2 | 20 | 22222222334455566777 | 130.6 | 3.0101 | 3.4939 | 0.4973 | −0.0003/+0.0005/+0.0001, PASS/PASS | +0.0003/+0.0003/+0.0003, PASS/PASS |
| p3f-1 | 17 | 22222233445566777 | 184.4 | 3.0068 | 3.4901 | 0.4998 | −0.0037/−0.0033/+0.0026, PASS/PASS | −0.0030/−0.0036/+0.0028, PASS/PASS |
| p3f-2 | 17 | 22222233445566777 | 185.6 | 3.0065 | 3.4898 | 0.4999 | −0.0040/−0.0036/+0.0026, PASS/PASS | −0.0033/−0.0038/+0.0028, PASS/PASS |
| p3g-1 (global only) | 17 | 22222233445566777 | 118.1 | 3.0091 | 3.4877 | 0.5002 | −0.0014/−0.0057/+0.0029, PASS/PASS | −0.0007/−0.0059/+0.0032, PASS/PASS |
| p3g-2 (global only) | 17 | 22222233445566777 | 118.0 | 3.0083 | 3.4873 | 0.5003 | −0.0021/−0.0061/+0.0030, PASS/PASS | −0.0014/−0.0064/+0.0032, PASS/PASS |
| INT3 frozen ref | – | – | – | 3.0098 | 3.4937 | 0.4970 | | |

Suffix wall vs native continuation (mean 130.35 s): global+local **+54.65 s (+41.9 %)**; global-only **−12.3 s (−9.4 %)**.

Pass-3 time (D4P3 log counters = scoring + weight conversion of the pass-3 leaves, thread-time over 2 followers × 4
threads; timed updates only, the final joined update prints no table):

| arm | E-step sum s | E global (order < 4) | E local (order ≥ 4) | pass-3 s (/8 threads) | pass-3 share of E-step all / global / local | of suffix wall |
|---|---|---|---|---|---|---|
| cnf-1 | 96.7 (17 updates) | 32.9 | 63.9 | – | – | – |
| p3f-1 | 152.9 (14) | 26.5 | 126.3 | 21.3 | 13.9 % / 13.9 % / 13.9 % | 11.5 % |
| p3f-2 | 153.3 (14) | 26.8 | 126.5 | 21.3 | 13.9 % / 13.7 % / 14.0 % | 11.5 % |
| p3g-1 | 86.5 (14) | 27.0 | 59.5 | 3.7 | 4.3 % / 13.7 % / 0 % | 3.1 % |
| p3g-2 | 86.3 (14) | 27.0 | 59.3 | 3.7 | 4.3 % / 13.7 % / 0 % | 3.1 % |

Where the global+local cost goes: the three order-7 local updates take 25.8 / 29.3 / 28.4 s E-step with pass 3 vs
8.9 / 8.7 / 8.8 s native; pass-3 scoring there is only 3.7–4.2 s per update (/8 threads); pass-2 significant samples
are ~52–56 per particle and become ~420–450 leaves per particle, so the downstream native storeWeightedSums
(wavg/backprojection launch one block per orientation) does 8× the orientations — outside the D4P3 counter. Image size
also reached 220 vs 202 in two of the order-7 updates.

Per-update trajectory (run 1 of each arm; full table incl. run 2 in `bg2/compare_fg.md`): pass 3 from update 4 lowers the
model resolution at update 4 from 9.099 to 8.381 Å (half-map FSC0.5 7.698 → 6.301 Å), reaches order 3 at update 7
(native 9), local searches at update 9 (native 11), order 7 at update 15 (native 18). p3f and p3g are identical through
update 8 (pass 3 only differs in local updates) and have the same schedule; in local updates p3f's half-map FSC is
better (u17 FSC0.143 3.160 vs 3.201 Å) but the final joined masked FSC is not (3.007 vs 3.009 Å at 0.143; 3.490 vs
3.488 Å at 0.5; mean FSC 0.4998 vs 0.5002).

Files: `bg2/summary.md` (fork scoring incl. superseded D4P3d arms), `bg2/compare_fg.md`, `bg2/gates_fg.md`,
`bg2/share_fg.md`, `bg2/estep_f.md`, arm dirs `bg2/{trunk,cnf-*,p3f-*,p3g-*}` (env.txt, exe_check.txt, run.log,
inventory, run/pp). Intermediate maps deleted (548 run_it*.mrc + 572 per-iteration postprocess maps, 75 GB); kept: trunk
it003 checkpoints (bg2, bg3 incl. exact sidecars), final maps and run/pp of every arm.

## Risks / open points

- Default pass 3 in local searches costs +42 % suffix wall on BG; all three saved updates come from the global phase
  (same schedule with global-only pass 3, which is −9.4 %). The user direction keeps local on by default; the measurement
  says global-only is the cheaper arm on this specimen at equal or better final FSC. Decision for the user.
- `RELION_CONTINUE_PARITY` fixes change `--continue` behaviour vs upstream (default on; `=0` restores upstream). The
  sigma2_noise broadcast fix matters for any split-halves continuation, not only forks. Older checkpoints lack
  `rlnSamplingPerturbInstanceExact` (5-decimal perturbation: ~1e-5° pose shift) and `rlnHasFineEnoughAngularSampling`
  (read as false: wrong only if the checkpoint is in the final local phase with that flag set).
- Native continuations are deterministic between themselves but the native repeat spread at early updates is ~0, so
  the parity criterion is very tight; the exact-sidecar check edge cases (2 values at the spread boundary) are within
  print rounding.
- Pass-3 timing counter excludes storeWeightedSums cost of the extra leaves; use E-step deltas for cost.
- Single specimen (BG), 2 repeats per arm. HA/RIB not run.
