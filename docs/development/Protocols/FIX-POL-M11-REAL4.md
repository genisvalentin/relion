# FIX-POL-M11-REAL4 — four real super-resolution movies, real reference

CPU-only Bayesian-polishing **motion fitting** fixture for [[POL-M11]]. Campaign root `/workspace/projects/RELION-opt/MotionRefine-speedup/m11` (`prepare_fixture.py`, `fixture/receipt.json`, `run_fit.py`, `compare.py`). The fixture root holds only symlinks into the user-supplied `/workspace/projects/RELION-opt/Polishing` inputs plus two generated files; inputs are never modified.

- Movies: `922206`, `922335`, `922371`, `932524` — native 8192×8192×40 8-bit stripped LZW TIFF (3 rows/strip, 2731 strips), 0.3995 Å/px, 1 e/Å²/frame, with their MotionCorr movie STARs (global + local model, ~350 hot pixels each). SHA-256 in `receipt.json`.
- Particles: `Refine3D/job045/run_data_test.star`, 133 particles (27/34/47/25 per movie), box 600 at 1.065333 Å/px (1600 movie px window). Full dataset: 23,465 movies, 537,058 particles (22.9/movie).
- Reference: `PostProcess/job046/postprocess.star` (2.83 Å), half maps 600³ and `MaskCreate/job043/mask.mrc`.
- Motion parameters: production job 681896 (`s_vel 0.936`, `s_div 8970`, `s_acc 2.025`) in `fixture/opt_params_all_groups.txt`.
- **Synthetic gain** (`MotionCorr/job007/gain.mrc`, `1 + 0.02·N(0,1)`, seed 11, no zeros): the real `gain.mrc` was not supplied. The gain costs one multiply per pixel; it is a performance proxy, not a scientific input.
- **Local deviation:** runs use `--pad 1`. At the production default (`--pad 2`, double) the projector pair is ≈26 GiB and does not fit the 24 GiB container limit. Padding changes only projector memory and interpolation, not the per-movie work measured here.

## Recipes and acceptance

- `run_fit.py BIN OUT J [args]`: fit + FCC only (no `--combine_frames`), timestamps stdout, records wall, peak RSS (fresh parent), `RELION_*` env and SHA-256 of tracks and FCC payloads (MRC header label skipped). The fit loop prints ` + M11 fit loop:` (wall, s/movie, L-BFGS evaluations) and ` + M11 fit phases` (s/movie per phase).
- `compare.py A B`: bitwise digests, max |Δtrack| (Å) and max relative ΔFCC.
- Exactness reference: stock (`64f92fac` + timers) at `--j 1`, `runs/ref-t0-j1`. Stock itself at `--j 14` differs from it by max |Δtrack| 1.94e-2 Å and ΔFCC 1.4e-3 (thread-order reductions and unordered `rand()` in defect repair) — the natural tolerance scale.
- Four movies cannot measure multi-worker steady-state throughput. `prepare_replicas.py 6` builds the replica variant: 24 symlinked movies (`*_rNN`), interleaved m1..m4 per replica, 798 particles, `run_data_rep6.star` / `corrected_micrographs_rep6.star`. `thr.sh BIN OUT "K:J ..."` runs it. The replicas have identical pixels, so they serve throughput only.
- Robustness variants: `*_missing` (movie absent) and `*_trunc` (TIFF truncated to 120 MiB; delete after use). `recomb_check.py` checks one-movie recombination parity against `builds/t0`, with fits seeded from `runs/ref-t0-j1`.
