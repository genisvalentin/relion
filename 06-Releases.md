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
| v1 | `relion-opt-v1` | `ac37b9d83430d4f4ade8265adea1c06aa3f90c16` | 2026-11-22 | 601 s → 234 s (~2.57×), resolution matched |

---

## Unreleased — `opt/int3` @ `c1424c86` (not tagged)

Merged and qualified since v1, but not yet released:
- [[I27]]: projection reuse in accuracy estimation, on by default inside its qualified scope ([[EXP-INT3]]).
- [[I40]]: CTF coefficient cache, opt-in ([[EXP-INT3]]).
- [[I52]]: cache eviction and 512 MiB cap, opt-in ([[EXP-I52]]).

A release needs an integrator decision, a tag, and an entry here.

---

## v1 — `relion-opt-v1` {#REL-v1}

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
