# FIX-TRPV5-20K — EMPIAR-10256 TRPV5 + calmodulin (pseudo-C4), broad-posterior fixture

Replaces [[FIX-PFCRT-17K]] for [[H6]] (PfCRT from scratch does not reach the high-resolution regime in RELION).

- **Source:** EMPIAR-10256 (Dang et al., PNAS 2019), cryoSPARC case study "Pseudosymmetry in TRPV5 and Calmodulin". 66,071 curated particles with deposited poses and half-sets (`particles_cs5040.star`); reference EMD-0607 (C1, 3.3 Å, cisTEM, 34,604 particles), box 256, 1.059 Å/px, MAPC/MAPR/MAPS = 1,2,3 (checked).
- **Why:** homotetrameric channel with one CaM: C4 pseudo-symmetry about z (15 Å map correlates 0.94–0.95 with itself rotated 90° about z). A C1 refinement has four near-degenerate pose modes per particle → broad, multi-modal posterior at high resolution.
- **Acquisition:** `datasets/EMPIAR-10256/fetch_subset.py` (per-micrograph stacks streamed, curated particles kept; range requests are ~40× slower on this server), `build_subset.py 20000` → 19,998 particles from the 178 richest micrographs, halves 10,015/9,983. Hashes: `reference.sha256` (30 Å low-pass of EMD-0607 + mask: 15 Å low-pass, 97.5th-percentile threshold, extend 3, soft 6; 5.2 % of box), `subset.sha256`, `subset-star.sha256`.
- **Data gate (passed):** deposited-pose reconstruction per half (`runs/EMPIAR-10256/deposited.sh`): 20 Å correlation with EMD-0607 0.965 (x↔z transposed 0.485), masked **3.57 Å**.
- **Command:** `fixtures/TRPV5-20K.sh` (same recipe as the PfCRT fixture; diameter 180 Å, C1). Runner `runs/EMPIAR-10256/baseline.sh` reports per-iteration posterior breadth and poses vs deposited, exact and modulo C4 (CaM mode shares).
- **Baseline:** pending (`baseline-20k-r1`, v6 `builds/INTB`).
