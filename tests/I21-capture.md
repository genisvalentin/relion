# I21 integrated K1 coarse capture and replay

Opt-in capture of the integrated coarse diff2 call at `runDiff2KernelCoarse`,
on the K1 register-tiled path (`!do_CC`, 3D reference, 2D data, scratch present,
`RELION_D2C_IMPL > 0`, default 1). Capture-off costs one cached static check.

## Dispatch reproduced

`d2c_tiled::run` → `prepare` (prep kernel: translated, weighted images into scratch) →
`launchAll<EXPANDED = impl == 2>(cfg)`. Without `RELION_D2C_CFG` the config is
`T <= 9 ? 57 : 50` (v3 kernels: 50 = RO3 RT7 TO16 TT3 PC3 G8, 57 = RO3 RT3 TO16 TT3 PC3 G8,
384 threads). Split-K (`gridDim.y`) depends on SM count and occupancy unless
`RELION_D2C_KSPLIT` forces it; partial sums are `atomicAdd`ed into the seeded
`diff2s`, so float summation order (and therefore bitwise output) can vary
between runs. The capture records the resolved `cfg`, `ksplit`, `cps` and grid from
`d2c_tiled::lastLaunch()`; the replay forces the same `impl/cfg/ksplit` and checks
that the launch geometry is identical.

## Environment

| Variable | Meaning |
|---|---|
| `RELION_D2C_CAPTURE_DIR` | enable; output directory |
| `RELION_D2C_CAPTURE_MAX` | captured calls per rank (default 8) |
| `RELION_D2C_CAPTURE_SKIP` | skip first k eligible calls per rank |
| `RELION_D2C_CAPTURE_ITER` | only capture iteration i |
| `RELION_D2C_CAPTURE_BYTE_CAP` | bytes per rank (default 2 GiB) |
| `RELION_D2C_CAPTURE_SOURCE_SHA` | provenance string written to sidecars |

Eligible scope: one image per particle, one body, one active class. Other calls are
counted by reason in `rank<r>-summary.txt` (`cc`, `data3d`, `ref2d`, `no_scratch`,
`impl_off`, `dbg_mode`, `no_context`, `multi_image`, `multi_body`, `multi_class`,
`other_iteration`, `skipped`, `cap_calls`, `cap_bytes`, `not_handled`, `error`).

## Files

* `rank<r>-call<k>.bin` — `RLND2C01` container (`src/acc/acc_d2c_capture_format.h`):
  `meta`, `trans_x/y/z`, `corr`, `fimg_real/imag`, `eulers`, `seed` (pre-launch diff2s),
  `iorientclasses` (consumer mapping), `golden` (same-call post-launch diff2s).
  Every section carries an FNV-1a hash; files are written atomically.
* `model-<hash>.bin` — projector arrays (`mdl_real`, `mdl_imag`, K1 `mdl_cplx`), stored once per content hash.
* `rank<r>-call<k>.json` — provenance sidecar (iteration, particle, class, shapes, dispatch, source SHA).

## Replay contract (`tests/i21_replay.cu`)

Rebuilds the textures with AccProjector's descriptors and runs the worktree's
`d2c_tiled::run` `repeats` times from the seed. A replay passes when:

* the launch geometry (cfg, grid, threads, chunks per split) is identical to the capture;
* every value is finite and the argmin is identical in every repeat;
* every value, and every score-minus-minimum, is within the split-K reassociation
  bound `|Δ| ≤ ksplit · 2⁻²⁴ · |value|` (plus the same bound on the minimum for shifted scores).

Bitwise equality, max relative error and repeat-vs-repeat agreement are reported,
not required. Split-K partial sums are added with `atomicAdd`, so the kernel is not
bitwise reproducible against itself whenever `ksplit > 1`. The first contract
(1e-5 relative on scores and score-minus-minimum) was tighter than that intrinsic
reproducibility: L5 run-to-run differences reach 4e-5 on score-minus-minimum.

## Commands

    tests/i21_build.sh                                   # locked native build + receipts (runs/I21/build)
    tests/i21_capture_qualify.sh runs/I21/<campaign>     # locked GPU qualification (G3 serial, L5 MPI)
    tests/i21_replay_all.sh runs/I21/<campaign>          # re-score existing captures with the current replay
