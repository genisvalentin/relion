# ENV-2 — measurement & comparison tools for RELION 5 optimisation

Minimal, dependency-free tooling to compare two refinement runs and to time a
regime reproducibly. **Python 3 + NumPy only** (no `mrcfile`, `starfile`,
`pandas`, or GPU). Everything lives in this directory, which is persistent
(`/opt/relion-opt-tools/testbed/tools/`).

| file | purpose |
|---|---|
| `starfile_np.py` | read/write RELION STAR (multi-block, `loop_` + key-value), numeric columns as NumPy arrays |
| `mrc_np.py` | read/write MRC/CCP4 maps (modes 0,1,2,6,12=float16), pixel size from `cella/mx`, `nsymbt` aware |
| `euler_sym.py` | RELION ZYZ Euler convention, matrix↔angles, point-group operators, symmetry-aware angular distances |
| `compare_runs.py` | A-vs-B (and vs truth) pose/metadata comparison + map FSC → JSON + summary |
| `parse_timers.py` | parse the `-DTIMING` `Timer::printTimes` table → JSON; per-iteration wall clock |
| `run_regime.sh` | GPU-locked, warm-up + N repeats of a regime script; clocks logged; `result.json` |
| `report.py` | append one line to `_results/results.jsonl` + write a markdown report |
| `self_test.py` | end-to-end tests against the real benchmark dataset (19 checks) |
| `dummy_regime.sh` | trivial regime used to test `run_regime.sh --dry-run` without a GPU |

Test data (read-only) used throughout:
`/workspace/projects/RELION-opt/benchmark-dataset/PrecalculatedResults/Refine3D/job{019,025}`.

---

## starfile_np.py

```python
import starfile_np as sfp
sf = sfp.read_star("run_data.star")
sf.summarize()                       # data_optics loop: 1x10; data_particles loop: 4501x26
part = sf.block("data_particles").first_loop
rot  = part["rlnAngleRot"]           # float64 ndarray
name = part["rlnImageName"]          # object ndarray of str
lp   = sfp.StarLoop.from_arrays(["rlnAngleRot","rlnImageName"],
                                {"rlnAngleRot":[1.5], "rlnImageName":["a@b.mrcs"]})
sf.write_subset([0,1,2], "sub.star") # keeps the optics block unchanged
sfp.write_star(sf, "out.star")       # content-faithful round-trip
```

* Columns are addressed with or without the leading `_` (`part["rlnAngleRot"]`
  or `part["_rlnAngleRot"]`).
* Numeric columns become `int64`/`float64`; anything else is an object array of
  the original strings. Raw tokens are retained so a re-write preserves column
  order and values (verified: 4501×26 round-trip is exact).
* Handles `data_optics` + `data_particles`, multiple blocks, quoted values,
  and key-value blocks.

## mrc_np.py

```python
import mrc_np as mrc
data, hdr = mrc.read_mrc("run_half1_class001_unfil.mrc")   # (nz,ny,nx), native dtype
hdr.pixel_size        # cella[0]/mx  (1.244 A here)
mrc.write_mrc("out.mrc", data, pixel_size=1.244)           # float32, correct header
mrc.write_mrc("out16.mrc", data, pixel_size=1.244, mode=12) # float16
```

The 1024-byte header follows **RELION's `MRChead`** (`src/rwMRC.h`), which is the
CCP4/MRC map layout: `amin/amax/amean` at 76/80/84, `ispg` at 88, **`nsymbt` at
92**, `"MAP "` at 208, labels at 224. Data starts at `1024 + nsymbt`. Supported
modes: 0 (int8), 1 (int16), 2 (float32), 6 (uint16), 12 (float16). Byte order is
auto-detected.

## euler_sym.py

Exact NumPy ports of `euler.cpp` (`Euler_angles2matrix`, `Euler_matrix2angles`,
`Euler_apply_transf` = `L·E·R`), `transformations.cpp`
(`rotation3DMatrix`, `alignWithZ`) and `symmetries.cpp`
(`fill_symmetry_class` + `compute_subgroup`). Supported groups: `C1`, `Cn`,
`CI`, `CS`, `Cnv`, `Cnh`, `Dn`, `Dnv`, `Dnh`.

```python
import euler_sym as es
E = es.euler_to_matrix(rot, tilt, psi)          # scalars or arrays -> (3,3)/(N,3,3)
rot,tilt,psi = es.matrix_to_euler(E)            # exact inverse
ops = es.symmetry_operators("D2")               # [(L,R), ...] with identity first; len=4
d = es.angular_distance_geodesic(r1,t1,p1, r2,t2,p2, ops)   # degrees, min over ops
```

Two metrics, both minimised over the symmetry operators (RELION's convention:
operators are applied to the *second* pose as `E' = L·E·R`, as in
`HealpixSampling::calculateAngularDistance`):

* **geodesic** — rotation angle of `E1ᵀ (L E2 R)` = `arccos((tr−1)/2)`.
* **relion-axes** — RELION's own metric: mean over the 3 rows of
  `arccos(row_i(E1)·row_i(E2'))`.

Values below `1e-4°` are snapped to 0 (arccos near 1 amplifies float64 noise).

## compare_runs.py

```
compare_runs.py A.star B.star [--truth T.star] [--sym C1|Cn|D2|Dn]
                [--mapA A.mrc --mapB B.mrc] [--json out.json] [--pixel-size PX]
```

Particles are matched by `rlnImageName` (order-independent). Per particle it
reports the symmetry-aware angular distance (geodesic + relion-axes), the shift
difference `|Δorigin|` in Å (`rlnOriginXAngst/YAngst`, falling back to
`rlnOriginX/Y × pixel size`), `ΔrlnMaxValueProbDistribution`, the ratio
`rlnNrOfSignificantSamples` (B/A) and `ΔrlnLogLikeliContribution`. Summary stats
per quantity: median, mean, p95, max, and (angles) fraction above 1/2/5/10°.
With `--mapA/--mapB` it computes an unmasked shell-wise FSC (rFFT, spherical
shells) and the resolution at FSC < 0.99 / 0.5 / 0.143, plus the maximum voxel
absolute and relative difference (`max|A−B| / max|A|`).

Output JSON layout:

```json
{
  "A": "...", "B": "...", "symmetry": "D2", "n_operators": 4,
  "A_vs_B": {
    "n_matched": 4501,
    "angdist_geodesic_deg": {"n","median","mean","p95","max","min","std",
                             "frac_gt_1deg","frac_gt_2deg","frac_gt_5deg","frac_gt_10deg"},
    "angdist_axes_deg": {...},
    "shift_diff_angst": {...},
    "delta_maxValueProbDistribution": {...},
    "ratio_NrOfSignificantSamples": {...},
    "delta_LogLikeliContribution": {...}
  },
  "A_vs_truth": {...}, "B_vs_truth": {...},        // when --truth given
  "maps": {
    "shape": [256,256,256], "pixel_size": 1.244,
    "fsc": [...], "shells": [...],
    "resolution_099": {"shell","resolution_angstrom"},
    "resolution_05":  {...}, "resolution_0143": {...},
    "max_abs_diff": ..., "max_voxel_relative_difference": ...
  }
}
```

FSC resolution: shell `k` ↔ frequency `k/(N·pixel_size)` cycles/Å ⇒
resolution `N·pixel_size/k` Å; the reported value is the first shell (scanning
outward from k=1) where FSC drops below the threshold.

## parse_timers.py

```
parse_timers.py STDOUT_FILE [--json OUT.json] [--merge] [--total-tag expectation]
parse_timers.py --make-sample OUT.txt     # synthetic sample per the C++ code
```

Parses lines of the exact form produced by `Timer::printTimes` (src/time.cpp):

```
<tag padded/left to 35 chars>: <seconds> sec (<microsec> microsec/operation)
```

where `seconds = (times//1000)/1000.0` (millisecond granularity) and the per-op
field is integer `times//counts`. The parser keys off the trailing
`sec (...microsec/operation)` pattern, so tags containing colons (e.g.
`- EXP: metadata shuffling`) are handled. A `-DTIMING` build calls
`printTimes(false)` once per iteration and zeroes the counters afterwards, so
**each table is one iteration**. The tool returns the last table as the run
timers and the per-table total as `per_iteration_seconds`.

Output: `{"timers": {label: sec}, "microsec_per_operation": {...},
"n_tables": N, "per_iteration_seconds": [...], "per_iteration_total_tag": "..."}`.

## run_regime.sh

```
run_regime.sh INSTALL_PREFIX REGIME_SCRIPT TAG [REPEATS] [--repeats N] [--dry-run]
```

The regime script must use `$RELION_BIN` (=`INSTALL_PREFIX/bin`) and write to
`$OUTDIR`. The runner:

1. takes the GPU lock `flock /opt/relion-opt-tools/testbed/gpu.lock`;
2. unless `--dry-run`, **refuses to start** if `nvidia-smi` reports any other
   compute process (exit 3);
3. runs one warm-up (discarded) then `REPEATS` timed repeats (default 3);
4. logs `nvidia-smi clocks.sm,temperature.gpu,power.draw` every 500 ms to
   `<rundir>/gpu.csv` during each repeat;
5. captures stdout/stderr/wall time per repeat and runs `parse_timers.py`;
6. writes `result.json` with tag, git SHA (from `$SRC_DIR` if set), **median and
   IQR** of wall time and of every timer across repeats, plus GPU clock stats.

Run directories: `/opt/relion-opt-tools/testbed/runs/TAG/REGIME_NAME/repN`
(plus `.../warmup`). `result.json` lives at `.../runs/TAG/REGIME_NAME/result.json`.

`--dry-run` skips the GPU checks and clock logging (still takes the flock), so
the locking and JSON pipeline can be tested with `dummy_regime.sh` (sleep 1).

## report.py

```
report.py RESULT.json [--compare COMPARE.json] [--results-dir DIR] [--title "..."]
```

Appends **one JSON line** to `<results>/results.jsonl` and writes
`<results>/TAG__REGIME.md`. Default results dir:
`/workspace/projects/RELION-opt/RELION-CUDA-Audit/_results` (created if absent).

---

## Validation (measured on the real dataset, 2026-11-21)

```
python3 self_test.py        # 19/19 checks passed
```

* STAR round-trip of `job019/run_data.star`: 4501 particles × 26 columns, exact
  content; `data_optics` preserved; subset write keeps optics.
* Euler `angles→matrix→angles`: max matrix error `5.0e-16`.
* Applying a D2 operator to a pose → distance **0.00e+00°** under D2;
  the same pair under C1 is ~180° (symmetry matters).
* `compare_runs A A` → all zeros (angle 0, shift 0, Δpmax 0, ratio 1, Δloglik 0).
* **job019 vs job025, `--sym D2`**: angular distance median **0.368°**
  (mean 0.436, p95 0.792, max 13.45; frac>1° 3.2%); relion-axes median 0.286°;
  shift median 0.267 Å; Δpmax median 0.019; ratio NrSig median 1.00;
  Δloglik median 5.8.
* **job019 vs job025, `--sym C1`**: mean 3.844°, max 179.99°, frac>10° 2.0%
  — the D2 run places some particles on symmetry-equivalent orientations, so
  symmetry-aware comparison is required.
* **FSC, job019 half1 vs half2 unfil**: FSC<0.99 at 31.85 Å, FSC<0.5 at 7.41 Å,
  **FSC<0.143 at 3.884 Å**. RELION's own log reports the unmasked final
  resolution as **3.93165 Å** — agreement within 1.2%. (The 3.93 Å figure is the
  *unmasked* value; RELION notes masking gives a higher resolution.)
* FSC of a map with itself: exactly 1.0 at every shell; max relative diff 0.
* `parse_timers` on a synthetic sample: 2 tables, `expectation=111.162 s`,
  per-iteration `[114.428, 111.162]`. The formatter was checked byte-for-byte
  against a compiled C++ reproduction of the `printTimes` statement
  (including integer division: `556`, not `557`, microsec/operation).
* `run_regime.sh --dry-run`: warm-up + 3 repeats, wall median 1.023 s IQR
  0.015 s, timers parsed, `result.json` written. The busy-GPU refusal returns
  exit 3 when a competing compute process is present.

---

## Limitations / notes

* Angular distance: only the *second* pose is symmetrised (RELION convention),
  not the double coset. Degenerate cases (tilt 0/180°) follow RELION's
  `Euler_matrix2angles` branch exactly.
* FSC uses a simple spherical-shell binning of a full rFFT (`np.rint`, no
  interpolation or per-shell weighting beyond the voxel count); it matched
  RELION's unmasked number to ~1%, but is not bit-identical to RELION's
  `FourierShellCorrelation` routine. Masked FSC / phase-randomisation
  corrections are not implemented.
* MRC float16 is read via NumPy `float16` (mode 12). Complex MRC modes
  (3/4) are not supported (RELION rejects them for refinement too).
* `run_regime.sh` needs `nvidia-smi` for clock logging and the busy check;
  `--dry-run` needs neither.
* The timer parser assumes the single-table-per-iteration behaviour of
  `printTimes(false)`. If a build used `printTimes(true)`/cumulative output
  instead, use `--merge` or interpret `timers` accordingly.