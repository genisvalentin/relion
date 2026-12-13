# I93 (working copy; vault note Issues/I93.md is authoritative) — Masking/packing and start-up opportunities for the last ~1 s on FIX-BG-L3

Status: investigation only (2026-12-10). No code changed, nothing run. Promoted to the vault as `Issues/I93.md` (commit `ed573df`, with the phased implementation roadmap); the vault note is authoritative.

## Position
- `opt/int20` L3 60.75 s (bg-r2: 60.8/60.7); v13 62.0/62.4; target 60.1 s. The combined INT20+v13 build is still unmeasured.
- Wall split from the bg-r2 per-iteration times: launch→it000 plus teardown 3.7 s, it1 1.9, it2 8.6–9.2, it3–8 8.0–8.8, it9–10 5.7, it11–20 25.0, final 6.9.
- Latest serial-phase census on BG: `runs/BacklogReview-20261206/I49-warm-qual/diag/diagCand/run.log` (12-07, 64.7 s, rank 1, `RELION_MSTEP_TIMERS=1`). The INT20 code on these paths was checked and is unchanged. Rank-1 totals per run:
  - `initialise()` 3.56 s, made up of:
    - unscoped GPU/MPI set-up before `initialiseGeneral` 1.55;
    - `initialiseGeneral` 0.96, of which `mydata.read` (incl. preread) 0.67 and `initialiseFromImages` 0.29;
    - `initialiseSigma2Noise` 0.42;
    - `initialiseReferences` 0.55;
    - write 0.06.
  - Ranks 0 and 2 wait 0.33–0.35 s at the sigma2 broadcast.
  - Fixed per-iteration cost is about 0.6 s × 21 ≈ 12.6 s:
    - `setFourierTransformMaps` 2.45 (`FAUX` 1.41, `INIT1` 0.87);
    - bundle set-up 0.79;
    - symmetrise 1.54;
    - reconstruct 2.51 (H2D 0.35, D2H map 0.69, malloc/free 0.20, kernels 1.26);
    - getMdlData 0.33;
    - FSC 1.26;
    - flatten 0.58;
    - writes 0.91;
    - other 0.9.

## Candidates (ranked by expected value per unit of risk)

| id | change | trick | exactness | evidence (code) | est. L3 gain |
|---|---|---|---|---|---|
| S1 | rank 1 runs the initial low-pass (`initialiseReferences`) concurrently with `initialiseSigma2Noise` | overlap | bitwise; independent unless `--ref None` (`ml_optimiser.cpp:3307`) | serial on rank 1 (`ml_optimiser_mpi.cpp:829–831`); others wait 0.33–0.35 s at the Bcast (:834) | 0.3–0.4 s |
| S2 | threaded preread with one file handle per thread; followers read only their half plus the sigma2 subset; leader reads none | per-particle "needed" mask (bitset) after `divideParticlesInRandomHalves` | bitwise (same bytes) | serial per-particle loop `exp_model.cpp:1039–1058`; every rank prereads all 4,501 images = 1.18 GB (`ml_optimiser.cpp:2118`, parallel disc I/O) | 0.4–0.5 s (scales with dataset × ranks: larger on the 5-rank P100 template) |
| S3 | hide CUDA driver/context init behind S1/S2 host work (background `cuInit`; GPU handshake after `initialiseGeneral`) | reorder | no numeric effect; check blush `gpuDevices` use (`ml_optimiser.cpp` initialiseGeneral +154) | 1.5 s unscoped before `initialiseGeneral` (EXP-H7-S3A; diagCand); `nvidia-smi`: persistence mode **Disabled** (laptop RTX 2000 Ada) | 0–1.0 s, UNVERIFIED (split cuInit/context/handshakes first). Persistence mode itself is a setup change, not counted |
| V1 | row-extent masked transfers of Fourier-space volumes: a device kernel finds each (z,y) row's nonzero x-extent, then one packed copy and a scatter into zero-filled rows | masking + packing | bitwise (only exact zeros skipped; falls back to the full copy if a check finds nonzeros outside the extents) | half-cube inside the r_max sphere ≈ 52%. Sites: `FAUX` D2H of the full double-complex cube (`projector.cpp:576–625`); `symmetriseGpu` full-volume pageable H2D+D2H at 24 B/voxel each way (`i49_recon.cu:468–520`); reconstruct H2D; getMdlData D2H; projector upload; the compareTwoHalves MPI send (`ml_optimiser_mpi.cpp:4302`) | 0.6–1.2 s (transfer-bound share unknown; INT12 trace: reference download 827 MiB in 0.41 device-s and 1.43 API-s) |
| V2 | keep the symmetrised half-volume on the device for `reconstruct`; persistent device buffers in `symmetriseGpu` (now 6 cudaMalloc/Free + MemGetInfo per call) | local residency | bitwise; host copy still downloaded for updateSSNR/FSC; re-upload only the voxels changed by `joinTwoHalvesAtLowResolution` (r < 40 Å sphere, packable) | reconstruct H2D 0.35, malloc/free 0.20 | 0.3–0.5 s |
| P1 | active-pixel list (packed x,y) for wavg-grouped, BP8, the I86/FD1 shift tables and the coarse tiled diff2 | 21.5% of every Fourier window is never used: `Mresol = −1` outside the circle and on the duplicated x=0, y<0 half-column (`ml_optimiser.cpp:6117–6144`) → `Minvsigma2 = 0` | wavg: per-pixel outputs independent and unused where `ires = −1` (`acc_ml_optimiser_impl.h:4791–4822`) → bitwise on all consumed values. BP8: corner lanes are already idle (`BP.cuh:1187`); compaction changes only the atomic association (accepted class). Tables: bitwise. Coarse tiled: each thread sums pixels in order, so dropping +0 terms is bitwise at KSPLIT 1; otherwise split-K class | 78 px at it2: 3,120 → 2,447 pixels; BP8 25 → 20 blocks; the same ~21.5% at every size (32–256 px) | it2 0.2–0.5 s; it3–20 and final unknown until a kernel census (how GPU-bound each iteration is) |
| P2 | BP8 at T = 84: hybrid column, i.e. the K ≤ 40 most-used translations of the particle in shared memory (S6 layout), the rest from the I86 table | per-particle translation→slot map packed into the S6 (weight, index) entry; the branch is uniform per pair | bitwise (same values and pair order) | S6 col −9% at T = 36; a full column at T = 84 needs 86 KB → 1 block (4 warps)/SM, likely slower | ≤ 0.2 s |
| X1 | fine-diff2 active-pixel compaction | — | **not bitwise**: thread-strided pixels with a tree reduction (`diff2.cuh:297–329`); needs L2/L3 gates | fine diff2 27% of it2 | hold |

Not pursued:
- Coarse pass at it2: under 1%.
- Async map writes: already done (I49-S2).
- Ordered parallel `getDownsampledAverage`: already done (H13-S2).
- Threaded FFTW for the initial low-pass: not guaranteed bitwise.
- Full cross-iteration device residency: closed in I49; V1/V2 are the cheap exact subset.

## Order and decision points
1. **S1 + S2.** Cheap, exact, about 0.7–0.9 s. With the combined INT20+v13 build (≈60.5 s expected), this alone could reach ≤ 60.1 s.
2. **Measurement gate before V/P** (when the GPU is free, one L3 each on INT20):
   - (a) `RELION_MSTEP_TIMERS=1`, plus three opt-in scopes around `cudaGetDeviceCount`, the first `cudaSetDevice`/context, and the MPI handshakes;
   - (b) a per-iteration nsys kernel census (diff2 coarse/fine, wavg, BP8, tables) with GPU busy fraction;
   - (c) a BP8 capture at it2 (`RELION_BP8_DUMP`; the old H12 dumps are deleted), with a histogram of distinct translations per image for P2.
3. **V1 + V2** next if (a) confirms transfer-bound symmetrise/FAUX; then P1 kernels in order of the census share.

Each step: check mode with counters (nonzeros outside extents = 0; active-list consumers compare bitwise), L3 pair against same-session control, strict FSC.
