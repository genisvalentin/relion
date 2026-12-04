# FIX-TRPV5-50K — EMPIAR-10256 TRPV5 + calmodulin, 50k-particle broad-posterior fixture

Larger sibling of [[FIX-TRPV5-20K]] (same source, acquisition, reference, mask and recipe; see there) used by [[H6]] to reach larger image sizes at the broad orders.

- **Subset:** `datasets/EMPIAR-10256/build_subset.py 50000 subset50k` → `subset50k.{mrcs,star}`, **49,988** particles (first 50k curated, richest-first micrograph order; halves ~25.0k/25.0k). Particle 031414 (`0318_ali_DW.mrcs` no. 47, ~1e32 pixels, std inf) is excluded; it aborts iteration 2 with "No orientation was found as better than any other". `build_subset.py` now drops any image with |pixel| ≥ 1e6. Hashes `subset50k.sha256`, `subset50k-star.sha256`; the fixture is the frozen STAR + stack, never a re-run of the builder.
- **Command:** `fixtures/TRPV5-50K.sh` (TRPV5-20K recipe incl. `--solvent_mask --solvent_correct_fsc`, n3/j4, pad 1, `--random_seed 1`); runner `runs/EMPIAR-10256/baseline.sh` with `FIXTURE=TRPV5-50K SUBSET=subset50k`.
- **v6 baseline** (`runs/EMPIAR-10256/baseline-50k-r1`, `builds/INTB` @ `a8add8f3`): **1981.8 s**, masked 0.143 **3.639 Å**, 0.5 4.206 Å, unmasked 4.182 Å. Orders 2→6; order 6 (it17–19) image size 192, median pmax 0.10, median nsig 21–24 (p90 49–55), E-step 161–171 s; final joined iteration (box 256) ~287 s. Checkpoints it015–it018 (optimiser STAR + half maps) kept as the replay trunk for `runs/TRPV5P/replay.sh` (`CKPT=17` order-6 replay, `CKPT=18 FINAL=1` final iteration).
- **Gates:** `tools/fsc_metrics.py --gate baseline-50k-r1/run <cand>/run` (POL-GATES).
