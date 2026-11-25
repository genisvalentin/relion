---
type: "releases"
aliases: ["REL-v1", "Releases"]
---

# Releases

One entry per release, newest first. Each entry records:
- **Tag and exact commit:** the peeled SHA in the testbed repository `/opt/relion-opt-tools/testbed/src/relion`.
- **Build receipt:** where available.
- **Release notes:** what changed for a user, how to enable it, and the measured effect.
- **Evidence and limitations.**

Only changes actually shipped in the tagged commit belong in an entry. Integration branches that are not tagged (currently `opt/int3`) are not releases; see the unreleased section.

| Release | Tag | Commit | Date | Headline (code-only, beta-gal L3) |
|---|---|---|---|---|
| v2 | `relion-opt-v2` | `c1424c86df508d99f4d008b0228553b6aa442331` | 2026-11-25 | ~234 s default; ~227 s with the opt-in CTF cache (−4.5%), resolution matched |
| v1 | `relion-opt-v1` | `ac37b9d83430d4f4ade8265adea1c06aa3f90c16` | 2026-11-22 | 601 s → 234 s (~2.57×), resolution matched |

---

## Unreleased

Merged into `opt/int3` after v2, not yet tagged:

- **CTF cache on by default ([[Q6]]).** Opt-out: `RELION_CTF_CACHE=0`. −2.8% on beta-gal L3 on the optimised head ([[EXP-Q6-O3]]).
- **Fewer GPU→CPU round trips per particle ([[Q5b]] slices 1–2).** On by default.
- **Combined default path vs the `-O3` head: −5.4% on beta-gal L3, bitwise-equivalent at L2** ([[EXP-DEF1]], `opt/int3` @ `d90621db`).

- **CPU tuning for modern x86 (on by default, [[I55]]).** Host code is compiled for `x86-64-v3` (AVX2/FMA: Intel Haswell / AMD Zen or newer). Use `-DRELION_NATIVE_ARCH=OFF` for older CPUs, or `-DRELION_NATIVE_ARCH_VALUE=native` for a single machine type. By default floating-point contraction stays off, so results match the portable build. Measured with `x86-64-v3` on beta-gal L3: **−1.8% wall time** on top of the −21.4% host-optimisation fix (3 pairs). The resulting binaries do not run on CPUs older than the chosen level ([[EXP-I55]]).

- **Optimised host code in GPU builds (build fix, [[I54]]).** RELION's CMake build passed no optimisation level to nvcc for host code, so the CPU side of the GPU expectation step was compiled unoptimised in every build type, including Release. It is now compiled with `-O3` (`-O2` for RelWithDebInfo). Measured on beta-gal L3: **−21.4% wall time** vs the previous head (3 alternating pairs, −19.5 to −21.5%), with identical results in the parity tests and FSC within strict limits. No runtime switch; it is a build-system change ([[EXP-I54]], commit `987c84d1`).

- **Fused significance finalisation (default on, [[Q5b]] slice 1).** Each particle's coarse and fine significance scalars (sum of weights, threshold, significant weight, best orientation) are now computed on the GPU and read back once per pass, instead of through several separate blocking transfers. Measured on beta-gal L3: **−3.34% wall time vs v2** (3 alternating cross-binary pairs, −3.25 to −3.85%), with quality within the strict FSC limits. Disable with `RELION_SIGFINAL=0`. Evidence: [[EXP-Q5B-S1]]. Commit `0542a97a`.

---

## v2 — relion-opt-v2

- **Tag:** `relion-opt-v2`, annotated (2026-11-25), at the user's direction ("release Q6").
- **Commit:** `c1424c86df508d99f4d008b0228553b6aa442331` (branch `opt/int3`, based on v1 `ac37b9d8`).
- **Build receipt:** `testbed/runs/I52/build` (`builds/I52`, Benchmarking, CUDA 13.2, sm_89). Its source `bc7668ed` has a `src/` tree byte-identical to the tag.

### Release notes

relion-opt v2 adds two improvements to GPU auto-refinement on top of v1, without changing results beyond the project's quality limits.

- **Faster accuracy estimation (default on, [[I27]]).** In the final angular-accuracy estimate, RELION re-projected the reference for each probe; v2 reuses the nominal projection where that is exactly equivalent. Scope: one image per particle, 2D data with a 3D reference, follower rank 1. Measured on beta-gal L3: **−1.8% wall time** (3 alternating pairs vs the opt-out). Disable with `RELION_T1_ACCURACY_REUSE=0`.
- **CTF coefficient cache (opt-in, Q6: [[I40]] + [[I52]]).** Set `RELION_CTF_CACHE=1`. Each follower keeps the ordinary 2D CTF arrays it has already computed and reuses them when particle, optics, defocus and Fourier grid match exactly. The cache returns byte-identical coefficients (verified by recompute on every hit). It is bounded to 512 MiB per follower, and entries from older iterations are evicted first. Measured on beta-gal L3: **−4.5% wall time** (3 pairs; about 227 s instead of 236 s). On the 30k ribosome it engages fully (98.8% hits), but its single timed pair showed no wall-time gain because the two runs took different refinement schedules (30 vs 28 iterations), so it stays opt-in.

Quality: every scored run passes the corrected masked FSC limits (0.10 Å at 0.143 and 0.5) against its matched control and the pinned references.

Known limitations:
- No same-day v1 vs v2 timing was run; the v1 headline (234.3 s) was a single historical measurement.
- `--j 8` instead of `--j 4` is not faster on this workstation ([[EXP-J8]]).
- The cache does not cover padded, premultiplied, tomographic or multi-image data; those always use the uncached path.

### Evidence

| Change | Evidence |
|---|---|
| [[I27]] default-on reuse | [[EXP-INT3]] (3 pairs, −1.6/−1.8/−2.2%, gates pass) |
| [[I40]] bounded CTF cache (opt-in) | [[EXP-INT3]] (cache-on run passes gates), [[EXP-Q6-PARITY]] (byte parity), [[EXP-Q6-BG]] |
| [[I52]] generation eviction, 512 MiB cap | [[EXP-I52]] (beta-gal −4.52% median, 3 pairs; ribosome engaged, one pair, schedule divergence) |

---

## v1 — relion-opt-v1

- **Tag:** `relion-opt-v1`, an immutable annotated tag (2026-11-22).
- **Commit:** `ac37b9d83430d4f4ade8265adea1c06aa3f90c16` (branch `opt/int2`).
- **Reference source:** `opt/base` at `7fcce36385c9ea72f24cb2c102fad37190b2ffa2`; upstream is RELION `afdd8167` (5.1.1).
- **Build:** `testbed/builds/INT2-bench` (Benchmarking, CUDA 13.2, sm_89). Historical exact build receipts are incomplete ([[EXP-V1-CODE]]).

### Release notes

relion-opt v1 speeds up GPU (CUDA) 3D auto-refinement in RELION 5.1.1 **without changing scientific settings or results**. On the beta-galactosidase L3 benchmark (4,501 particles, 2 MPI followers × 4 threads, one RTX 2000 Ada GPU, unchanged flags), a full auto-refine takes about **234 s instead of about 601 s (~2.57× faster)**. Final resolution is unchanged: corrected masked FSC 3.0099 Å at 0.143 and 3.4939 Å at 0.5, within the project's 0.10 Å limit. No new command-line options are required; the improvements are on by default in the CUDA path.

What changed:
- **Faster coarse GPU scoring ([[K1]]):** a register-tiled kernel replaces the original coarse difference kernel. This was the largest GPU cost.
- **Faster back-projection and weighted averaging ([[K2]]):** better GPU launch utilisation, from 659 → 29 µs (backprojection) and 338 → 7.7 µs (wavg) per particle in the measured case.
- **Fewer GPU synchronisations and copies ([[Q5]]):** 63 → 17 synchronisations per particle in the measured scope.
- **Event recycling ([[Q0]]):** CUDA events are pooled instead of created and destroyed per allocation, which removes driver lock waits.
- **Faster local-search prior selection ([[H2]]):** allocation-heavy host code is replaced; E-step −27% in the local-search regime.
- **Parallel angular-error setup ([[H1]]):** this serial host step now runs on OpenMP threads, deterministically.

Notes and limitations:
- The isolated gains above don't add up to the headline; only the integrated 234 s measurement is the release claim.
- The tag annotation's "4.39×, 137 s" figure used extra flags, MPS and more MPI ranks ([[EXP-V1-SETUP]]). It is a setup result, not a code-only speedup, and is not claimed.
- Schedule experiments that are present in the tree are not accepted defaults. For example, [[D1]] subset warm-start is not enabled by default.
- Not in v1: [[I14]]/[[I16]] (descendant candidate), the [[I40]]/[[I52]] CTF cache, and [[I27]] accuracy reuse.

### Evidence

| Accepted change | Limitation / effect as reported | Evidence |
|---|---|---|
| [[Q0]] | Driver waits around per-allocation events; event recycling. Historical L5 isolated E-step −13% at j8, not integrated n3/j4 attribution. | [[EXP-V1-ISOLATED]] |
| [[Q5]] | Excess waits and copies; 63 → 17 syncs/particle in recorded scope, not a wall estimate. | [[EXP-V1-ISOLATED]] |
| [[H1]] | Serial angle-error setup; deterministic OpenMP path; no separate wall credit. | [[EXP-V1-ISOLATED]] |
| [[H2]] | Allocation-heavy local prior selection; L5 E-step −27% in the measured regime. | [[EXP-V1-ISOLATED]] |
| [[K1]] | Coarse CUDA scoring; isolated G3/L5 kernel and E-step gains do not add to the headline. | [[EXP-V1-ISOLATED]] |
| [[K2]] | Poor backprojection/wavg launch utilization; L5 E-step −13.8%; backprojection 659 → 29 µs and wavg 338 → 7.7 µs per particle in the reported fixture. | [[EXP-V1-ISOLATED]] |

Headline measurement: pinned L3 control 601.2 / 603.4 s versus one integrated 234.3 s run ([[EXP-V1-CODE]]).
