---
type: "experiment"
id: "EXP-I93-SLICES"
title: "I93 phases 0-5 on FIX-BG-L3: start-up split, start-up slices, kernel and transfer census, P1-BP8, V1, P2"
issues: ["[[I93]]", "[[I92]]"]
kind: "comparison"
test_layer: "L3"
fixture_id: "FIX-BG-L3"
policy_id: "POL-GATES"
execution_state: "complete"
quality_verdict: "every check mode bitwise clean (pre-read bytes, overlapped low-pass 16.8M voxels, I86 tables 9.8e10 comparisons, V1 85 L3 + 12 U1 volume checks, P2 column check); every L3 arm strict FSC PASS vs the pinned baseline"
performance_verdict: "start-up 3.49 -> 2.85 s (S1+S2) -> 1.96 s (+S4); P1-BP8 no kernel gain (parked); V1 -0.10..-0.16 s per rank in its buckets, wall within spread (default-on under POL-INTEGRATION); P2 hybrid 1.08-1.18x the table path offline (parked)"
provenance: "measured"
source_shas: ["2b4b8126ece2a2b74373664e62087d15c682a178", "d498d15f1606a88093c049beca8e1157beb34578", "39c8ffd63c9fe760d5b68a5ed3af45c9b06f7f65", "42323552cd20a8bd59647a6fc83d180354c92a9a", "b16079065ff5c5e1869c9323f0d8ad5b72346a6f", "dddda5177af85b5cfbd80161cd97da3847a3ff4c"]
artifact_paths: ["runs/I93/q1.sh", "runs/I93/q1.out", "runs/I93/q1/table.json", "runs/I93/q1/T93/mstep.txt", "runs/I93/q1/T93X/mstep.txt", "runs/I93/census-r1.out", "runs/I93/q2.sh", "runs/I93/q2.out", "runs/I93/q3.sh", "runs/I93/q3.out", "runs/I93/q4.sh", "runs/I93/q4.out", "runs/I93/q4/T93V/mstep.txt", "runs/I93/q4/T93VX/mstep.txt", "runs/I93/q5.sh", "runs/I93/q5.out", "runs/I93/xfer_bench.cu", "runs/I93/memcpy_census.py", "runs/I93/ktime.py", "runs/I93/bp8_cover.py", "runs/I93/summarise.py", "runs/I93/table.py", "runs/I93/p2/gate.sh", "runs/I93/p2/gate-r1.out", "runs/I93/p2/bp8_time_p2.cu", "runs/I93/p2/r1/times.tsv", "runs/I93/CLEANUP.md"]
---

# I93 phases 0–5 on FIX-BG-L3

Testbed `runs/I93/`, 2026-12-10, laptop RTX 2000 Ada (sm_89, PCIe gen4 ×8), n3/j8, the [[FIX-BG-L3]] ledger layout. Every timed arm waited for foreign compiler/polishing processes (`wait_quiet`). Builds (all `runs/INT21/build.sh`, V11-Ada flags):

| build | source | content |
|---|---|---|
| `V13-Ada` | v13 `51196452` | release control |
| `INT21` | `2b4b8126` | `opt/int20` + v13 ([[I92]] integration candidate) |
| `I93a` | `d498d15f` | INT21 + S0 timers + S1 + S2 |
| `I93b` | `39c8ffd6` | I93a + P1-BP8 |
| `I93c` | `42323552` | I93a + V1 (P1-BP8 reverted) |
| `I93e` | `b1607906` | I93a + S4 + V1 (qualified in [[EXP-I93-QUAL]]) |

## q1 — I92 integration smoke, S1/S2 checks, start-up split, interleaved timing, census

**U1 multi-body smoke of INT21** (N21C check arm, N21G, N21): I86 table check 0 mismatches in 6.10e10 + 6.34e10 comparisons, group check 0 in 5.81e9 + 5.84e9, I72 device-tail max 3.1e-14, I72 GPU-sum max 5.0e-8 with 0 failures: `INT21_SMOKE PASS`.

**C93 check arm** (I93a, `RELION_I93_PREREAD=2 RELION_I93_INITOVL=2`, I86 and I82 checks): the threaded pre-read is byte-identical to the serial reader (rank 1: 2,279 images, rank 2: 2,222, the leader none); the overlapped low-pass equals the serial one bitwise (16,777,216 voxels); I86 tables 0 mismatches.

**Start-up split** (rank 1, `RELION_MSTEP_TIMERS=1`, s):

| scope | T93X (S1/S2 off) | T93 (S1+S2) | T93F (S1+S2+S4, [[EXP-I93-QUAL]]) |
|---|---:|---:|---:|
| process exec → main | 0.19 | 0.20 | 0.19 |
| S0 driver init (device count, properties) | 0.03 | 0.04 | 0.04 |
| S0 first `cudaSetDevice` (context) | 0.18 | 0.18 | 0.16 |
| S0 GPU/MPI set-up total | 0.23 | 0.22 | 0.20 |
| `mydata.read` (incl. pre-read) | 0.64 | 0.04 | 0.04 |
| deferred threaded pre-read | — | 0.10 | 0.11 |
| `initialiseSigma2Noise` | 0.27 | 0.31 (‖) | 0.34 (‖) |
| `initialiseReferences` | 0.49 | 0.55 (thread; join waits 0.24) | 0.64 (thread; join 0.30) |
| `initialise()` total | 3.24 | 2.52 | 1.67 |
| launch → it000 (file mtimes) | 3.54 | 2.83 | 1.96 |

- **S3 gate fails:** driver plus context initialisation is 0.20–0.22 s, under the 0.3 s threshold. The 1.55 s "unscoped GPU/MPI set-up" of the 12-07 census was not GPU work.
- **S4 found here:** after S1/S2, `initialise()` still had ≈ 1.2 s outside every scope on all three ranks (rank 0: 2.26 − 1.26 s). The source is `printMpiNodesMachineNames` (`src/mpi.cpp`), which ends with `sleep(1)` "to flush all std::cout of all MPI processes" — a fixed 1 s in every MPI run of every RELION program. See [[I93]] S4.

**Interleaved timing, two rounds** (wall from `WALL_SECONDS`, per-iteration from optimiser mtimes):

| arm | wall (s) | start-up | it2 | it3–10 | it11–20 | final |
|---|---|---:|---:|---:|---:|---:|
| v13 | 61.8, 61.6 (61.7) | 3.50 | 10.20 | 14.15 | 24.91 | 6.79 |
| INT21 | 60.6, 60.6 (60.6) | 3.46 | 9.14 | 13.56 | 25.39 | 6.88 |
| I93a, S1/S2 off | 60.5, 59.8 (60.15) | 3.49 | 9.01 | 13.62 | 25.01 | 6.80 |
| I93a default | 60.1, 59.7 (59.9) | 2.85 | 9.09 | 13.61 | 25.38 | 6.76 |

- INT21 vs v13: −1.1 s (−1.8%), both pairs; it2 −1.06 s ([[I92]]).
- S1+S2: start-up −0.64 s against the same binary with the switches off (−0.58 / −0.65 s against INT21 per pair).
- Gates: every arm strict PASS against `runs/L3/baseline_pad1` and against same-session v13.

**Kernel census** (`runs/H12/census.sh`, nsys on rank 1, I93a; union shares): it11–20 — fine diff2 20.0%, coarse 17.7%, BP8 14.8%, H2D copies 7.2%, wavg 4.7%; final iteration — BP8 31.1%, fine diff2 18.0%, coarse 17.9%, wavg 8.0%.

## q2/q3 — P1-BP8 (active-pixel list)

`I93b`: BP8 gets one thread per pixel inside the back-projection radius from a per-geometry list (U1: 7,405 of 9,384 pixels); per-pixel work unchanged.
- **Checks:** U1 and L3 check arms: I86 table/group 0 mismatches. U1 maps against the list-off arm at the atomic floor (e.g. body 1 half 1: 1.58e-5 vs the off/off repeat 1.50e-5; body 3 filtered 8.96e-6, 3.1× its own repeat 2.89e-6 but under every other map's floor of 1.5e-5–2.9e-5); the same single particle changed pose (1.406°) as between two off repeats.
- **L3 ABBA:** list off 59.8, 60.6 s; on 60.2, 59.6 s; pairs +0.4 / −1.0 s, within the spread.
- **Kernel census (q3, rank 1, whole run):** BP8 device time 6,832.6 ms with the list, 6,783.3 ms without (+0.7%). The lanes outside the radius were already predicated off and cheap; BP8 is bound by the active lanes' work.
- **Decision:** parked; reverted in `5f47c9c1`. No measured local gain, so [[POL-INTEGRATION]] does not apply.

## q3 — transfer census and bandwidth

Large copies of rank 1 (nsys, ≥ 1 MiB), device ms over the run:
- H2D 128 MiB × 21 (pageable): 812 ms — the real-space reference uploaded for `computeFourierTransformMap`.
- D2H 128 MiB × 22: 741 ms — the reconstructed real-space map.
- Fourier-space half volumes (data 16 B, weight 8 B; 66/33/60/30/26/20 MiB as `current_size` grows): ≈ 0.85 s H2D and ≈ 0.8 s D2H.

`runs/I93/xfer_bench.cu`, 128 MiB: pageable 7.2–7.8 GB/s, pinned 8.4–8.8 GB/s, chunked pinned staging with 4–8 host threads 7.0–7.7 GB/s. The link (gen4 ×8) is the limit, so staging buys ≤ 15%. Real-space maps have no exact zeros, so V1 can only touch the Fourier-space arrays.

## q4 — V1 (row-packed volume transfers)

`I93c`: GPU symmetrise uploads each row up to its last nonzero and downloads up to max(that, the r ≤ rmax sphere); the GPU reconstruct uploads the sphere its kernels read. Device arrays are zero-filled first.
- **Checks** (`RELION_I93_VOLPACK=2`: packed on copies, then stock, bitwise): L3 43 + 42 calls, 0 mismatching; U1 6 + 6 reconstruct calls, 0. Bytes moved 51.4–51.5% (L3), 49.2% (U1). U1 maps against stock at the atomic floor; poses as the off/off repeat.
- **Targeted buckets** (T93VX → T93V, s per run): `applyPointGroupSymmetry (GPU)` 1.570 → 1.470 (rank 1), 1.546 → 1.480 (rank 2); reconstruct H2D 0.360 → 0.296, 0.319 → 0.280.
- **L3 ABBA:** off 59.4, 59.8 s; on 60.0, 59.3 s; pairs +0.6 / −0.5 s, within the spread.
- **L3 map comparison is uninformative:** two repeats of the same binary differ in 517 of 4,501 poses (max 7.9°) and by 0.11 rel-RMS in a half map, so `runs/I93/l3cmp.py` cannot resolve atomic-class changes on L3; U1 is the map/pose check.
- **Decision:** the I93 stop rule would park V1 (< 0.2 s per rank). [[POL-INTEGRATION]]'s default-on rule takes precedence: the change is bitwise-checked, has a measured local gain, and moves half the bytes on hardware where transfers cost more (P100 nodes, PCIe gen3; larger boxes). Re-applied default-on in `b1607906` with the persistent host staging (≤ 12 B per BP voxel) released above `RELION_I93_VOLPACK_KEEPMB` (1,024 MB).

## q5 — P2 gate (M3 capture)

240 BP8 calls captured on both followers (`RELION_BP8_DUMP`, calls 2,500–3,809, all T = 84). Per call: orientations p10/50/90 48 / 216 / 874; significant pairs 707 / 2,880 / 15,100; distinct translations used 49 / 68 / 84.

| column slots K | pair-weighted coverage | per-call median |
|---:|---:|---:|
| 32 | 0.708 | 0.761 |
| 40 | **0.806** | 0.863 |
| 64 | 0.965 | 0.997 |

The P2 gate (≥ 70% at K = 40) passes. The dumps were kept for the replay below, then deleted (`runs/I93/CLEANUP.md`).

## P2 — offline replay of the hybrid column

`dddda517` adds BP8 `TAB = 4`: the call's K most-used significant translations get a shared-memory column (slice-6 layout), every other pair reads the [[I86]] table; the pair code carries the slot or the table row (top bit), so the branch is warp-uniform. `cuda_kernel_bp8_topk` (one block) builds the slot map; its time is included. Harness `runs/I93/p2/bp8_time_p2.cu` (copy of the slice-6 harness), 240 calls, median of 3, production H13 orientation-range policy with each variant's occupancy:

| variant | blocks/SM | total ms | of table |
|---|---:|---:|---:|
| table (production) | 4 | 195.00 | 1.000 |
| table, packed pairs | 4 | 195.42 | 1.002 |
| hybrid K = 40 | 2 | 229.71 | 1.178 |
| hybrid K = 40, packed | 2 | 225.14 | 1.155 |
| hybrid K = 32, packed | 2 | 227.36 | 1.166 |
| hybrid K = 24, packed | 3 | 210.40 | 1.079 |
| hybrid K = 16, packed | 3 | 212.46 | 1.090 |

Column check (hybrid column vs table, bitwise): 0 mismatches in 2.2e7 comparisons; memcheck on the five largest calls: 0 errors. The pre-registered ≤ 0.95× gate fails for every K: the column's shared memory costs BP8 occupancy, which the latency-bound kernel needs more than it gains from shared-memory reads. Parked (`93807a68` reverts the kernel); [[I92]] design 2 closes with it.
