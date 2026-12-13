# D4 mover M2: mixed updates at the step-down into local searches (correctness only, no timing campaign)

Branch `wp/D4-mover2` (worktree `src/wt/D4M2`). Created from `9acefb04` and fast-forwarded to `aeed985f` (wp/D4-mover
head, harness-only commits, `git diff 9acefb04 aeed985f -- src` empty).

| commit | content |
|---|---|
| `9a4c1748` | `RELION_D4_MOVER2` (+`_FACTOR`, test-only `_ALLOW_NONAUTO`, `_TEST_ORDER`), mixed-update E-step, k in optimiser STAR, frozen-state file, log line |
| `17dc0137` | frozen-state file also at k+1, read on `--continue` from k or k+1; per-half checksum line `D4M2 frozen`; `tests/d4m2_check.py`, `tests/regimes/L3np.sh` |
| `50401370` | **fix**: pass A uses the coarse image size / `Mresol_coarse` of its own order-(L-1) grid (found by check b) |
| `2d58f8ab` and later | harness/report only (`tests/d4m2_contcmp.py`, `tests/d4m2_gate_check.py`, this report), no `src` change |

Build `builds/D4M2`: recipe `runs/D4/mover2/build.sh` (= `runs/D4/mover/build.sh`, paths changed), `source.sha` =
`504013701fe84f33243e9c91a7c9791c16508a53`, `relion_refine` ee1bb73e8211b254…, `relion_refine_mpi` 9ce026276149346b…
(`builds/D4M2/executables.sha256`, `sha256sum -c` OK). `flags.make`: `-O3` and `-march=x86-64-v3` (CXX and CUDA), CXX flags identical to builds/D4M; cubins
sm_89 only. Runs on the earlier `17dc0137` binary (before the coarse-size fix) are kept in `superseded_17dc0137/`.

## Design (as specified, deviations below)

* `RELION_D4_MOVER2=1`: auto-refine, 3D, 1 class, 1 body, not helical/tomo/skip-align/grad/SOM, not the final joined
  iteration, CUDA path. `REPORT_ERROR` if `--gpu` is not used (plain CPU, `--cpu`, SYCL) or if combined with `RELION_D4_MOVER`.
* **Step-down capture** (`updateAngularSampling`, before `setOrientations`/`setTranslations`/`initialisePdfDirection`):
  order L-1, `psi_step`, `offset_step`, `offset_range`, and a copy of `mymodel.pdf_direction` (this half). k = the
  iteration whose `updateAngularSampling` switches on local searches. Mixed updates: k, k+1.
* **Mover decision** per particle (MPI: on the follower, i.e. within its half), per pool from the history column:
  `rlnD4MoverPrevAngleChange` (change of the previous update) `>= 0` and `> FACTOR x sampling.getAngularSampling(adaptive_oversampling)`
  of the update's native grid (order L: 6 x 1.875 = 11.25 deg on BG). Under M2, `rlnD4MoverStreak` = 1 if the particle was a
  pass-A mover in that update, else 0.
* **Mechanism** (`MlOptimiser::d4m2MixedPool`): the pool's particle list is split; pass A runs the unchanged threaded
  expectation (task index -> `d4m2PartSorted(ipart)`; also in the A2 driver, HIP/SYCL call sites) with swapped in:
  pass-A `HealpixSampling` (rebuilt from the native one by `setOrientations(L-1, psi)` + `setTranslations(step, range)`,
  this update's random perturbation), `orientational_prior_mode = NOPRIOR`, frozen `pdf_direction`, `nr_directions`,
  `image_coarse_size` / `Mresol_coarse` recomputed with the pass-A grid, pass-3 gate `d4p3_gate_on` = pass-A gate, and a
  zeroed order-(L-1) scratch for `wsum_model.pdf_direction` (summed and discarded afterwards = `pdfdir_dropped_w`).
  Everything is restored, then pass B runs natively. Both passes write into the same `wsum_model`, backprojectors and
  `exp_metadata`: one M-step, one reconstruction. A2 batching is evaluated per pass (eligible in pass A because the
  prior mode is NOPRIOR then). Audit: coarse projection plans are built per particle in auto-refine
  (`generateProjectionPlanOnTheFly`); the A2 projection-matrix cache is keyed on the Euler set (pass A only, per
  expectation); the pass-3 code reads the swapped `sampling`; CTF cache keys carry the image size; no `exp_*` array is
  sized from the sampling outside the per-particle code. **Missed in the first version:** `image_coarse_size` (set in
  `updateImageSizeAndResolutionPointers` from the coarse angular step); fixed in `50401370`.
* **Restart (lead addendum): explicit D4M2 files.** At iterations k and k+1 each half's model writer writes
  `run_it<NNN>_half<h>_d4m2.txt`: k, order, psi step, offset step/range and the frozen `pdf_direction` of that half, all
  `%.17g`. k is in the optimiser STAR (`rlnD4Mover2StartIter`, written only with the switch). `--continue` from it k or
  k+1 reads the file of its own half (log line `D4M2: rank r restored the frozen order-3 state from ...`); the pass-A
  grid is rebuilt deterministically from these parameters. `--continue` from it k-1 redoes the native step-down; the
  frozen prior then comes from the restored model STAR (6 significant digits unless `RELION_CHECKPOINT_EXACT` sidecars exist).
  The frozen prior is used unchanged in both mixed updates.
* **Logs** (leader): `D4M2 iter=<n> mixed=<1|2> movers=<c> (<pct>%) passA_s=<thread s> passB_s=<thread s> pdfdir_dropped=<c>`
  + extra fields `pdfdir_dropped_w particles unknown_history thr_deg factor passA_order`; `D4M2P3 it= passA_gate= req= fine=`
  (pass 3 + gate); per half `D4M2 frozen iter= mixed= half= pdf_n pdf_sum pdf_fnv grid_fnv order psi_step offset_step offset_range perturb`;
  `D4M2 setup ...` (pass-A grid sizes, coarse size native/passA); at k `D4M2 rebuild check (step-down copy vs rebuilt pass-A sampling): equal=1`.

## (a) Switch unset == D4M (`ident.md`; `tests/a2_colcmp.py`, run_it001_data.star, 1000 particles)

| regime | D4M vs D4M2 | D4M vs D4M (floor) |
|---|---|---|
| L5 | Norm 7, LogLikeli 1, MaxValueProb 91 | Norm 5, LogLikeli 2, MaxValueProb 89 |
| L4 | Norm 5, LogLikeli 179, MaxValueProb 116 | Norm 5, LogLikeli 176, MaxValueProb 119 |
| G3 | Norm 7, LogLikeli 340, MaxValueProb 316 | Norm 5, LogLikeli 317, MaxValueProb 287 |
| L5 MPI n3 | Norm 3, LogLikeli 3, MaxValueProb 80 | Norm 5, LogLikeli 1, MaxValueProb 78 |

No pose, offset or NrOfSignificantSamples difference; identical column sets (no history columns when unset).
Full BG fork with the switch unset (`bg/off`, D4M2) vs the other agent's native fork `runs/D4/fm/bg/F` (D4M, same flags):
schedule `33444556677` in both, poses differing per update 0,0,0,0,3,12,46,119,163,281,282 (it004–014); native repeat
F vs F-2: 0,0,1,1,4,41,106,275,317,628,568.

## (b) Pass-A / pass-B equivalence (`mix/`, `mix_cmp.txt`, `mixp3/`)

Forced mixed update on the L4 local regime (order 4, sigma_ang 2.5, 200 particles) with
`RELION_D4_MOVER2_ALLOW_NONAUTO=1 RELION_D4_MOVER2_TEST_ORDER=3` (pass A = order 3 with the run's translations, uniform
frozen prior). Comparators: native NOPRIOR order 3 (`tests/regimes/L3np.sh`, `RELION_TEST_PLAN_ON_THE_FLY=1`) and native local.
Inputs `runs/D4/mover/inputs/sub200_{all,part}.star`; in `part` rows i%5 = 0,1,2 have prev 1000 (movers), 3: 0.5, 4: unknown.

| comparison | rows | poses differing | max abs LogLikeli | max abs MaxValueProb | NrSig differing |
|---|---|---|---|---|---|
| all movers (FACTOR=0), A2 off vs np3 | 200 | 0 | 0.000489 | 0.000122 | 0 |
| np3 vs np3b (floor) | 200 | 0 | 0.000976 | 0.000122 | 0 |
| all movers, A2 on vs np3a2 | 200 | 0 | 0.000489 | 0.000122 | 0 |
| np3a2 vs np3a2b (floor) | 200 | 0 | 0.000976 | 0.000122 | 0 |
| part movers (rows 0,1,2), A2 off vs np3 | 120 | 0 | 0.000976 | 0.000122 | 0 |
| part movers, A2 on vs np3a2 | 120 | 0 | 0.000489 | 0.000122 | 0 |
| part non-movers (rows 3,4) vs loc | 80 | 0 | 0.000489 | 0.000122 | 0 |
| loc vs loc2 (floor) | 200 | 0 | 0.000489 | 0.000122 | 0 |
| all movers + pass 3 (`RELION_D4_PASS3=1`) vs np3 + pass 3 | 200 | 0 | 0.000912 | 0.000122 | 0 |
| np3+p3 vs np3+p3 repeat (floor) | 200 | 0 | 0.000489 | 0.000119 | 0 |

* Log: `all` movers=200 (100 %) pdfdir_dropped=200 pdfdir_dropped_w=199.98; `part` movers=120 (60 %) unknown_history=40,
  dropped_w=119.99. Pass-3 counters of `allp3` and the two np3+p3 runs are identical (parents 234, children 1872, leaves 2360, sig2 295).
* Before the fix (`superseded_17dc0137/mix`): all movers vs np3 had 54/200 differing angles, LogLikeli up to 149.
  Cause: pass A scored the first pass at the native order-4 coarse size (112 px) instead of order 3's (60 px).
  In auto-refine this affected update k+1 only (BG it007: coarse size native/passA = 118/60). At k the native coarse size
  still comes from the order-(L-1) grid, because `updateImageSizeAndResolutionPointers` runs before `updateAngularSampling`.

## (c) Beta-gal fork (`bg/m2`: `--continue` trunk it003, `--auto_resol_angles --auto_ignore_angles`, n3/j4)

Completed (EXIT_CODE 0). k = 6 (step-down at iteration 6, order 3 -> 4), schedule `33444556677` (same as native), and
the same per-update resolution as `bg/off`. `tests/d4m2_check.py bg/m2/run bg/m2/run.log`: fails = 0.

| update | order | thr (deg) | movers recomputed from it(k-1) data.star | movers in data.star (streak=1) | log movers | passA_s | passB_s | pdfdir_dropped / weight |
|---|---|---|---|---|---|---|---|---|
| 6 (mixed=1) | 4 | 11.25 | 18 | 18 (same set) | 18 (0.40 %) | 0.13 | 36.34 | 18 / 17.997 |
| 7 (mixed=2) | 4 | 11.25 | 4 | 4 (same set) | 4 (0.09 %) | 0.02 | 46.52 | 4 / 3.999 |
| 8–14, final | 4–7 | – | – | 0 | no line | – | – | – |

D4M2 lines appear only at 6 and 7. `rebuild check equal=1` at k. In update 6, m2 vs off differ in exactly the 18 mover
poses (non-movers bitwise identical); later updates diverge as expected (152, 286, ... particles).
Frozen prior per half: half1 `pdf_fnv=92e11e9e2cc408d7`, half2 `ddd05fbea8700a55`, identical at it006 and it007 (not updated).

## (d) Restart (`tests/d4m2_contcmp.py`)

| fork | restored from | D4M2 log | frozen checksums (both halves) | mover set | mover poses | all poses differing (vs native continue floor) |
|---|---|---|---|---|---|---|
| `m2c6` (continue it k=6) | `run_it006_half{1,2}_d4m2.txt` | it7 identical (mixed=2, 4, 4, 3.9989) | identical (pdf_fnv, grid_fnv, steps, perturbation) | identical | 0/4 differ | it7 1216, it8 278 (native `offc6` vs `off`: 1221, 284) |
| `m2c7` (continue it k+1) | `run_it007_half{1,2}_d4m2.txt` | none (correct: it8+ native) | – | none | – | it8 277, then 2–165 |
| `m2c5` (continue it k-1) | native step-down, prior from model STAR | it6, it7 identical | pdf differs at STAR precision (sum 0.99999987 vs 1.0); grid identical in content (hash differs: offset_step 1.825727 from STAR vs 1.8257269769999982) | identical | 0/18, 0/4 | it6 0, it7 1 |

So continuing from k reproduces pass A bitwise (prior and grid checksums) and the mover set; the remaining differences
are the native restart floor at a local update (`offc6`: native fork continued at it006, 1221 particles at it007).

## (e) MG2 smoke (`bg/mg2`: M2 + `RELION_D4_PASS3=1 PASS3_FROM=4 PASS3_GATE=resol`)

Completed; same movers (18, 4) and k = 6. Native gate (`tests/d4m_gate_check.py`): 11/11 updates 4–14 match hand
computation (all off: req 5.625 … 2.63 > fine). The 12th line (it15 = final iteration) shows "NO": the checker took the order
from the trunk's `run_it015_sampling.star` (order 5) because the final iteration writes `run_sampling.star` (order 7,
fine 0.234375 = logged). The decision is off either way. Pass-A gate (`tests/d4m2_gate_check.py`): it6 req 4.44444 vs
fine 3.75 -> off, it7 3.87097 vs 3.75 -> off; both match. On this schedule the gate is off in both passes, so
pass 3 is not exercised there. Pass 3 inside mixed updates was exercised by:
`bg/mg2ng` (pass 3 without gate): completed, k = 8, `D4P3 it=8/9 active=1 particles=4501` (movers 2/1 included), and by the
L2 equivalence row with pass 3 above.

## Deviations / notes

1. Mixed updates also need `!do_join_random_halves` (final iteration never mixed).
2. Thread time is per pass: each thread's time inside the threaded expectation of that pass, summed over threads and followers.
3. `pdfdir_dropped` = number of movers; `pdfdir_dropped_w` = their summed pdf_direction weight (≈ movers).
4. Test-only switches `RELION_D4_MOVER2_ALLOW_NONAUTO`, `RELION_D4_MOVER2_TEST_ORDER`.
5. `rlnD4MoverStreak` is reused with an M2 meaning (1 = pass-A mover in that update).
6. Branch base fast-forwarded to `aeed985f` (harness only) so that the D4M harness files are present.

## Open risks

* After a mixed update `mymodel.pdf_direction` (order L) sums to the non-mover fraction, because the M-step normalises
  by the total weight (all particles) while the movers' sums are dropped. In the L2 test: 0.40 for `part`, 0 for all-movers.
  Local searches do not use `pdf_direction` in the E-step (only NOPRIOR does) and the next step-down re-initialises it,
  so it only affects the bild output. Renormalising over non-movers would be one line if wanted.
* `--continue` from k-1 restores the frozen prior at STAR precision (no effect on BG poses/movers here).
* On BG movers are few (18, 4) and pass A is cheap (0.13 thread-s vs 36 for pass B); HA/RIB not tested.
* The `--cpu`/SYCL/HIP call sites were edited (task-index mapping) but only CUDA was built/run; M2 refuses non-CUDA paths.
