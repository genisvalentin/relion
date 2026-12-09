---
type: "experiment"
id: "EXP-I86-SHIFT-TABLES"
title: "I86-S2/S2b: per-image translated-image tables for the wavg and BP8 pair loops"
issues: ["[[I86]]"]
kind: "comparison"
test_layer: "L2"
fixture_id: "FIX-RIB-MB6K"
policy_id: null
execution_state: "complete"
quality_verdict: "bitwise: check mode 0 mismatches in 3.5e11 (U1) and 1.8e13 (J14) per-pair comparisons; U1 maps at the BP8 repeat floor"
performance_verdict: "gain: J14 -44.2 s (S2) and -47.6 s (S2b) per update vs tables off, same session (-7.7%, -8.2%); U1 -1.0 s"
provenance: "measured"
source_shas: ["bf27570cb2e801a4479b9809e1ac013169c72ae7", "29599695719e2d3a62e95bc21b91278e47e2e7a8", "08fa2092ceb044e0ddc887e495b95b4302a5b7c1"]
artifact_paths: ["runs/I86/build_s2.sh", "runs/I86/queue-s2.sh", "runs/I86/queue-s2.out", "runs/I86/s2-r1/mapcmp_U1.txt", "runs/I86/s2-r1/shellcmp_U1.txt", "runs/I86/s2-r1/posecmp_U1.txt", "runs/I86/s2-r1/J14-S2.1/run.log", "runs/I86/s2-r1/J14-S20.1/run.log", "runs/I86/s2-r1/J14-S2C.1/run.log", "runs/I86/queue-s2n.sh", "runs/I86/queue-s2n.out", "runs/I86/ncu-s2-r1/summary.md", "runs/I86/ncu-s2-r1/sass_backproject3D_bp8.txt", "runs/I86/ncu-s2-r1/sass_wavg_tiled.txt", "runs/I86/queue-s2b.sh", "runs/I86/queue-s2b.out", "runs/I86/s2b-r1/J14-S2B.1/run.log", "runs/I86/s2b-r1/J14-S2B.2/run.log", "runs/I86/s2b-r1/J14-S2.1/run.log", "runs/I86/s2b-r1/J14-S20.1/run.log", "runs/I86/s2b-r1/U1-S2BC.1/run.log"]
---

# I86-S2/S2b: translated-image tables

## Change

`wp/I86-shift-tables` (on `opt/int16` `08fa2092`). Design in [[I86]]; motivation in [[EXP-I86-J14-NCU]].
- **S2** (`bf27570c`, build `builds/I86b`): before the class-stream fork, storeWeightedSums builds two per-image tables of `translatePixel` values on the per-thread stream: the masked image with `wavg_tiled`'s pixel mapping, and the unmasked image with BP8's mapping. The pair loops load `tab[itrans * image_size + pixel]` instead of calling `translatePixel`.
  - **Build condition:** significant pairs reuse each translation at least four times on average, and the tables fit in `RELION_I86_TAB_MAXMB` (128 MB).
  - **Opt-out:** `RELION_I86_TAB=0`.
  - **Check mode:** `RELION_I86_TAB=2` also evaluates `translatePixel` in both consumers and counts bitwise differences.
- **S2b** (`29599695`, build `builds/I86c`): BP8 issues the table loads of four pairs before accumulating them. Same pair order and operations.

## Exactness

| run | per-pair comparisons (follower 1, follower 2) | bitwise mismatches |
|---|---|---:|
| U1, S2 check mode | 1.71e11, 1.78e11 | 0 |
| J14, S2 check mode | 9.05e12, 9.01e12 | 0 |
| U1, S2b check mode | 1.78e11, 1.71e11 | 0 |

- **U1 maps:** S2 vs tables off is at the BP8 repeat floor (head 2.2e-6, LSU 1.6e-5 real-space relative RMS).
- **Pose flips:** the larger differences in two of the four U1 runs trace to single particles that changed pose in the E-step, the run-to-run behaviour documented in [[I64]].

## Usage (images per follower)

| point | tables built | below threshold |
|---|---|---|
| U1 | 3,442 / 3,423 | 5,558 / 5,577 |
| J14 | 6,215 / 6,263 | 2,785 / 2,737 |

## Timing (update wall, s; same binary per session)

| session | tables off (S20) | S2 | S2b | S2 vs off | S2b vs off |
|---|---|---|---|---:|---:|
| J14, session 1 (`s2-r1`) | 592.4 | 533.8 | | −58.6 | |
| J14, session 2 (`s2b-r1`, interleaved) | 577.0 | 532.8 | 529.3, 529.6 | −44.2 (−7.7%) | −47.6 (−8.2%) |
| U1 (`s2-r1`, n = 2) | 71.8, 72.9 | 70.9, 71.8 | | −1.0 | |

- **Spread:** the "on" arms reproduce to within 1 s across sessions; the "off" arm moved by 15 s. The same-session interleaved figures are the claim.
- **Slice 2b:** −3.4 s against S2 (two repeats 0.3 s apart): a small, consistent gain.

## Profile (J14, follower 1, S2; medians of the six largest calls)

| kernel | ms per call (S1 build → S2) | SM % | memory % | L1 hit % | IPC | occupancy % |
|---|---|---|---|---|---|---|
| `wavg_tiled` | 22.9 → 16.5 (−28%) | 91 → 51 | 42 → 87 | 30 → 10 | 3.64 → 2.04 | 97 → 94 |
| BP8 | 40.5 → 35.1 (−13%) | 51 → 39 | 43 → 46 | 2 → 15 | 2.13 → 1.44 | 30 → 31 |
| fine diff2 | 23.5 → 24.4 (unchanged code) | 73 → 72 | 81 → 80 | 47 | 1.59 → 1.58 | 82 |
| table builder | 0.04 per launch, 0.2% of profiled time | | | | | |

- **wavg:** now memory-bound on L2 (99.5% L2 hit, 2% DRAM).
- **BP8:** latency-bound at its 31% occupancy (126 registers); S2b addresses this only partly.

## Conclusion

Adopted for the next integration branch as S2 + S2b, default on, with `RELION_I86_TAB=0` as the opt-out. The change is exact. It gains 7.7–8.2% of the J14 update in the same session, and nothing measurable at U1, where these kernels are not the limit.

Next steps, in [[I86]]:
- **wavg:** reduce L2 traffic by reusing each table value across several orientations of a pixel tile.
- **BP8:** cut the per-pair register pressure that sets its 30% occupancy.
