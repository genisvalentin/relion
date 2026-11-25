# A2b — review fixes for A2 slice 1 (batched global coarse SGEMM, RELION_A2_BATCH=B)

Branch `wp/A2-batch` (worktree `src/wt/A2`). Starting point 6084e0bc (tested code 948398e6).
- Merged `wp/I57-d2c-stride` (42ead9c5) first: merge commit 236f58e0.
- Code commit: **467e93ac** (all fixes). **70670223** adds one preprocessor alternative: the allocator leak check can be enabled with `-DRELION_ALLOCATOR_LEAK_CHECK`. Harness commits follow, up to **10779a6d**.
- `git diff 467e93ac 10779a6d -- src CMakeLists.txt`: 2 lines (that `#if`). The rebuilt `builds/A2b` executables are byte-identical to the 467e93ac build, so every result below applies to 10779a6d.

Builds (receipts are in each `source.sha` / `executables.sha256`):

| build | config | source | relion_refine sha256 | relion_refine_mpi sha256 |
|---|---|---|---|---|
| builds/A2b | Benchmarking, CUDA 13.2, sm_89, A2 compiled in | 10779a6d (= 467e93ac binaries) | 4108b743… | b9d9f4fb… |
| builds/A2b-off | same, `-DA2_BATCH=OFF` | 4435a7ab (src = 467e93ac) | 4e391c89… | dd33cce6… |
| builds/A2b-diag | Benchmarking + `CustomAllocMemGuards=ON` + `-DRELION_ALLOCATOR_LEAK_CHECK` | 10779a6d | d998872d… | 70b4da62… |
| builds/A2b-diag-debugcuda | RelWithDebInfo (DEBUG_CUDA) + MemGuards | 4435a7ab | — | — |
| builds/A2b-dpacc | DoublePrec_ACC=ON (configure + preprocessing only, see item 6) | 4435a7ab | — | — |

Controls:
- `builds/INT3` (opt/int3 @ 4e887dad).
- `builds/I57` (42ead9c5 = INT3 + stride fix). This is the multi-class control, because INT3 faults there; see (d).

Setup for every run unless noted:
- L2 regimes, sub1000, j4, laptop RTX 2000 Ada 8 GB.
- Run under the build/bench lock plus `gpu_lock.sh`.
- Harness: `tests/a2b_validate.sh <phase>`, which uses `tests/a2_runs.sh`.
- Parity scoring: `tests/a2_score.py` with `fixtures/thresholds_pad1.json` exact_thresholds. RG3 has no entry there, so its runs are scored against the G3 thresholds.
- Counters: `tests/a2b_stats.py`, which sums the per-process `A2_STATS` lines.

## What changed, per finding

1. **Short assignments** (`ml_optimiser.cpp`):
   - The block is `max(1, min(B, ceil(n / nr_threads), n))`. It can never exceed the assignment, and short assignments are spread over all threads.
2. **grid.y = O**:
   - `build_proj_kernel` now runs on a 1D grid over (orientation, 128-pixel chunk).
   - It is launched in orientation chunks (`RELION_A2_PROJ_CHUNK`, default 16384, capped so that grid.x ≤ INT_MAX).
   - `geometryOk()` rejects any 32-bit cuBLAS/index overflow (O·2P, O·N, 2P·N > INT_MAX) before allocating. The fallback is counted as `fallback.geometry`.
3. **Memory**:
   - Stage A is split into `stageAPrepare` (host work and exact buffer sizes) and `stageAAlloc` (dense device buffers).
   - Admission control: before member k > 0 is allocated, `CudaCustomAllocator::canServe(bytes, nAllocs, RELION_A2_STAGE_KEEP_FREE_MB = 256)` checks total and largest-contiguous free space.
   - If the check fails, the sub-block is closed (stages B and C, then release) and the prepared member opens the next sub-block. Nothing is recomputed. Counted as `admission_splits` / `subblocks`.
   - Coarse-only inputs (d2c scratch, Fimg, trans, corr) are freed right after stage B.
   - `allWeights` is freed after the min, and the device `Mweight` after the coarse weight conversion. This matches production lifetimes, so coarse buffers no longer survive into fine scoring.
   - Optional buffers still come from `tryAlloc` with fallback.
4. **Multiclass scratch**:
   - The I57 merge rounds `d2c_tiled::scratchFloats` to 16 B.
   - A2 computes its per-class stride only through `m.d2c_per_class = d2c_tiled::scratchFloats(T, P)`. Stage A, stage B, the production fallback and the rescoring kernel all use it.
5. **Deferred-free race**:
   - New `CudaCustomAllocator::deferFree(alloc, stream, keepRecorded)` records the event and sets `freeWhenReady` under the allocator mutex.
   - Callers switched to it:
     - the A2 `Workspace`;
     - `AccPtr::freeDevice` (CUDA branch; `keepRecorded = true` keeps the old "record only if none" semantics);
     - the 6 cub wrappers in `cuda_utils_cub.cuh`;
     - `cuda_sigfinal.cuh`.
   - No unlocked `markReadyEvent(); doFreeWhenReady()` pair is left in the CUDA code. The HIP copies were not touched.
6. **DoublePrec_ACC**:
   - A2 compiles only when `A2_COMPILED` holds: `RELION_A2_BATCH_ENABLED && !ACC_DOUBLE_PRECISION && CUDART_VERSION >= 11010`.
   - CMake defines `RELION_A2_BATCH_ENABLED` only when DoublePrec_ACC=OFF, CUDA ≥ 11.1, CUDA::cublas exists and `-DA2_BATCH` is ON.
   - Otherwise `batchSize()` returns 0, `ml_optimiser.cpp` keeps block size 1, and the release functions are empty stubs.
7. **Allocator diagnostics**:
   - `tryAlloc` and `alloc` now share `_alloc(size, fatal, keepFree)`, including MEMGUARD guard bytes and the activity dump.
   - `MlDeviceBundle::a2ReleaseCache()` is called explicitly in `ml_optimiser.cpp` and `ml_optimiser_mpi.cpp`, before the allocator drain and leak check. It is idempotent; the destructor call becomes a no-op.
   - The leak check can be compiled alone with `-DRELION_ALLOCATOR_LEAK_CHECK`.
8. **Teardown**:
   - `a2ReleaseCache` and `a2ReleaseThread` select the owning device (the bundle's `device_id`, or the device recorded in ThreadState) and `HANDLE_ERROR` the `cudaDeviceSynchronize`.
   - A non-success `cublasDestroy` status is reported. The previous device is restored afterwards.
9. **Stage-A validation**:
   - `doBlock` applies production's `adaptive_oversampling == 0 && (do_firstiter_cc || do_always_cc)` REPORT_ERROR before any dispatch.
10. **Expanded-form cancellation**:
    - **Bound.** For every GEMM-scored entry, `combine_kernel` computes the entry's rounding bound `E = 1.01·u·[(4P+11)(R+I) + 3·seed]`, with u = 2⁻²⁴. Derivation (in `a2_batch.cuh`), valid for any summation order with `CUBLAS_COMPUTE_32F` (no TF32):
      - X: γ_{2P+1}·sqrt(R·I);
      - R: γ_{P+3}·R;
      - I: γ_{P+1}·I;
      - combine: γ₃·(seed + 2(R+I));
      - with 2·sqrt(R·I) ≤ R+I, this sums to the expression above.
    - **Minimum.** It folds min(v + E) per member into `ubound`.
    - **Selection.** `rescore_select_kernel` lists every entry with `v − E ≤ min(v+E) + RELION_A2_RESCORE_WINDOW` (default 0), or `v < seed`. The second case is a negative expanded remainder, or NaN.
    - **Rescoring.** `rescore_kernel` (one warp per entry) recomputes those entries with the v3 direct-form arithmetic, `seed + Σ (fp·proj − img_t)²`, from Proj, fp and img_t.
    - **No host sync.** The count is read on the device. If more than `RELION_A2_RESCORE_CAP` (16384) entries are selected, the whole slice is rescored.
    - **No clamping.** Values are never clamped. Negative remainders are counted as `rescore.negative`.
    - `RELION_A2_RESCORE=0` turns it off (diagnostics).
    - The selection is exact for the argmin under the bound: an unselected entry cannot be the true minimum. The reviewer's 1-pixel 4097 counterexample has E ≈ 26 > the gap, so both of its entries would be rescored.
11. **Build compatibility**:
    - cuBLAS is linked only when `RELION_A2_BATCH_ENABLED` is set (`src/apps/CMakeLists.txt`).
    - The CUDA ≥ 11.1 check in CMake and the `CUDART_VERSION` guard keep the original-only path when cuBLAS cannot be used.
12. **Counters**:
    - With B > 1, length-1 task blocks are counted as `particles_singleton_v3`.
    - `particles_total = batched + v3_in_block + full_fallback + singleton_v3`, so coverage is stated exactly. Every run below sums to its particle count.
    - Also new: `class_slices{gemm,v3}`, `members{total,multiclass}`, `admission_splits`, `subblocks`, `fallback.geometry`, and the rescore counters.

## (a) Build
`tests/a2b_build.sh` (lock held, receipt written inside the lock, clean tree required).
- Log: "A2 batched coarse scorer compiled in".
- nvcc host `-O3` is present.
- `relion_refine` links libcublas and libcublasLt.

## (b) Parity at B=8 and B=0 vs builds/INT3 (runs/A2b/parity, 2 reps per arm; head-vs-head floor in parity_hh)

| regime | arm | ang p95 / max (°) | shift max (Å) | abs Δpmax max | abs ΔLL max | nr-sig ratio | map FSC min | verdict |
|---|---|---|---|---|---|---|---|---|
| G3 | B=8 | 0 / 0 | 0 | 1.21e-04 | 4.88e-04 | 1/1 | 1.0000000 | PASS |
| G2 | B=8 | 0 / 0 | 0 | 3.00e-05 | 1.09e-04 | 1/1 | 1.0000000 | PASS |
| L4 | B=8 | 0 / 0 | 0 | 2.02e-04 | 9.77e-04 | 1/1 | 1.0000000 | PASS |
| L5 | B=8 | 0 / 0 | 0 | 2.44e-04 | 0 | 1/1 | 1.0000000 | PASS |
| G3 / G2 / L4 / L5 | B=0 | 0 / 0 | 0 | 1.22e-04 / 5.80e-05 / 1.21e-04 / 2.72e-04 | 4.88e-04 / 9.1e-05 / 4.89e-04 / 0.1 | 1/1 | 1.0000000 | PASS (all) |
| G3 / G2 / L4 / L5 | head r1 vs head r2 | 0 / 0 | 0 | 1.21e-04 / 5.70e-05 / 1.48e-04 / 4.08e-04 | 4.72e-04 / 9.7e-05 / 9.76e-04 / 0.1 | 1/1 | 1.0000000 | (floor) |

B=0 column compare, `tests/a2_colcmp.py`. All pose, shift, class and nr-sig columns are byte-identical.

| regime | head r1 vs head r2 | head vs B=0 (r1) | head vs B=0 (r2) |
|---|---|---|---|
| G3 | Norm 3, LL 323, MVP 293 | Norm 4, LL 309, MVP 284 | Norm 2, LL 321, MVP 278 |
| G2 | Norm 6, LL 664, MVP 568 | Norm 4, LL 669, MVP 595 | Norm 8, LL 659, MVP 575 |
| L4 | Norm 6, LL 188, MVP 125 | Norm 3, LL 199, MVP 132 | Norm 3, LL 173, MVP 126 |
| L5 | Norm 3, LL 3, MVP 91 | Norm 4, LL 3, MVP 77 | Norm 5, LL 2, MVP 90 |

Batched coverage at B=8: G3 1000/1000 particles batched; L4 and L5 have block size 1 (local search).

## (c) Short tails (runs/A2b/tails; inputs are the first N particles of sub1000, `tests/a2b_make_inputs.py`)

- **Pre-fix build fails.** builds/A2 (948398e6), B=8, MPI n=3 j1 sub997 (final assignment 7): `nTasks= 7 bSize= 8 … ERROR: nTasks and bSize should be > 0, also bSize <= nTasks`, exit 1.
- **A2b completes every case.** All runs exit 0. Every particle is counted, and every case passes parity vs INT3 on the same subset (`tails/parity.txt`).

| run | final assignment n → blocks | exit | batched / singleton | parity vs head (abs Δpmax, abs ΔLL) |
|---|---|---|---|---|
| MPI n3 j1 sub991 | 1 → 1 (singleton) | 0 | 990 / 1 | PASS (1.16e-4, 3.4e-4) |
| MPI n3 j1 sub997 | 7 = B−1 → 7 | 0 | 997 / 0 | PASS (1.53e-4, 4.9e-4) |
| MPI n3 j1 sub998 | 8 = B → 8 | 0 | 998 / 0 | PASS (1.37e-4, 2.6e-4) |
| MPI n3 j1 sub999 | 9 = B+1 → 8+1 | 0 | 998 / 1 | PASS (1.13e-4, 4.6e-4) |
| MPI n3 j4 sub961 | 1 → 1 | 0 | 960 / 1 | PASS |
| MPI n3 j4 sub967 | 7 → 2,2,2,1 | 0 | 966 / 1 | PASS |
| MPI n3 j4 sub968 | 8 → 2×4 | 0 | 968 / 0 | PASS |
| MPI n3 j4 sub969 | 9 → 3×3 | 0 | 969 / 0 | PASS |
| serial j4 sub961 / sub969 | 1 / 9 | 0 / 0 | 960+1 / 969 | PASS / PASS |

## (d) Classes (runs/A2b/classes)

- **`--K 2` / `--K 3`.** Iteration 1 uses random seed classes, so each particle scores one class.
- **Multi-ref STAR.** To get every class active per particle, `--ref` was a STAR with 2 or 3 references (`tests/regimes/G3ref.sh`; copies of the L2 reference).
- **INT3 faults with 2 active classes**: `KERNEL_ERROR: misaligned address … acc_ml_optimiser_impl.h:450`, segfault (classes_int3_attempt/refK2). This is the I57 bug at T=21, P=1860. Control for these runs is therefore builds/I57.

| run | control | B=8: class slices GEMM / v3; members with >1 active class | B=8 parity | B=0 parity |
|---|---|---|---|---|
| --K 2 | INT3 | 992 / 8; 0 of 1000 | PASS (1.21e-4, 4.88e-4) | PASS |
| --K 3 | INT3 | 941 / 59; 0 of 1000 | PASS (1.22e-4, 4.89e-4) | PASS |
| STAR K=2 | I57 | 2000 / 0; **1000 of 1000** (2 projection matrices) | PASS (3.1e-5, 4.85e-4); 1 particle NrOfSignificantSamples 5↔6 (ratio 1.2) | PASS |
| STAR K=3 | I57 | 3000 / 0; **1000 of 1000** (3 matrices) | PASS (4.2e-5, 4.68e-4) | PASS |

- In the STAR runs ClassNumber is byte-identical to the control. The two classes are identical maps, so class choice is a near-tie.
- The single NrOfSignificantSamples change is in the K=2 B=8 arm only.

## (e) Constrained memory, MPI n=3 j4, `--free_gpu_memory 1900` (runs/A2b/mem)

The per-follower allocator is about 1.20 GB (A2_PROJ: allocator_total = 1203684608), and the projection matrix is 823 MB. All runs exit 0, the leader/followers print no allocator error, and all pass parity vs INT3 under the same flags.

| arm | batched / v3 | how the fallback happened | parity |
|---|---|---|---|
| B=8 (default keep-free 1 GB) | 0 / 1000 | thread workspace `tryAlloc` refused → logged "cuBLAS handle/workspace setup failed" once per follower; production kernel | PASS |
| B=8, KEEP_FREE_MB=16 | 971 / 29 | matrix fits (216 MB free after build); **133 admission splits**, 258 sub-blocks; 29 single-member groups on v3 | PASS |
| B=8, KEEP_FREE_MB=16, STAGE_KEEP_FREE_MB=300 | 767 / 233 | 368 admission splits, 493 sub-blocks | PASS |
| B=8, STAGE_KEEP_FREE_MB=100000 (forced) | 0 / 1000 | 875 splits, every sub-block a single member → v3 | PASS |

## (f) Rescoring statistics and timing

**Rescoring** (runs/A2b/rescore, B=8, 1000 particles, O·T = 36864·21 per particle and class):

| regime | entries scored by GEMM | rescored (default) | per particle | overflow members | negative remainders |
|---|---|---|---|---|---|
| G3 | 774,144,000 | 1,197 (1.55e-6) | 1.20 | 0 | 0 |
| RG3 | 774,144,000 | 1,166 (1.51e-6) | 1.17 | 0 | 0 |
| G3 STAR K=3 | 2,322,432,000 | 3,591 | 3.59 (1.2 per class) | 0 | 0 |

- With `RESCORE_CAP=1`, 175 of 1000 G3 members (138 of 1000 RG3) selected more than one entry.
- Extreme modes pass parity vs INT3 (rescore/parity.txt):
  - off: G3 1.21e-4 / RG3 1.75e-4;
  - all entries rescored through the overflow path (direct form everywhere): 8.0e-5 / 2.03e-4;
  - cap 1: 1.21e-4 / 2.03e-4.
- **Cost:**
  - The E-step difference between rescoring on and off is not resolvable with 3 repeats: G3 −6.6%, RG3 +3.2%, opposite signs, inside the ±0.2 s spread.
  - From the all-entries run, the direct-form kernel costs (42.55 − 3.07 s) / 774M ≈ 51 ns per entry. The default ~1,200 entries per run therefore cost about 0.06 ms of kernel time. This is derived, not separately timed.
  - The other cost is 2 extra small launches per member and class.

**Timing** (runs/A2b/timing): 3 interleaved repeats, order reversed per repeat. Loadavg 0.7–2.3. G3 ran at 2160 MHz; RG3 ran power-capped at 1455 MHz (reason 0x24) in every arm.

| regime | arm | expectation s median (min–max) | WALL s median (min–max) | ΔE vs head | ΔWALL |
|---|---|---|---|---|---|
| G3 | head (INT3) | 4.556 (4.535–4.556) | 7.661 (7.558–7.685) | — | — |
| G3 | A2b B=8 | 2.938 (2.828–3.003) | 6.086 (5.978–6.109) | −35.5% | −20.6% |
| G3 | A2b B=8, rescoring off | 3.144 (2.963–3.174) | 6.259 | −31.0% | −18.3% |
| G3 | pre-fix A2 B=8 (948398e6) | 3.000 (2.931–3.188) | 6.122 | −34.2% | −20.1% |
| RG3 | head (INT3) | 3.761 (3.758–3.815) | 10.229 (10.157–10.232) | — | — |
| RG3 | A2b B=8 | 2.825 (2.748–2.912) | 9.296 (9.270–9.447) | −24.9% | −9.1% |
| RG3 | A2b B=8, rescoring off | 2.737 (2.713–2.856) | 9.218 | −27.2% | −9.9% |
| RG3 | pre-fix A2 B=8 | 2.850 (2.786–2.875) | 9.332 | −24.2% | −8.8% |

The gain is retained: A2b and the pre-fix A2 are within the repeat spread of each other on both regimes.

## Other tests

- **Projection chunking** (runs/A2b/chunk): `RELION_A2_PROJ_CHUNK=1000` gives 37 launches vs 3, with an identical content hash of [Proj | Q] (3633f917036ecfab).
- **Compute Sanitizer memcheck** (runs/A2b/sanitize, sub200, `--j 1`): **0 errors** in four cases:
  - G3 B=8 with 1000-orientation chunks;
  - G3 B=8 with `RESCORE_CAP=1` (36 overflow members, 27.9M entries rescored);
  - G2 B=8;
  - STAR K=3 B=8.
- **Sanitizer at `--j 4` stalls for both builds.** Both builds/INT3 and A2b stall at the first expectation (all threads in futex wait, 0% GPU, killed at 300 s). So the multi-threaded path is not sanitizer-checked, and ThreadSanitizer does not run in this container.
- **Allocator diagnostics build** (builds/A2b-diag: leak check after every expectation plus MemGuard guard bytes), runs/A2b/diag and diag_mpi:
  - G3 B=8 serial, G3 B=0 serial and G3 B=8 MPI n=3 all exit 0.
  - No "Non-zero allocation count" and no "CORRUPTED BYTE GUARDS" reports.
  - Matrices were built and released (proj_builds=1 per process; 1000 batched).
  - **No negative control was run**, i.e. the check was not shown to fire when the cache is *not* released.
  - The RelWithDebInfo/DEBUG_CUDA build cannot run G3 even at B=0. It fails with `DEBUG ERROR: deviceAlloc called with size == 0` in production code before the expectation (runs/A2b/diag_debugcuda). This is pre-existing and not A2.
- **A2 compiled out** (runs/A2b/off): builds/A2b-off with RELION_A2_BATCH=8 completes with no A2_STATS line (E-step 4.53 s, head-like). The binary has no libcublas.
- **Compile guards** (runs/A2b/compile_guards/README.md): checked on preprocessed output.
  - With `-DACC_DOUBLE_PRECISION` (even with RELION_A2_BATCH_ENABLED forced on), cuda_ml_optimiser.cu contains no doBlock, cublasGemmEx or rescore_kernel, only the stub release functions.
  - ml_optimiser.cpp then has no A2 block-size code.
  - A full DoublePrec_ACC build fails on this tree in `acc_projector_impl.h` (mdlReal/mdlImag undefined), which A2 does not touch.
  - The CUDART_VERSION < 11010 branch was not exercised (only CUDA 13.2 is installed).
- **Item 9** (runs/A2b/cc): iteration 1 with `--firstiter_cc`, then `--continue --oversampling 0`.
  - INT3, A2b B=8 and pre-fix A2 all complete. `--continue` does not restore `do_firstiter_cc`, so production does not reject iteration 2 either. In iteration 2, A2b batched all 1000 particles; the CC iteration 1 counted as 1000 singletons.
  - The divergent configuration is therefore not reachable from the command line here. The fix is structural (identical check ahead of dispatch) and is not exercised by a failing case.

## Remaining risks

- **Admission is a heuristic.** `canServe` checks free space but reserves nothing. Concurrent threads (or the production fine pass) can still take the headroom between the check and the allocation. The 256 MB default was only tested on this fixture and box size; the fatal allocator is still the last resort.
- **Rescoring bound.** It is a worst-case bound that only makes the argmin exact. Non-rescored entries keep up to E of error, which shows up as weight error of order E for entries outside the window. On this data E is small enough that about 1.2 entries per particle class are rescored, and all parity metrics sit at the head-vs-head floor. A dataset with much larger R+I relative to the score gaps would rescore more. The overflow path is correct but slow (≈51 ns per entry).
- **Thread-safety coverage.** The multi-threaded path is untested by the sanitizer (stall at j4 for both builds), and TSan cannot run here. The deferFree change touches every CUDA AccPtr free; it passed all parity, MPI, memory and diagnostics runs above.
- **Untested hardware and configurations.**
  - O > 65535 is exercised only through forced chunking; no real finer-sampling run (healpix ≥ 4) was done. At G4 the projection matrix (~6.6 GB at P=1860) would exceed this GPU and fall back.
  - CUDA < 11.1 and real double-precision builds are unverified.
  - Only one GPU (sm_89 laptop part) was tested.
- **Unchanged since the first report.**
  - L2 pools are 40 particles. B=16 leaves threads idle.
  - All timing comes from single-iteration L2 runs; no full auto-refine (L3) was run with A2b.
- **Disk.** runs/A2b holds about 21 GB of per-run maps (`*.mrc`). The agent's deletion was blocked by a tool policy, so the maps can be pruned by hand; scoring is complete.
