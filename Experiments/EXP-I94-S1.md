---
type: "experiment"
id: "EXP-I94-S1"
title: "I94 slice 1 (followers compute the unmasked/masked transforms) on the multi-body ribosome: bitwise curves, -7.1 s of the solvent-corrected FSC phase per run"
issues: ["[[I94]]"]
kind: "comparison"
test_layer: "L2"
fixture_id: "FIX-RIB-MB6K"
policy_id: "POL-GATES"
execution_state: "complete"
quality_verdict: "RELION_I94_FSC=2 check: every curve, randomize_at and phase count bitwise identical to the I78 path for all 26 body-FSCs of the run"
performance_verdict: "FSC phase 74.75 s (off) -> 67.64 s (on), -7.1 s per run (~0.9% of an L3-MBRIB wall); below the I94 stop rule (2 s per update), parked"
provenance: "measured"
source_shas: ["68f16551a9f748bed69144e31e49cf144d07ac27", "80eba3245c9080066f8c47a33490470d3edbbe7a"]
artifact_paths: ["runs/I94/q1.sh", "runs/I94/q1.out", "runs/I94/q1/build.out"]
---

# I94 slice 1: transforms on the followers

## Change

`wp/I94` @ `68f16551` (on `opt/int24`), switch `RELION_I94_FSC` (unset/1 on, 0 off, 2 check).

**On the followers:** in the pipelined I78-S2 path, each follower that writes a half map also computes that map's unmasked and masked forward transforms and sends both to the leader with `MPI_Isend`.
- **Input:** the float-rounded map, i.e. exactly what the leader would read back from the float32 MRC.
- **Plans:** the same single-threaded FFTW plans.
- **Threads:** the two transforms run on two threads.

**On the leader:** the received transforms replace its read plus four FFTs per body. The phase draws, the randomisation, the mask and the final FFT are unchanged.

## Runs (`runs/I94/q1`)

`runs/I66/l3.py --build I94a`: the frozen 288-grid restart, 12 solvent-corrected FSC calls and 26 body-FSCs, with MSTEP timers.

| arm | FSC phase (s) | leader per-body total (s) | leader read+FFT / receive (s) | followers' extra work (s) |
|---|---:|---:|---:|---:|
| CHK (`=2`) | 125.1 | 103.3 | both paths | 19.4 |
| ON | **67.64** | 45.62 | receive 8.39, use 3.03 | 18.9 |
| OFF (`=0`, I78 path) | **74.75** | 68.70 | read + FFTs 27.37 | — |

- **Quality:** the CHK arm printed `I94_CHECK ok` for every body-FSC. Curves, `randomize_at` and phase counts (about 24.0 M per body) were bitwise identical to the I78 path.
- **Why the gain is small:**
  - The leader's FFT work moved to the followers, who now reach the leader 0.73 s per body later. The leader's "wait for half maps" grew from 6.1 s to 13.6 s.
  - Receiving 4 × 192 MB per body costs 0.32 s.
  - The leader's remaining chain is getFSC + draws (0.47 s) and randomise + iFFT + mask + FFT (1.07 s) per body. That chain dominates at `--j 2`.

## Decision

**Park slice 1** under the I94 stop rule (less than 2 s per update).
- It is exact, but the gain is about 0.6 s per FSC call (about 0.9% of a run).
- It adds 768 MB of MPI traffic per body. On a cluster where the leader is on another node this could cost more than it saves.
- **Remaining ceiling** (stage B on the followers, overlapped across bodies, or cuFFT D3): about 20–35 s per L3-MBRIB run (3–4%). This is recorded in [[I94]] and not scheduled.
