# FIX-PFCRT-17K — EMPIAR-10330 PfCRT membrane-protein fixture (broad posteriors)

**Status:** candidate — acquisition gate passed 2026-12-03 (16,905 rows, halves 8452/8453, stack 6,085,801,024 B = header length, `subset.sha256`, `reference.sha256`, `subset-star.sha256`; mask fraction 0.0079, threshold 4.0924); baseline pending (needs AC power).

**Purpose:** a low-SNR, C1 membrane protein that keeps broad posteriors at high resolution, the regime the existing fixtures never reach (BG and RIB are broad only at iteration 2, image size ≤ 106 px). Used to locate GPU-throughput bottlenecks (fine diff2, weight sort/scan, back-projection atomics, A0 FP32 fallback) — see [[H6]].

**Source:** EMPIAR-10330 `03_Final_Refined_Particle_Stack` (Kim, Tan et al., Nature 2019, PfCRT 7G8 isoform + Fab in lipid nanodiscs; ~49 kDa transporter + ~50 kDa Fab). One stack of all 16,905 final particles (5.7 GiB, mode 2, 300 px, 1.035 Å/px), RELION 3.0.6 STAR with refined angles, deposited half-sets (1: 2692 / 2: 2661 in the first 5353 rows checked), 2055 micrographs, 300 kV, Cs 0.001 mm (corrected), defocus 0.8–2.0 µm. Deposited map EMD-20806 (C1, 3.3 Å, cisTEM reconstruction after cryoSPARC NU-refinement; 300³ at 1.035 Å; author contour 8.0).

**Recipe (testbed-relative):**
- `datasets/EMPIAR-10330/acquire.sh`: raw STAR validation (22 fields per row, 16,905 contiguous indices), stack header pilot (`Range` 206 + length = 1024 + nsymbt + 4·300²·16905), resumable full transfer with exact length, EMD-20806 (`gzip -t`), `relion_convert_star --box_size 300` with identity join (halves, defocus), optics `_rlnAmplitudeContrast` pinned to 0.1 (absent from the deposited STAR; RELION 5 reads a missing Q0 as 0, `src/ctf.cpp` readValue default), reference = 30 Å low-pass, mask = 15 Å low-pass thresholded at the raw-map author-contour volume, extend 5, soft edge 8; `reference.sha256`, `subset.sha256`.
- Run: `fixtures/PFCRT17K.sh` (n3/j4, pad 1 default, `PAD=2` allowed; C1, diameter 160 Å, 30 Å start, `--firstiter_cc`, `--auto_local_healpix_order 4`, offsets 5/2, `--random_seed 1`). Postprocess: `tools/postproc_pfcrt17k.sh`.
- Baseline harness: `runs/EMPIAR-10330/baseline.sh` (v6 head `builds/INTB`) → `runs/EMPIAR-10330/baseline-17k-r1/`; prints deposited halves honoured in `run_it000_data.star` and a per-iteration pmax / significant-sample table; keeps only the last checkpoint half maps (for replays).

**Acceptance gates:** (1) acquisition checks pass; (2) baseline exits 0 with both final half maps; (3) masked resolution in the deposited regime (≤ ~4.5 Å expected from 17k particles in RELION; deposited 3.3 Å used NU-refinement); (4) **engagement:** median pmax stays well below RIB/BG (< ~0.1) at image sizes ≥ ~150 px for several local iterations — otherwise the fixture does not test broad posteriors and is rejected for [[H6]].

See [[05-Test-Environment]], [[POL-GATES]].

**Screen 2026-12-03:**
- **Root cause of two failed baselines: mirrored reference.** EMD-20806 is stored with MAPC/MAPR/MAPS = 3,2,1; RELION ignores these header fields (`src/rwMRC.h` always writes 1,2,3 and reads in file order), so `relion_image_handler` produced a reference and mask transposed x↔z, i.e. the mirror image relative to the particle frame. Both arms (plain: masked 8.17 Å; `--solvent_mask --solvent_correct_fsc`: 11.09 Å) stalled at 13.5–17 Å with final poses ~128° (median) from the deposited ones (= unrelated). Check: 20 Å correlation of the deposited-pose reconstruction with the reference 0.519, with the x↔z transpose 0.943. Both runs deleted.
- **Fix:** `acquire.sh` reorders the source map to standard axis order (`source-ref-xyz.mrc`) before low-pass and mask; new `reference.sha256`. Correlation with the deposited-pose reconstruction now 0.943.
- Deposited poses per half with the corrected mask: **masked 3.375 Å** (`runs/EMPIAR-10330/deposited-poses/pp2`). Images, CTF (Q0 = 0.1), pixel size and halves are sound.
- Baseline rerun on the corrected inputs: `runs/EMPIAR-10330/baseline-17k-r1`.
- Corrected inputs, plain recipe (`baseline-17k-r1`, 484 s): in-run resolution 13.5–14.1 Å from iteration 3, converged at order 4, masked 9.13 Å; final poses vs deposited median 13.9°, 36% < 10°, 29% > 30°. Order-4 median pmax 0.23 at a small image size.
- Corrected inputs + `--solvent_mask` (tight protein+Fab mask, 0.8% of box) `--solvent_correct_fsc` (799 s): diverged — poses median 89° → 103° from deposited, in-run 17.25 Å, masked 11.09 Å (run deleted). The tight mask is unsuitable for refinement.
- Status: from-scratch auto-refine does not reach the high-resolution regime with this recipe; fixture definition pending a user decision (see [[H6]]).
