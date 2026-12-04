# FIX-TRPV5-20K — EMPIAR-10256 TRPV5 + calmodulin (pseudo-C4), broad-posterior fixture

Replaces [[FIX-PFCRT-17K]] for [[H6]] (PfCRT from scratch does not reach the high-resolution regime in RELION).

- **Source:** EMPIAR-10256 (Dang et al., PNAS 2019), cryoSPARC case study "Pseudosymmetry in TRPV5 and Calmodulin". 66,071 curated particles with deposited poses and half-sets (`particles_cs5040.star`); reference EMD-0607 (C1, 3.3 Å, cisTEM, 34,604 particles), box 256, 1.059 Å/px, MAPC/MAPR/MAPS = 1,2,3 (checked).
- **Why:** homotetrameric channel with one CaM: C4 pseudo-symmetry about z (15 Å map correlates 0.94–0.95 with itself rotated 90° about z). A C1 refinement has four near-degenerate pose modes per particle → broad, multi-modal posterior at high resolution.
- **Acquisition:** `datasets/EMPIAR-10256/fetch_subset.py` (per-micrograph stacks streamed, curated particles kept; range requests are ~40× slower on this server), `build_subset.py 20000` → 19,998 particles from the 178 richest micrographs, halves 10,015/9,983. Hashes: `reference.sha256` (30 Å low-pass of EMD-0607 + mask: 15 Å low-pass, 97.5th-percentile threshold, extend 3, soft 6; 5.2 % of box), `subset.sha256`, `subset-star.sha256`.
- **Data gate (passed):** deposited-pose reconstruction per half (`runs/EMPIAR-10256/deposited.sh`): 20 Å correlation with EMD-0607 0.965 (x↔z transposed 0.485), masked **3.57 Å**.
- **Command:** `fixtures/TRPV5-20K.sh` (same recipe as the PfCRT fixture; diameter 180 Å, C1). Runner `runs/EMPIAR-10256/baseline.sh` reports per-iteration posterior breadth and poses vs deposited, exact and modulo C4 (CaM mode shares).
- **Baselines (v6 `builds/INTB`, 2026-12-03):**
  - Plain recipe (446 s, run deleted): channel placed (96 % < 10° modulo C4, median 1.8°) but CaM mode random (25/25/25/25 from iteration 1: 30 Å start cannot see a 17 kDa CaM; map is C4-averaged); in-run 8.0 Å at image size 132; masked 4.11 Å.
  - **+ `--solvent_mask mask.mrc --solvent_correct_fsc` — adopted as the fixture recipe** (`runs/EMPIAR-10256/baseline-20k-smask`, 765.7 s): in-run 4.67–4.76 Å, image size 178–180, final 3.87 Å (masked in-run), postprocess **3.99 Å**; poses 96 % < 10° modulo C4 (median 1.5°), CaM mode still random.
  - Posterior breadth (median pmax / median nsig / p90 nsig): order 2 0.65–0.69 / 8; order 3 0.80–0.85 / 3–4; order 4 0.54–0.65 / 3–7; order 5 0.32–0.37 / 5–7; **order 6 (0.94°, local) 0.10 / 21–22 / 47–51** at image size ~180. E-step at order 6 55–60 s/iteration vs 15–20 s at order 5; final iteration 115 s.
  - Reading: the broad regime is real and occurs at the finest local orders (posterior spans many 0.94° samples), not as C4 multi-modality (local searches never score the 90° alternatives).

## FIX-TRPV5-50K (profiling fixture for [[H6]])

- `datasets/EMPIAR-10256/subset50k.{mrcs,star}` (+ `.sha256`): the 583 richest micrographs, 49,988 particles (halves 25,031/24,958 before exclusion); particle `031414` (0318_ali_DW.mrcs no. 47, 30 pixels ~1e32) excluded after it crashed iteration 2 with "No orientation was found as better than any other". `build_subset.py` now drops images with |pixel| ≥ 1e6. Fixtures are defined by their frozen STAR/stack, not by re-running `build_subset.py` (micrograph order changes while the fetch progresses).
- Command `fixtures/TRPV5-50K.sh` (= TRPV5-20K recipe incl. solvent mask).
- **Baseline v6 (`runs/EMPIAR-10256/baseline-50k-r1`, 1981.8 s):** masked **3.66 Å**; poses 96 % < 10° modulo C4 (median 1.2°), CaM mode random. Image size 190–194 at orders 4–6, 256 in the final iteration.

| it | order | E-step s | in-run res Å | median pmax | median nsig |
|---|---|---|---|---|---|
| 1 (CC) | 2 | 169.2 | 30.1 | 1.00 | 1 |
| 2–5 | 2 | 40–48 | 30.1 → 6.78 | 0.08 → 0.76 | 9–13 |
| 6–11 | 3 | 73–79 | 6.78 → 4.52 | 0.60 → 0.83 | 4–28 |
| 12–13 | 4 | 43–44 | 4.59 → 4.30 | 0.52–0.62 | 3–8 |
| 14–16 | 5 | 57–59 | 4.30 → 4.17 | 0.30–0.36 | 5–8 |
| 17–19 | 6 | 161–171 | 4.24 | 0.10 | 21–24 |
| 20 (final, joined) | 6 | 286.8 | — | — | — |

Order-6 iterations incl. the final one: 780 s of E-step (~39 % of the run).
