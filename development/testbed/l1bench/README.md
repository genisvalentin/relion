# L1 real-input replay — initial CUDA coarse diff2 slice

This is the first working L1 slice, not yet a general replay of every RELION CUDA kernel. It captures the **first non-CC coarse diff2 call** in a single-GPU L2 run when `RELION_L1_CAPTURE_DIR` is set, then replays the exact `cuda_kernel_diff2_coarse<true,false,128,16,4>` kernel on the captured inputs.

Captured inputs: translation phase arrays, `corr_img`, particle Fourier image (real/imag), Euler matrices, and real/imag projector volume copied from the live CUDA texture arrays. Captured golden output: coarse diff2 values. `manifest.json` carries dimensions and projector/launch geometry. Binary arrays are float32 little-endian. Capture is intentionally opt-in and limited to one invocation per process; with the env var unset the kernel behavior is unchanged.

## Run a capture

From the testbed root, with the `wp/L1-capture` build:

```bash
export TMPDIR="$PWD/tmp" LD_LIBRARY_PATH="/opt/cuda/current/lib64:${LD_LIBRARY_PATH:-}"
export RELION_BIN="$PWD/builds/L1-bench/bin" NTHREADS=4
export RELION_L1_CAPTURE_DIR="$PWD/runs/L1/G3-capture"
mkdir -p "$RELION_L1_CAPTURE_DIR"
OUTDIR="$PWD/runs/L1/G3-l2" ./gpu_lock.sh bash fixtures/regimes/G3.sh
```

Use `L5.sh` and a distinct capture/output directory for local-search geometry. Do not reuse an existing capture directory: the writer fails rather than overwriting data. The testbed dataset remains read-only; only L2 output and capture files are written.

## Replay

```bash
LD_LIBRARY_PATH="/opt/cuda/current/lib64:${LD_LIBRARY_PATH:-}" \
  ./l1bench/replay_diff2.sh runs/L1/G3-capture/capture_0
```

The standalone harness compiles against the captured RELION build's generated include/flag files and invokes the same templated CUDA kernel. It checks relative per-output error against the saved RELION golden output; threshold is 1e-4 to accommodate FP32 atomic summation ordering. Both regime checks passed in the recorded run:

| fixture | orientations × translations | image size | max absolute difference | max relative difference | >1e-4 |
|---|---:|---:|---:|---:|---:|
| G3 | 36,864 × 21 | 1,860 | 0.0576172 | 4.14e-5 | 0 |
| L5 | 36 × 21 | 13,612 | 0.0351563 | 3.25e-6 | 0 |

These captures are local test artifacts under `runs/L1/`; they are not committed to source control. Repeatable commands/results and the source-side instrumentation live on branch `wp/L1-capture` in `src/wt/L1-capture`.

## Limits / next L1 slices

- CUDA only; 3D projector + 2D particle data; non-CC coarse diff2; one capture per process.
- Replay currently validates the RELION template geometry block=128, eulers/block=16, prefetch=4 and supports the orientation tail path.
- No fine diff2, convert-to-weights, backprojection/wavg or multi-class input replay yet. This first slice supports focused L1 kernel development; add stages as they are needed, not as a prerequisite to use this validated slice.
