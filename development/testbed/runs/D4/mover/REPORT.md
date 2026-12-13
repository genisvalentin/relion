# D4 mover + pass-3 resolution gate (correctness only, no timing campaign)

Branch `wp/D4-mover` (worktree `src/wt/D4M`), from `wp/D4-pass3` @ `8f58e4d8`.

| commit | content |
|---|---|
| `4bd712a1` | `RELION_D4_MOVER` (+`_FACTOR`, `_CAP`, test-only `_ALLOW_NONAUTO`), per-particle history in data.star, `RELION_D4_PASS3_GATE=resol` |
| `9acefb04` | mover size guard `RELION_D4_MOVER_MAX_COARSE` (default 5e7, `oversize=` log field); test-only `RELION_TEST_PLAN_ON_THE_FLY=1`; `tests/d4m_gate_check.py` |
| later commits | harness only (`tests/d4m_*.py`), no `src` change |

Build `builds/D4M`: recipe `runs/D4/mover/build.sh` (= `runs/D4/pass3/build.sh` with paths changed), `source.sha` =
`9acefb04dffe9416c2856d83ba41bb0bdb9297a8`, `relion_refine` 5be0520c3064d752…, `relion_refine_mpi` bc4c9f08d2033a01…
(`executables.sha256`). `flags.make`: `-O3` and `-march=x86-64-v3` present; CXX flags identical to builds/D4P3g;
CUDA flags differ only in `SOURCE_DIR`; cubins sm_89. The first build (`4bd712a1`, hashes in
`executables_4bd712a1.sha256`) was used for `bg/gate` and `bg/mv1_4bd712a1_OOM`; its gate code equals `9acefb04`.

## Design

* **Mover history**: `rlnD4MoverPrevAngleChange` (the per-particle term RELION sums into "Changes in angles",
  `calculateAngularDistance`, symmetry-aware) and `rlnD4MoverStreak` are written to data.star by `setMetaDataSubset`
  (computed in `monitorHiddenVariableChanges` = MPI leader / serial process, every update while the switch is set). They
  travel to the E-step in two extra `exp_metadata` columns, appended only when the switch is set. A fresh start or a fork
  from a checkpoint without these columns has unknown history, so no particle is a mover until one update has been
  written. `--continue` restores them from data.star.
* **Mover rule** (`d4mDecide`, acc E-step, `getFourierTransformsAndCtfs`): eligible = auto-refine (or the test switch),
  prior mode != NOPRIOR, single body/class/image, 3D, not helical/tomo/skip-align/CC/grad/SOM. crit = prev >= 0 and
  prev > FACTOR × `sampling.getAngularSampling(adaptive_oversampling)`; mover = crit and streak < CAP; capped = crit and
  streak >= CAP. The streak becomes streak+1 for movers and 0 otherwise.
* **Global lists for a mover**: identity lists over all directions and psi angles, `directions_prior[i] =
  pdf_direction[0](i)`, `psi_prior = 1`. Why: the result is exactly the prior that a NOPRIOR search uses, including
  its absolute scale, which enters LogLikeliContribution. The all-covering-sigma variant gives a uniform, normalised
  prior. That differs from NOPRIOR once `pdf_direction` is non-uniform, and RELION keeps updating it in local updates.
* **Size guard (deviation, see below)**: if directions × psi × coarse translations > `RELION_D4_MOVER_MAX_COARSE`
  (default 5e7; 0 = off), the mover falls back to the native local search, is counted as `oversize`, and its streak is reset.
* Plain CPU path: `REPORT_ERROR` (verified: `cpu/run.log`, rc 1). The `--cpu`/SYCL acc paths share the template code.
  They are not tested.
* **Gate**: `MlOptimiser::d4p3EvaluateGate()` sets req = 360/CEIL(PI·particle_diameter·mymodel.current_resolution) and
  fine = `sampling.getAngularSampling(adaptive_oversampling)`, evaluated after `updateAngularSampling` has set the
  update's grid; gate = req < fine. In MPI it is computed on the first follower and broadcast next to
  `has_fine_enough_angular_sampling`; `d4p3Eligible` requires it. Log line: `D4P3 it=<k> gate=<on/off> req= fine=`.

## (b) Native identity with all D4 variables unset (builds/D4M @ 9acefb04 vs builds/D4P3g)

`tests/a2_colcmp.py` on run_it001_data.star (1000 particles). Floor = D4P3g vs D4P3g. Files: `ident/`, `ident_mpi/`, `ident.md`.

| regime | D4P3g vs D4M | D4P3g vs D4P3g (floor) |
|---|---|---|
| L5 | Norm 8, LogLikeli 1, MaxValueProb 77 | Norm 6, LogLikeli 1, MaxValueProb 76 |
| L4 | Norm 3, LogLikeli 185, MaxValueProb 136 | Norm 4, LogLikeli 200, MaxValueProb 143 |
| G3 | Norm 6, LogLikeli 324, MaxValueProb 304 | Norm 1, LogLikeli 298, MaxValueProb 276 |
| L5 MPI n3 | Norm 7, LogLikeli 2, MaxValueProb 93 | Norm 3, LogLikeli 3, MaxValueProb 79 |

No pose, offset or NrOfSignificantSamples column differs in any pair. The same check on the `4bd712a1` build is in `r1_4bd712a1/`.

## (c) Mover correctness

### L2 (L4 local regime, order 4, sigma_ang 2.5, sub200; all arms `RELION_A2_BATCH=0`; `mover/`, `mover_cmp.md`)

Inputs `inputs/sub200_{all,part}.star` = sub200 plus history columns. In `part`, rows with i%5 = 0/1/2/3/4 have
(prev, streak) = (1000,0) / (1000,1) / (1000,2) / (0.5,0) / (−1,0), i.e. expected mover / mover / capped / below threshold / unknown.
The comparator `np` is the same command without `--sigma_ang` (NOPRIOR global, order 4) with `RELION_TEST_PLAN_ON_THE_FLY=1`.

| comparison | rows | poses differing | max abs LogLikeli | max abs MaxValueProb | NrSig differing |
|---|---|---|---|---|---|
| all movers (FACTOR=0, local mode) vs np | 200 | 0 | 0.000977 | 0.000121 | 0 |
| np vs np2 (NOPRIOR repeat floor) | 200 | 0 | 0.000977 | 0.000120 | 0 |
| part movers (rows 0,1) vs np | 80 | 0 | 0.000489 | 0.000116 | 0 |
| part non-movers (rows 2,3,4) vs native local `loc` | 120 | 0 | 0.000489 | 0.000122 | 0 |
| loc vs loc2 (local repeat floor) | 200 | 0 | 0.000489 | 0.000122 | 0 |
| np vs npn (native precomputed coarse plan) | 200 | 1 | 2.996 | 0.0500 | 4 |

* Log lines: `all`: `movers=200 (100.00%) capped=0`; `part`: `movers=80 (40.00%) capped=40 unknown_history=40`.
* Output streaks for `part` (`rows_part.md`), by row class 0–4: 1/2/0/0/0 for all 40 rows of each class, as specified.
  The output `rlnD4MoverPrevAngleChange` matches an independent Python recomputation of RELION's axis-average angle to
  3.0e-6° (200/200 particles).
* Why the comparator needs the test switch: with 4bd712a1 and the native NOPRIOR comparator, all-mover vs np showed
  1 pose and LogLikeli up to 3.0 (`r1_4bd712a1/`). Exactly the same difference appears between two native NOPRIOR runs
  (np vs npn). Cause: a non-auto NOPRIOR run precomputes its coarse projection plan once (`generateProjectionPlanOnTheFly
  = false`, cuda_ml_optimiser.cu), whereas local searches and every auto-refine iteration build it per particle.
  Auto-refine is therefore unaffected; the switch only aligns the L2 comparator.

### BG L3 (4501 particles, D2, n3/j4, `--continue` from `runs/D4/pass3b/bg2/trunk` it003; `bg/`)

`tests/d4m_traj_check.py` checks each update. It recomputes the mover/capped counts from run_it(k−1)_data.star plus the
order/thresholds, checks the streak transition per particle, and checks that the mean per-particle change equals the
logged "Changes in angles". Mismatches: 0 in every run below.

| run | env | result |
|---|---|---|
| `mv1_4bd712a1_OOM` | MOVER=1 (no guard) | movers per update 11–17: 4,1,12,1,0,3,5. Iteration 18 (order 7, 49152×768 orientations × 9 trans) aborted: `CudaCustomAllocator out of memory` |
| `mv2` | MOVER=1 (guard) | completed, 20 updates + final, schedule 2222222 33 44 555 66 777 (= native trunk). Movers 11–17: 4,1,12,1,0,3,5; it18/19: `oversize=6/2`. Never capped at the defaults |
| `mv2c012` | `--continue` from mv2 it012 | per update 13–21: identical mover set (by image name), identical D4M log line and streaks. Per-particle prev change differs for 0–14/4501 particles (max 0.35°; GPU repeat level) |
| `capf2` | FACTOR=2, CAP=1, from mv2 it012, `--auto_iter_max 16` | movers/capped 311/1, 45/46, 9/10, 207/7 at it13–16; streak rule holds per particle |

Measured cost (D4M log, thread-seconds summed over 2 followers × 4 threads; wall time per particle includes GPU contention):

* mv2 it16 (order 6): 3 movers = 18.3 % of the update's particle thread time (19.2 s of 104.6 s). The same update without movers (it15) took 36.2 s.
* capf2 it16: 207 movers, 4261 s of 5451 s.
* capf2 it13 (order 5): 311 movers, 218 s of 434 s.

## (d) Gate correctness (`bg/gate`: PASS3=1, PASS3_FROM=4, PASS3_GATE=resol; `bg/gate_check.md`)

`tests/d4m_gate_check.py` recomputes req from run_it(k−1)_half1_model.star (`rlnCurrentResolution` is written in Å; the
internal value is its inverse) and fine from run_itk_sampling.star + optimiser. Result: 16/16 updates (4–19) match the log
(req to ≤1e-4 relative, fine exact, gate equal). Gate was on at 4–6 (req 5.625/4.8/4.675 < fine 7.5) and off from 7
onward. In every off update the D4P3 counter line shows `active=0 particles=0`, so pass 3 was skipped. Example: it 4
req = 360/ceil(π·200/9.952) = 360/64 = 5.625.

## Deviations from the spec

1. **Size guard** (`RELION_D4_MOVER_MAX_COARSE`, default 5e7 coarse samples). Without it, the specified rule aborted the BG run at order 7 (GPU allocator OOM). Set it to 0 for the unguarded rule.
2. **Log line** carries extra fields: `eligible`, `oversize`, `unknown_history`, `factor`, `cap`, `mover_thread_s`, `all_thread_s`. The format is `D4M iter=<n> movers=<c> (<pct>%) capped=<c> ...`; pct = movers/eligible.
3. **Gate log** includes `it=<k>`: `D4P3 it=<k> gate=<on/off> req=<deg> fine=<deg>`.
4. **Test-only switches** added: `RELION_D4_MOVER_ALLOW_NONAUTO`, and `RELION_TEST_PLAN_ON_THE_FLY` (in native code `cuda_ml_optimiser.cu`; inert when unset).
5. **The final joined iteration is in scope** (it is a local-search update). Movers are also allowed there.
6. **Mover requires `nr_classes == 1`** (auto-refine).

## Open risks

* Mover cost grows ~4× per HEALPix order. On BG a few movers at order 6 take ~6 s each (18 % of the update). With FACTOR=2, mover time dominates. The guard's 5e7 default was chosen from one GPU (8 GB laptop, 2 followers): order 6 D2 (4.2e7) ran, order 7 (3.4e8) OOMed. A C1 specimen (RIB/HA) reaches the guard about one order earlier. Not tested on HA/RIB.
* Forks from checkpoints written without `RELION_D4_MOVER` have no history, so the first continued update has no movers.
* Gate: as specified, pass 3 runs only while the grid is coarser than the resolution requirement. On BG that was only updates 4–6.
* The `--cpu`/SYCL accelerated paths compile the mover code but were not run.
