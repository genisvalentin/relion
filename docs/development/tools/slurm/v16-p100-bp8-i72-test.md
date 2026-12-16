# P100: two separate v16 A/B tests

| Test | Binary | Control | Candidate |
|---|---|---|---|
| Other-body subtraction FFT/mask | Existing CUDA v16 | `RELION_I72_GPU=1 RELION_I72_DEV=0` | `RELION_I72_GPU=1 RELION_I72_DEV=1` |
| Inline BP8 backprojection | v16 + `relion-v16-pascal-bp8.patch` | `RELION_PASCAL_BP8=0 RELION_BP8=1` | `RELION_PASCAL_BP8=1 RELION_BP8=1` |

Use the same binary in both arms of each test. No new public release is needed. Stock v16 never launches BP8 on P100, even with `RELION_BP8=1`. The opt-in patch exposes only the inline variant on Pascal; BB7 remains off, the `BP8_CAP_PAIRS` guard still applies, and the default is unchanged.

## 1. I72: run with your existing v16 binary

1. Use an **early, unjoined multi-body continuation**, after multi-body refinement has already started, while other-body subtraction is active. Take a `run_itNNN_optimiser.star` checkpoint from the actual cluster project, where the half maps, body masks, and particle stacks are reachable. For example, if your checkpoint is `run_it006_optimiser.star`, add `--auto_iter_max 7` to measure one pass in auto-refine. Do not use the single-body `job077` or the final joined pass for this test.
2. Clone the same Slurm command twice. Keep the multibody masks, reconstruction flags (including `--reconstruct_subtracted_bodies` if originally used), MPI/GPU mapping, CPU binding, scratch policy, and sampling unchanged. Give each arm its own `--o` prefix. In the batch script before the launcher, set `export RELION_I72_GPU=1 RELION_I72_DEV=0` for A and `export RELION_I72_GPU=1 RELION_I72_DEV=1` for B. Leave BP8 at stock settings.
3. In the candidate `run.err`, look for `I72_DEV tails`; `I72_DEV host_tails` indicates a host fallback. If no device-tail message appears, don't interpret that timing as a device-path measurement. Unsupported shapes, odd Zernike terms, multiple MTFs, or failed FFT-plan/mask setup can force fallback. Optionally use `RELION_I72_DEV=2` on a small compatible smoke case for host/device parity (`I72_DEV_CHECK`); **do not time mode 2** because it runs both paths.

## 2. BP8: build a separate diagnostic binary

Apply the adjacent patch to clean v16 (`8f018c20d92e7fe0c6af5e0f30de6bcd22a021cc`). Use the CUDA, host compiler, and MPI modules from the working v16 P100 build, and carry over any site-specific dependency flags. The toolkit must still support `sm_60` (CUDA 13 does not). The following example uses a separate source and build directory and keeps Pascal FP32 GEMM built in, as in `job077`:

```bash
# Run against a clone with the v16 commit. Set these paths first.
stable=/path/to/relion-git-clone
patch=/absolute/path/to/relion-v16-pascal-bp8.patch
src="$PWD/v16-pascal-bp8-src"
build="$PWD/v16-pascal-bp8-build"
: "${CUDA_HOME:?Set CUDA_HOME to the toolkit used for your P100 v16 build}"

git -C "$stable" worktree add --detach "$src" 8f018c20d92e7fe0c6af5e0f30de6bcd22a021cc
git -C "$src" apply --check "$patch" && git -C "$src" apply "$patch"
cmake -S "$src" -B "$build" -DCMAKE_BUILD_TYPE=Release \
  -DCUDAToolkit_ROOT="$CUDA_HOME" -DCMAKE_CUDA_COMPILER="$CUDA_HOME/bin/nvcc" \
  -DCUDA_ARCH=60 -DRELION_NATIVE_ARCH_VALUE=haswell -DPASCAL_FP32_GEMM=ON \
  -DGUI=OFF -DFETCH_WEIGHTS=OFF
cmake --build "$build" --target refine_mpi --parallel 8
sha256sum "$patch" "$build/bin/relion_refine_mpi"
"$CUDA_HOME/bin/cuobjdump" --list-elf "$build/bin/relion_refine_mpi" | grep sm_60
```

For an unpacked v16 tarball, apply the patch in a separate unpacked copy using the same `git -C "$src" apply` calls; no Git metadata is needed for that. Use `PASCAL_FP32_GEMM=OFF` only if matching a baseline built without it; keep it fixed between arms. The build target is `refine_mpi`; the executable is `bin/relion_refine_mpi`. No GUI install is needed.

1. **Replay `job077` iteration 24 first.** Run from the original cluster project directory, not the copy here without maps. Reuse the job's exclusive single-node, four-P100 allocation and module setup. Use the continuation command below in place of the old fresh-start command: do **not** carry over the original sampling overrides or `--pipeline_control`. Let the checkpoint restore the late sampling. Check both logs for iteration 24, local searches at `Angular step= 0.117188 degrees` (HEALPix order 8 in the sampling STAR), and `coarse=564 fine=564`.

```bash
# Inside each batch script after loading the same modules.
# Set BIN to the patched relion_refine_mpi, OUT to a fresh per-arm
# output prefix, and SCRATCH to per-job local scratch of the same type.
export RELION_I72_DEV=0 RELION_BP8=1
export RELION_PASCAL_BP8=0  # change only this to 1 for the candidate
unset RELION_TEST_REPLAY_FINAL
mkdir -p "$(dirname "$OUT")" "$SCRATCH"
srun --mpi=pmi2 --nodes=1 --ntasks=5 "$BIN" \
  --continue Refine3D/job077/run_it023_optimiser.star --auto_iter_max 24 \
  --o "$OUT" --j 7 --pool 3 --gpu "" --scratch_dir "$SCRATCH" \
  --dont_combine_weights_via_disc --solvent_correct_fsc
```

2. Do not turn on BP8 dump/profiling options in the timing runs. A should not log `PASCAL_BP8 inline engaged`; B must log it and complete without CUDA errors. A marker proves at least one eligible call, not that every call used BP8. If there is no marker in B, inspect dispatch/geometry, not speed.
3. Optionally test the actual **joined** bottleneck separately after the first A/B: use `run_it025_optimiser.star`, `--auto_iter_max 26`, and replace the `unset` with `export RELION_TEST_REPLAY_FINAL=1` in **both** arms. That test hook restores one convergence flag on restart; verify the final join and `coarse=600 fine=600` in both logs. Don't use the hook for the iteration-24 test.

### Global fine-pass replay (same BP8 build)

BP8 is used by weighted-sum backprojection **after** fine scoring, not by fine `diff2`. The dispatcher does not check global versus local search. The A2 batched coarse scorer and the ordinary path both reach the same weighted-sum code. Keep the original A2/GEMM setting fixed; don't set `RELION_BP_IMPL=orig` or `0` (both bypass tiled backprojection/BP8).

Use the BP8 launch above, changing only the checkpoint/iteration and the per-arm output/scratch:

| Purpose | Checkpoint under `Refine3D/job077` | Bound | Match in both logs |
|---|---|---|---|
| First check: broader global posterior | `run_it001_optimiser.star` | `--auto_iter_max 2` | Local searches `false`, order 2, `coarse=34 fine=172` |
| Second check: longer global iteration, larger fine window | `run_it009_optimiser.star` | `--auto_iter_max 10` | Local searches `false`, order 3, `coarse=68 fine=490` |

The sampling STARs imply 84 and 148 fine translations respectively, both below the 512-pair safety limit. The usual tiled orientation limit also applies. Verify the BP8 stderr marker in the enabled arm; it does not quantify what fraction of calls use BP8. An untimed CUDA profile, if needed, can separate `backproject3D_bp8`/`backproject3D_tiled` from fine `diff2` and weighted averaging. Do not change search settings to force engagement.

## Record and clean up

For `job077` iteration 24, [job077-bp8-ab.sbatch](job077-bp8-ab.sbatch) runs both arms on one node. Create `Refine3D/bp8` before `sbatch`. It stages scratch in the first arm and reuses it in the second, so compare expectation times, not total step times. Reverse the order with `sbatch --export=ALL,BP8_FIRST=on job077-bp8-ab.sbatch` if caching or run order could explain the result.

Use the same node type (ideally the same node), nonconcurrent arms, same inputs, I/O policy and other environment flags. Collect expectation elapsed from `run.out` and total wall time from `sacct` or `time -p` in the batch script. Save both `run.out`/`run.err`, the submitted command, and the binary checksum. If the difference is small, repeat in reverse order to check cache and node variance. Check completion and matched sampling before comparing times. One-pass timings are a screen, not final-map qualification. Before adopting either optimization, do a matched full continuation and check corrected masked FSC crossings at 0.143 and 0.5 (each within 0.10 Å of control, per body where applicable). Once results are recorded, delete test scratch and large temporary outputs you no longer need; don't remove the production checkpoint.
