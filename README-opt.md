# RELION optimization v20

v20 = v19 + a faster, deterministic **Bayesian polishing motion fit** and low-memory streaming for large super-resolution movies (POL-M05, POL-M09, POL-M10, POL-M11). Only the CPU polishing program `relion_motion_refine[_mpi]` changed. v19's per-node projector sharing, v18's leader-only transform, and all CUDA refinement and classification changes are retained unchanged. Every change is on by default where it applies and has a runtime opt-out. Sampling, padding and the motion model are unchanged.

## New in v20: fast deterministic polishing motion fit

**What changed.** Per-movie motion fitting (tracks + FCC, i.e. everything before `--combine_frames`) is restructured for 8-bit LZW TIFF movies:
- **Fused loader:** the frame-batched loader decodes strips in parallel and applies gain and defects in one pass. It extracts every particle×frame window in one dynamic loop, with persistent FFT plans and buffers, and all workers share one gain reference.
- **Single-precision transforms:** a pruned single-precision extraction FFT keeps only the Fourier crop. Normalisation and whitening are folded into per-particle factors. Correlation maps are single precision and cropped to 129² around the initial track, with an automatic full-map retry. FCC phase shifts are separable.
- **Concurrent movies:** `--mg_workers K` fits K movies at once in one process, so the read-only projectors are held once.

| Mode | How to select | Result |
|---|---|---|
| **Fast (default)** | nothing | **Bitwise identical for any `--j`, `--mg_workers`, MPI rank count, `--scratch_dir` staging and worker placement.** Tracks agree with stock within stock's own thread-order spread (≲ 2e-2 Å). |
| Exact | `RELION_M11_EXACT=1 RELION_M11_STOCK_RNG=1` | Bitwise identical to stock `--j 1` at any `--j`, within one process (forces one movie worker). |
| Stock loader and kernels | `RELION_M11_LOADER=0` | v19 fitting numerics (POL-M05 workers and cropped correlation maps remain available). |

- **Defect RNG:** defect pixels are repaired with a per-movie counter-based generator seeded from the movie name. Stock's `rand()` is not reproducible at `--j` > 1.
- **Fallback:** unsupported inputs (EER, MRC movies, IMOD 4-bit packed TIFF, Fourier upsampling) fall back to the stock loader automatically. A movie that cannot be read is skipped with the stock warning.
- **Zero-power particles:** a particle whose window has no signal power is excluded from the fit and reported. Stock writes NaN FCC maps for its micrograph.

**New options (motion fitting):**
- `--mg_workers K`: concurrent movies per process (default 1; `0` = auto).
- `--mg_bind auto|cores|off`: worker placement. `auto` binds each worker to one socket on homogeneous multi-socket nodes only; `cores` gives disjoint whole cores; `off` disables placement.
- `--cc_crop_radius R`: half-width of cropped correlation maps (`-1` = auto: 64 on the fast path).
- `--scratch_dir DIR`: opt-in node-local staging of movies; fitting copies are kept for recombination as space allows.
- `--sbs` is still accepted but no longer needed for memory.

**Recommended one-node run (2 × 10-core Haswell, 62 GB):** `relion_motion_refine --j 40 --mg_workers 4 ...` with the original science options, in a new output directory. Run frame recombination (`--combine_frames`) as a separate step on the same directory with `--only_do_unfinished`. For several nodes use `relion_motion_refine_mpi` with one rank per node and the same `--j`/`--mg_workers`.

**Memory (600 px, `--pad 2`, double):**
- Fixed: shared projector pair 25.96 GiB + ≈ 2.5 GiB.
- Per movie worker: up to ≈ 4 GiB, sized by the largest movie a worker has seen.
- Full-map correlation retries: at most one at a time per process.
- Four workers stay below a 58.6 GiB step limit.

**Log markers:** ` + POL-M11: fast fit path (single-precision transforms)`, ` + POL-M11: worker placement (...)`, and after the loop ` + M11 fit loop: N movies, P particles, wall W s (X s/movie), cpu C s/movie, L-BFGS evals E, full-CC retries R`. Node throughput is 3600 / X movies per hour.

**Measured:**
- **Local**, 4 real 8192²×40 LZW movies, real 600 px reference, `--pad 1`, synthetic gain:
  - Fit loop 59.70 s/movie (stock `--j 1`) and 27.69 s/movie (stock `--j 14`), down to 3.47 s/movie at `--j 14`.
  - 2.73–2.92 s/movie with 4 movie workers on a 24-movie replica.
- **Cluster:** the user reported a **40× speed-up** of the fitting step on their R430 nodes (2 × E5-2660 v3) for the release candidate `9cbd788c`, which is code-identical to this tag. The cluster logs and baseline arm are not part of this release record.
- **Not covered:** recombination is unchanged in speed. No masked-FSC qualification of a refinement after polishing was supplied with this release.

## New in v19: one read-only projector copy per node

**Per-node read-only sharing.** v18 removed the duplicate `Transforming references ...` FFTs by building the projectors on rank 0 and broadcasting them, but every rank still kept its own 2 × `pad_size × pad_size × (pad_size/2+1)` copy. On a 600 px pad-2 double-precision box that is 25.96 GiB per rank, so 5 ranks on a 64 GB node (or even 2 ranks plus the per-micrograph particle stacks) exceeded the memory limit. v19 has rank 0 build the two Fourier volumes **directly into a cache file** next to the postprocess STAR; every rank then maps that file read-only. All ranks on a node share one physical page-cache copy, and the file is unlinked once every rank has mapped it. No `/dev/shm`, MPI-3 shared-window or new dependency is required; file/mmap failure falls back to the v18 broadcast. `RELION_I100_NODE_SHARE=0` restores v18's per-rank copies; `RELION_I99_REF_BCAST=0` still restores the v17 per-rank transform.

Engagement: the leader prints ` + Reference projectors built on rank 0 and shared read-only by N ranks.` (v18 printed ` + Reference projectors built on rank 0 and broadcast to N ranks.`). `tests/i100_ref_share_mode.cpp` pins the default and `=0` modes.

Qualified on a synthetic 400³ double pad-2 fixture (1–4 ranks on one 24 GiB cgroup) and on the small 256³ beta-gal CTF refine and polishing cold/resume fixtures. v18 control at 4 ranks was OOM-killed (exit 137, whole-node process RSS 23.924 GiB); v19 completed with a flat 12.142 GiB node peak. Exact `particles_ctf_refine.star`, `tracks.star`, three FCC maps and polished-stack parity hold against the v18 `=0` control and the v18 release binaries ([[EXP-I100-NODE-SHARE]]). No masked-FSC, production 1600³ or P100 timing claim, no wall-time or 10× credit: this is a memory/robustness fix. The cache file needs ~2 × projector volume of free space on the postprocess STAR's filesystem during startup.

## New in v18: one reference transform per MPI job

**Leader-only reference transform + broadcast.** `ReferenceMap::load` used to build both padded Fourier projectors from the half maps on every MPI rank. The real-space maps, mask, FFT scratch and FFTW plans were therefore duplicated `N` times on a node, and simultaneous transform peaks got multi-rank jobs killed. In `relion_ctf_refine_mpi` and `relion_motion_refine_mpi` only the leader now performs the transform; the resulting Fourier volumes are broadcast (chunked through `MpiNode::relion_MPI_Bcast`) to the followers. The followers still read their own reference headers and FSC weights, so projector precision, padding, geometry, FSC weights and all prediction arithmetic are unchanged. `RELION_I99_REF_BCAST=0` restores the old per-rank transform; the serial programs are unchanged, and a recombination-only polishing resume still skips transforms entirely.

Engagement: the leader prints ` + Reference projectors built on rank 0 and broadcast to N ranks.`; ` + Transforming references ...` appears once instead of once per rank. The mode is pinned by `tests/i99_ref_bcast_mode.cpp`.

Qualified on two small-fixture CPU/MPI campaigns (double precision, pad 2): the 256³ beta-gal CTF refine fixture at 1–4 ranks and the 256³ polishing cold/resume fixtures at 1–4 ranks, with exact `particles_ctf_refine.star`, `tracks.star`, three FCC maps and polished-stack parity across all arms, including the `=0` same-binary control. On the CTF fixture the whole-node peak during the transform phase fell 6.398 → 4.139 GiB at 2 ranks and 9.597 → 6.207 GiB at 3 ranks (−35.3%); per-rank peak high-water was 3.199 GiB on the leader (transform scratch) versus 2.456 GiB on each follower (projectors only). This is a **memory/robustness fix**, not a speedup: broadcasting costs a small amount of startup time at many ranks on one node, and each rank still holds its own copy of the two projectors for prediction. No production 1600³ or P100 measurement, no masked-FSC/quality claim and no 10× ledger credit.

## New in v17: Pascal backprojection and the multi-body device tail

**Inline BP8 on Pascal.** The v16 dispatch admitted the BP8 backprojector only through the Volta warp-matching gate, so Pascal always took the scalar tiled kernel. v17 selects the same inline BP8 kernel on compute 6.x single-precision devices: the kernel merges nearby fine orientations into register-held voxel cells and scatters them at once, which shortens the wide local and body passes. `RELION_PASCAL_BP8=0` restores the v16 scalar kernel; `RELION_BP8=0` still disables BP8 everywhere. Volta warp matching (BB7) still requires compute 7.x, the shifted-image table variants still stay off on Pascal, and translation sets wider than `BP8_CAP_PAIRS` (512) still fall back to BB7 or the scalar path, unchanged from v16. The kernel is the same one already shipped and qualified on Ada; only the dispatch predicate changed. Each process prints `PASCAL_BP8 inline engaged` once when it takes the path.

Measured on the P100 cluster: iteration-2 expectation of a 537k-particle 3D refinement (564 px, 34/172 sampling) fell from 14.35 to 14.02 min (2.3%, one matched pair) and a production local-search iteration reported approximately 1 h to 25 min. That local-search figure is a user timing with an unchecked boundary. Neither is a resolution result: the masked-FSC gate has not been run on P100 for this default, so it is a performance default with a documented opt-out, not a quality claim.

**I72 device tail on by default.** The other-body subtraction has two stages: G1 (GPU other-body sum, already default in v16) and G2 (the masked FFT tail on the device). v17 makes `RELION_I72_DEV=1` the default, so the tail stays on the GPU instead of downloading the G1 sum to the host; `RELION_I72_DEV=0` restores the v16 host tail. The same per-call eligibility guards apply (no odd Zernikes or multiple MTFs, even Fourier sizes, successful plan/workspace admission), and ineligible calls still fall back to the host. A P100 A/B on `MultiBody/job080` iteration 6 (three bodies, 537k particles) showed 76 device-tail counters, expectation **2.25 → 1.64 hrs**, identical per-body estimated resolutions (3.073076/3.195999/3.311916 Å) and solvent-corrected FSC crossings within **0.0067 Å** at both 0.143 and 0.5. On the RTX 2000 Ada the device tail is neutral but exact against the host tail (`RELION_I72_DEV=2` parity, maxrel 1.25e-14). This is one matched pair; repeats and a `relion_postprocess` masked-FSC check were not run because the P100 job's MRCs were not copied.

**Multi-body mask geometry.** The other-body soft-mask geometry cache was a header-level `thread_local` keyed to OpenMP threads, with one `cudaMalloc` per array and no owner. On any job that recycles worker threads it leaked device memory per worker visit (28,565,248 bytes in 96 allocations in a worker-lifetime repro under Compute Sanitizer) and could consume the free-memory margin that refinement needs. The cache is now owned by its optimiser worker, allocated as one aligned block per slot, invalidated before reallocation, and returns "no cache" instead of aborting when the mask block cannot be allocated, in which case the host subtraction path runs. Reproduced leak: gone (0 bytes, 0 errors). Arithmetic, cache keys and eviction order are unchanged.

## Inherited CUDA changes from v16

See the v16 section for I95 CUDA 3D classification without alignment and capacity-aware projector admission, and the inherited tables from v15.

## New in v16: 3D classification without alignment

For ordinary single-body, non-helical SPA 3D classification of 2D particles, use your normal `--skip_align` command with `--gpu` (or GPU acceleration in the GUI). No `RELION_*` switch is needed. Omitting `--gpu` keeps CPU execution. `RELION_I95_SKIPALIGN_GPU=0` restores the old CPU-only no-alignment behavior even when `--gpu` is supplied. `--skip_rotate`, 2D references, 3D particle volumes, tomography, multi-body and helical no-alignment jobs retain the stock CPU path.

The stock CUDA scoring/weight/backprojection pipeline now uses the correct fixed per-particle pose/shift indices and fine-pass normalization. This is not a new GEMM/batched-particle driver. Each rank prints `I95_GPU rank=... enabled=1 mode=1 ref_dim=3 data_dim=2` when the supported path is selected. Existing device-mapping lines confirm its GPU. The optimized CUDA particle path uses single precision, unlike the host double-precision path; results were qualified against measured repeat/classification floors, not promised bitwise CPU identity.

Large projector builds retain the shared-device admission lock when a second equal reservation cannot fit, avoiding a transient-memory CPU FFT fallback. Small builds retain concurrent admission. `RELION_I95_PROJECTOR_ADMISSION=0` restores the previous admission policy; genuinely insufficient device memory still falls back. The lookahead is not a general cross-process memory scheduler.

Local 6,000-particle, 288 px, K4, 25-iteration ribosome classification with fixed poses and LSU mask (RTX 2000 Ada, n3/j8): native 749.1/744.8 s; prior optimized CPU 502.3/502.6 s; I95 GPU 192.2/190.5 s. Overall 3.90x vs native (74.4% less wall), 2.63x vs prior optimized CPU. CPU/native timings are earlier baselines, not same-session controlled comparisons. The projector policy alone was measured in an interleaved same-binary bracket: 248.15 -> 191.35 s mean (-22.89%, 1.297x), with all candidate final class assignments identical to control. Main-class occupancy/resolution/map gates pass; minor-class differences vs native predate this release and remain under investigation. j12/j16 do not beat j8 on this host. No P100/cluster classification speedup is claimed.

## Inherited CUDA refinement changes from v15

| Area | Change | Opt-out |
|---|---|---|
| Multi-body | Body-prior direction selection from the existing sparse prior scan (I66) | `RELION_I66_BODYPRIOR=0` |
| Multi-body | Mask × reference and COM translation fused into one threaded pass (I67) | `RELION_I67_REFPREP=0` |
| Multi-body | Other-body projection, shift and subtraction on the GPU in double precision (I72-G1); host subtraction reuses FFTW plans and soft-mask tables (I72-H1) | `RELION_I72_GPU=0`, `RELION_I72_HOSTSUB=0` |
| Multi-body | No alternating GPU turns between followers in multi-body iterations (I77) | set `RELION_H10_TURNS=1` to force turns |
| Multi-body | Leader solvent-corrected FSC: both halves concurrently, each read once, unmasked transform reused for phase randomisation, per-body pipelining (I78) | `RELION_I78_FSC=0` |
| Memory | Only the interleaved copy of each 3D projector map is kept when every kernel reads it (I91) | `RELION_I91_K1ONLY=0` |
| Back-projection | Per-image translated-image tables for weighted averaging and BP8, grouped orientations, per-thread translated column (I86); very wide translation sets go to the BB7 path (I88) | `RELION_I86_TAB=0`, `RELION_I86_WGRP=1`, `RELION_I86_BP8COL=0` |
| Scoring | Active-pixel lists: the coarse diff2 and weighted-average kernels skip pixels with zero inverse noise (I93-P1) | `RELION_I93_D2CACT=0`, `RELION_I93_WAVGACT=0` |
| Transfers | Row-packed volume transfers for GPU symmetrise/reconstruct and for the projector-map download (I93-V1/V1b) | `RELION_I93_VOLPACK=0`, `RELION_I93_FAUXPACK=0` |
| Start-up | Threaded particle pre-read, leader-printed host list (no 1 s sleep), initial low-pass overlapped with the noise estimation (I93-S1/S2/S4) | `RELION_I93_PREREAD=0`, `RELION_I93_HOSTLIST=0`, `RELION_I93_INITOVL=0` |
| Fixes | Fine-job slot overflow with a single fine translation (I61); FFTW planner clean-up deferred while the overlapped start-up thread holds plans (I93 fix; affected CPU-path runs such as `--skip_align` before release) | — |

Local qualification (RTX 2000 Ada, CUDA 13.2, n3/j8; quality = corrected masked FSC within strict gates against the native and earlier-release references):
- beta-galactosidase L3: 57.8 / 57.6 s against the pinned 601.0 s baseline (10.4×); 58.5 s for the final candidate with the start-up check mode on. Strict FSC pass.
- Multi-body ribosome (6 bodies, 6k particles, 288 px): 766.4 s vs 1715.2 s native upstream (2.24×); per-body gates pass.
- TRPV5-50K and RIB-30K full refinements: strict FSC pass (quality transfer, not timed claims).

These are local measurements, not P100 or cluster timings.

## What the refinement log shows (v16)

At the start of `relion_refine_mpi` the leader prints:
- `RELION version: 5.1.1-relion-opt-v20` (plus `-commit-xxxxxx` when built from Git);
- `RELION-OPT build:` compiler, build type, host `-march`, CUDA toolkit, `CUDA_ARCH` targets, profile, whether the A2 batched scorer is compiled in and whether `PASCAL_FP32_GEMM` is on;
- `RELION-OPT MPI:` the MPI library version and rank count; `RELION-OPT host CPU:` the CPU model and online CPUs;
- `RELION-OPT environment:` either "no overrides" or one `RELION-OPT environment override:` line per set `RELION_*`/`CUDA_*` variable (site paths such as `RELION_SCRATCH_DIR` are not listed).

Each follower prints one `RELION-OPT device:` line per GPU: host, device index, name, `sm_XY`, SM count, clock, memory, driver and runtime versions, and which paths that device uses (batched coarse GEMM, TF32, Volta-class back-projection).

Engagement lines during the run (one per rank or per run, opt-out named on the line): `I93: ...` start-up and active-pixel lines, `I93_D2CACT`/`I93_WAVGACT`/`I93_VOLPACK`/`I93_FAUXPACK` summaries, `I86_TAB`, `A2_STATS`, `I85_NOISE_GRID`, `I82_FINE_JOBS_USED`, `FourierBoxSize:`, and for multi-body runs the I72/I78 lines. `RELION_MSTEP_TIMERS=1` adds per-phase timers (`MSTEP rank=...`) without changing any computation.

## Bayesian polishing (v14)

- TIFF and uncompressed movie recombination now distribute single-frame particle extraction over `--j` workers. Eligible single-frame 8-bit LZW TIFF decoding also uses multiple workers with bounded strip scratch. Set `RELION_POLISH_SERIAL_TIFF=1` to use the serial codec path if it is faster on shared storage.
- A recombination-only `--only_do_unfinished` resume skips building reference projectors if all selected motion tracks and FCCs are finished and no parameter training is needed. Fresh fitting still builds them. It applies the mask in place, releases real-space inputs after last use, and uses threaded FFTW when the matching `fftw3_threads` (or `fftw3f_threads`) library is available. `--reference_threads` defaults to `--j` per rank; use `--reference_threads 1` for serial reference FFTs, or configure `-DPOLISH_FFTW_THREADS=OFF` to omit the optional library.
- `shiny.star` is written before the final PDF. `--skip_log_pdf` skips only PDF assembly; per-micrograph plots and particle outputs remain. Leave it unset if you want a report from Ghostscript.
- No movie tiling or independent tile fitting was implemented. Each MPI rank still works on whole micrographs (v19 shares the reference projectors per node; v20 adds concurrent movie workers). The RAM cut does not bound the later fitting/recombination peaks for large movies or particle boxes.

Local qualification used one real 40-frame movie with proxy particle metadata. Tested particle stacks, STARs and frame weights matched exactly, as did fitted tracks/FCCs in the cold reference tests. In separate experiments, single-rank/j8 frame recombination improved 20.65→12.80 s on the Fourier-cropped movie vs stock, and parallel TIFF decoding alone improved 20.39→15.60 s on the original TIFF vs the preceding patched build. Fresh 256³ masked reference transforms took 6.14→3.13 s with 1→8 FFT threads; releasing cold reference inputs saved 255.85 MiB peak at this geometry. These are not cluster timings, 1600³ measurements, or a production FSC qualification.

### Build and install polishing alone (no GPU needed)

Use a C++17 compiler with OpenMP support and the cluster's MPI, FFTW, TIFF and PNG development libraries. Use the same CPU precision as v13 when continuing an existing job. Use a fresh build and versioned install prefix; do not replace the binary for a running job.

```sh
cmake -S . -B build-polish -DCMAKE_BUILD_TYPE=Release \
  -DCUDA=OFF -DGUI=OFF -DFETCH_WEIGHTS=OFF \
  -DCMAKE_INSTALL_PREFIX="$HOME/opt/relion-opt-v20-polish"
cmake --build build-polish --parallel 8
cmake --install build-polish
"$HOME/opt/relion-opt-v20-polish/bin/relion_motion_refine" --version
```

For a quicker compile of only the polishing executables, use `cmake --build build-polish --parallel 8 --target motion_refine motion_refine_mpi`, then run them directly from `build-polish/bin/`. Do not run `cmake --install` after that targeted build; RELION's install manifest expects all enabled executables. If the compiler does not recognize the default `x86-64-v3` spelling, use your working v13 host-architecture setting or configure `-DRELION_NATIVE_ARCH=OFF` for portability.

If you also need CUDA refinement, build the full suite with the separate CUDA recipe below. Confirm that CMake logs `Threaded FFTW for polishing:` if you want parallel cold reference FFTs. The archive build reports `5.1.1-relion-opt-v20` without a Git SHA; retain the archive checksum with your build.

### MPI layout and continuation on 64 GB / 2 × 20-core nodes

Start with the same proven **one rank per node** and thread count; request at least `--j` physical cores per rank and check actual binding. If allocating 40 physical cores for one rank, `--j 40` is the upper bound, not a measured optimum; compare 20 and 40 only on a scratch job while watching peak RSS and throughput. Reference FFT threads can be capped separately. If a one-node pilot uses only one process total, use `relion_motion_refine`: `relion_motion_refine_mpi` requires at least two ranks in the entire job.

Do **not** move from 34.2 GB/rank to two ranks on a 64 GB node on the strength of this release alone. First measure peak memory at the intended `--j 20` on representative high-particle-count movies, including cold startup if your job still needs fitting. Aim for 29–30 GB/rank in the same units, with the actual scheduler allocation and combined node peak safely below the enforced limit. After that, test **two ranks per node, one per socket, `--j 20` each**. For one node with Open MPI 4 this is `mpirun -n 2 --map-by ppr:1:socket:PE=20 --bind-to core --report-bindings <binary> <your original options, with --j 20>`; Open MPI 5 calls the same binding object `package`. With Slurm, request two tasks per node and 20 CPUs per task, use the site's MPI plugin and verify each bound CPU set is on one socket. Per-task `MaxRSS` alone does not report combined node memory. Rank layouts are not performance guarantees or substitutes for measuring the stage you are running.

When your previous job and all its ranks have exited, you can choose to continue with the same command, input paths, output folder and scientific flags plus `--only_do_unfinished` (GUI Continue already supplies this). Do not run two processes into the same output folder. On a completed-tracks/FCC resume, look for `Skipping reference transforms (no motion fitting needed).` Keep your old installation available for rollback.

## Inherited CUDA refinement changes (v11–v13, unchanged in v16)

This is a source release of the optimized RELION 5.1.1 fork, not an upstream RELION release. v12 adds exact host reuse of inverse-noise grids in ordinary single-body 2D CUDA likelihood refinements. Each MPI follower builds its own read-only grids once per iteration; the likelihood and weighted-sum DC rules, sampling, and reconstruction are unchanged. Unsupported modes use the previous path. Set `RELION_I85_NOISE_GRID=0` to opt out. The normal `I85_NOISE_GRID` log lines report how many grids the rank prepared and whether it used the cache; they are not timings.

Pascal scoring is unchanged from v11: the non-GEMM scorer is the default, with experimental FP32 GEMM as a CMake opt-in. Keep the existing GEMM choice when switching builds. Native P100 speed on a production refinement has not been measured.

v13 adds a host-side bitmap builder for fine-scoring jobs in supported short-translation, single-body 2D CUDA searches. It preserves every emitted index and the order and boundaries of scoring jobs. `RELION_I82_FINE_JOBS=0` is the opt-out; unset is the default, and `I82_FINE_JOBS_USED` reports engagement at the end of a rank's iteration. `FourierBoxSize:` reports the actual coarse and fine scoring-window sides for each optics group. It does not change the crop or policy. Local quality checks passed; the measured local wall difference was small and does not establish P100 speed.

## Build and install with CUDA refinement

Use [RELION's standard prerequisites](https://relion.readthedocs.io/en/release-5.1/Installation.html): a compatible NVIDIA driver, CUDA toolkit and host compiler, CMake 3.21 or later, MPI, FFTW, TIFF and PNG development libraries, and FLTK/X11 for the optional GUI. Use a fresh build directory when changing CUDA toolkits. For an offline build, install the dependencies beforehand and pass `-DFETCH_WEIGHTS=OFF` to skip the usual model-weight downloads; that option does not change refinement. Use `-DGUI=OFF` for a headless install if FLTK/X11 are unavailable.

For a Pascal P100 (`sm_60`), with the CUDA 12 toolkit in `/usr/local/cuda-12.9`:

```sh
cmake -S . -B build-p100 \
  -DCUDAToolkit_ROOT=/usr/local/cuda-12.9 -DCUDA_ARCH=60 \
  -DRELION_NATIVE_ARCH_VALUE=haswell \
  -DCMAKE_INSTALL_PREFIX="$HOME/opt/relion-opt-v20" -DFETCH_WEIGHTS=OFF
cmake --build build-p100 --parallel 8
cmake --install build-p100
```

For an RTX 40-series GPU (Ada, `sm_89`), choose `-DCUDA_ARCH=89` and a toolkit supporting it. To distribute one build for both devices, use CUDA 12, a fresh build directory and `'-DCUDA_ARCH=60;89'`. Pass the actual architecture(s) of the deployment GPU(s), not those of the build machine. The default CMake build type is `Release`. On x86-64, the optimized host build defaults to `x86-64-v3` (e.g. Haswell or Zen and newer); the example explicitly selects Haswell for compilers that do not recognize the newer `x86-64-v3` spelling. Use a host compiler supported by both your CUDA toolkit and RELION. Add `-DRELION_NATIVE_ARCH=OFF` if deploying on an older host CPU.

| CUDA target | Automatic scoring and backprojection profile |
| --- | --- |
| `60`, `61`, `62` (Pascal) | Per-particle non-GEMM coarse scoring by default and scalar tiled backprojection when eligible. By default, a Pascal-only build omits the A2 batched scorer and its cuBLAS/cuBLASLt links. Requires a toolkit that supports the target; use CUDA 12, not CUDA 13. |
| `70`, `75` (Volta/Turing) | FP32 batched coarse scoring on eligible workloads. No TF32; Volta-class backprojection paths are eligible. |
| `80`, `86`, `89`, `90`, or newer supported targets | Batched scoring with TF32 for eligible likelihood cross-terms and FP32 rescoring. Cross-correlation stays FP32. Volta-class backprojection paths are eligible. |

A mixed build uses the actual worker GPU to select the profile; a Pascal worker never uses TF32 or the Volta-class backprojection paths. A numeric list also caps the newer paths if PTX is JIT-compiled on a newer device. `-real` and `-virtual` have their CMake meanings. `native` (CMake 3.24+) selects the GPUs visible **at configure time**, so use a numeric list when distributing to other machines. With no architecture specified, RELION retains its generic image fallback; specify the deployment architecture for native code. `-DA2_BATCH=OFF` disables the batched scorer for all GPUs, overriding the Pascal opt-in.

### Why Pascal uses the non-GEMM scorer

Pascal can run ordinary FP32 SGEMM efficiently on CUDA cores, especially for large dense matrices. It has no Tensor Cores or TF32. A standalone SGEMM throughput figure does not predict RELION's coarse E-step: the batched scorer also stages projections and particles, writes dense intermediates, and for likelihood may rescore candidates after forming the distance from separate terms. There is no native Pascal A/B showing those costs are repaid, so Pascal defaults to the per-particle scorer.

To compare on a Pascal GPU, configure a separate build with the same options plus `-DPASCAL_FP32_GEMM=ON`. This enables FP32 GEMM for eligible coarse batches (with likelihood rescoring unchanged). It does not enable TF32, cuBLASLt tuning, BB7 warp aggregation, or BP8 on Pascal and does not change the defaults on newer GPUs. No runtime environment variable is needed to activate the opt-in build.
