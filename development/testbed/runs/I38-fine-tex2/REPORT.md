# I38: packed 3D texture for fine CUDA non-CC scoring

Commit: `7c0369960fa0b86c2eda5f9c53649c006decb072` (`wp/I38-fine-tex2`), based on `ac37b9d8`. Native CUDA 13.2, sm89.
Worktree: `/opt/relion-opt-tools/testbed/src/wt/I38-fine-tex2`.
Binary: `/opt/relion-opt-tools/testbed/builds/I38-fine-tex2/bin/relion_refine`.
Binary SHA-256: `8c7ef44ce0ff99f6b80a7cd6b824ae2b39481e38c3bb9bdda73bc5b4196a92c7`. It was built from the final production diff before the candidate commit; the final harness-only adjustment corrected fallback log matching.

`RELION_I38_FINE_TEX2=1` reuses a present K1 `mdlCplx` in the CUDA FP32 `<true,false,256,7>` fine non-CC specialization only. Unset or absent texture uses the separate fetches. K1 remains the sole allocator/uploader. No barriers or tiling changed.
`RELION_I38_FINE_TEX2_CHECK=1` is untimed: up to 32 eligible class/image launches per process and up to 1,048,576 scores per launch, copying the prior class slice on the launch stream and comparing the two real kernels bit-for-bit.

## Verified

- `smoke.log` and `smoke-memcheck.log`: 11 projection edge comparisons (sign, signed zero, radius truncation/rejection, fractional coordinates), 9 seeded fine scores; Compute Sanitizer memcheck reported zero errors.
- `sass-verification.txt`, `baseline.sass`, `fine-0.sass`, `fine-1.sass`: all 600 opt-out instructions identically encoded vs the `ac37b9d8` production kernel. Packed emits one two-channel fetch per sign path instead of two scalar fetches; the original fine coordinate contraction, truncation, centering and conjugation are retained.
- G3 sub200: 32 baseline-selected and 32 packed-selected live checks; 2112 and 2112 scores, respectively, with zero bit differences. Matched poses/shifts, significant counts and pad-1 output gates passed.
- L5 sub200: 32 baseline-selected and 32 packed-selected live checks; 1152 and 1152 scores, respectively, with zero bit differences. Matched poses/shifts, significant counts and pad-1 output gates passed.
- L5 sub200 missing packed texture (`RELION_D2C_TEX2=0` in both runs): fallback marker emitted, no packed diagnostic launch, and the matched pad-1 gate passed.
- G3/L5 sub1000: all six matched timing pairs passed the pad-1 output gates.

## Unprofiled timing, sub1000 / 1 process / j4 / pad 1

One warm-up per mode and three alternating AB/BA/AB pairs per regime. A=unset, B=packed. Negative means packed faster. Host load and GPU samples are in the per-run logs.

| Regime | Wall medians A/B (s) | Wall paired Δ (%) | Expectation medians A/B (s) | Expectation paired Δ (%) |
|---|---:|---|---:|---|
| G3 | 8.395/8.319 | -1.02, -1.16, +0.41 | 5.213/5.213 | +0.23, -0.52, -0.29 |
| L5 | 4.431/4.409 | -0.50, -1.10, +1.59 | 1.266/1.242 | -2.89, -2.45, +3.26 |

Pair signs are mixed. No repeatable wall-time improvement established; no isolated kernel duration measured. No full matched MPI L3 or corrected-masked FSC 0.143/0.5 crossing gates run, so no end-to-end claim or default change.

Artifacts: `parity.ETs1Ot/`, `timing.YGeKWc/`, `qualification-queue.log`, `build.log`, `native.txt`, `binary.sha256` here. Rerun from the worktree with `bash tests/qualify_i38_fine_tex2.sh all` (or `build`, `parity`, `timing`).
