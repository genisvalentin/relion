---
tags: [relion, cuda, optimization, tier-1]
status: proposed
impact: high
risk: low
files: [src/ml_optimiser.cpp, src/exp_model.h, src/rwMRC.h, src/ml_optimiser_mpi.cpp]
---
# T1: [PROPOSED] Cache Each Particle's Fourier Transform — Do the Least Work First (RAM Cache), On-Disk MRC Mode-4 Stacks as an Optional, Now Size-Neutral Extension

> [!warning] Revision round 6 (2026-11-21)
> **Keep Step 1** (RAM cache, work package Q6; prerequisite for C4/A2). Step 2 (on-disk mode-4) is deprioritised. #2 is merged here.


> Direct follow-up investigation (no delegation). Responds to: "Would it make sense to extract particles in an mtz stack format? Would this optimize computation by skipping fourier transforms?" Verified against `3dem/relion` @ `afdd81670886e26362bd9d6d006f3e06ab481765`.

## Bottleneck & Root Cause (with exact file:line references)

**Confirmed: RELION recomputes each particle's raw forward FFT from scratch on every single refinement iteration, even with RAM pre-caching enabled.**

The one raw (unshifted, un-CTF-modulated) forward transform of a particle image happens inside `getFourierTransformsAndCtfs()` (`src/ml_optimiser.cpp:5860`):
```cpp
// src/ml_optimiser.cpp:6399
transformer.FourierTransform(img(), Faux);
```
This is reached via `precalculateShiftedImagesCtfsAndInvSigma2s()` (called at `src/ml_optimiser.cpp:7179` and `8310`, both inside the per-particle, per-iteration E-step path audited in [[T2-Two-Pass-Redundant-CTF-Eval]]), which itself runs inside `expectationSomeParticles()`, called fresh from `MlOptimiserMpi::expectation()` every time `iterate()` loops (`src/ml_optimiser_mpi.cpp:3852-3928`, `expectation();` at line 3928, inside the per-iteration body). A typical auto-refine run has 20-30+ iterations; **the exact same FFT, on exactly the same pixel data, is recomputed 20-30+ times.**

This redundancy survives even `--preread_images` (`do_preread_images`, `src/ml_optimiser.cpp:476`, "read all particles into memory"): checked `ExpParticle` directly (`src/exp_model.h:92-121`) — its only image-related field is `MultidimArray<float> img` (`src/exp_model.h:103`), raw real-space pixels. **There is no Fourier-domain field anywhere in `ExpParticle`/`ExpImage`.** `--preread_images` only removes the repeated *disk read*; the repeated *FFT* happens regardless, every iteration, for every particle, whether pixels came from RAM or disk:
```cpp
// src/ml_optimiser.cpp:6169-6178 — preread path still produces a plain real-space Image<RFLOAT>
if (do_preread_images)
{
    img().reshape(mydata.particles[part_id].img);
    FOR_ALL_DIRECT_ELEMENTS_IN_MULTIDIMARRAY(mydata.particles[part_id].img)
        DIRECT_MULTIDIM_ELEM(img(), n) = (RFLOAT)DIRECT_MULTIDIM_ELEM(mydata.particles[part_id].img, n);
}
// ... later, unconditionally: transformer.FourierTransform(img(), Faux);  (line 6399)
```
Nothing invalidates this cacheability within a run: there is no CTF refinement inside `ml_optimiser.cpp`'s own iteration loop (`grep`-checked for `do_ctf_refine`/`refine_defocus`/`fit_defocus` — zero hits; CTF refinement is always a separate external job run between `relion_refine_mpi` invocations, never inside one), and the raw particle pixels are fixed by extraction before the job starts. So the base FFT is a pure, provable iteration-invariant within a single auto-refine job.

**On MTZ specifically: RELION has zero existing MTZ support, and the format is a structural mismatch for this data.** `grep`-checked the entire source tree for `.mtz`/`MTZ` — no hits anywhere. MTZ (CCP4's crystallographic reflection format) stores a *sparse, symmetry-reduced list* of unique `(h,k,l)` reflections with per-reflection amplitude/phase/sigma columns — designed for a 3D reciprocal lattice with crystallographic point-group symmetry collapsing most reflections to a redundant equivalent. A single 2D particle projection's Fourier transform has **no such symmetry to exploit** (symmetry belongs to the *reconstructed 3D map*, already handled by `sampling.symmetryGroup()` elsewhere, not to an individual projection image) and needs a **dense**, regular Cartesian grid of complex values — exactly what `FourierTransformer` already produces in memory as `MultidimArray<Complex>`. Adopting literal MTZ (sparse reflection list, random-access-by-index column store) for a dense per-pixel grid would be strictly worse than just storing the complex array directly.

**The right vehicle for "store a particle's Fourier transform" already exists in the MRC spec — but RELION's own reader explicitly refuses it today.** MRC modes 3 and 4 are the format's native complex-number modes. `readMRC()`'s mode switch hard-codes a rejection:
```cpp
// src/rwMRC.h:208-211
case 3:
    REPORT_ERROR("readMRC: only real-space images may be read into RELION.");
case 4:
    REPORT_ERROR("readMRC: only real-space images may be read into RELION.");
```
This is a **deliberate, explicit guard**, not a missing feature nobody built — implementing pre-transformed particle stacks means removing/replacing this guard, not merely "adding a new idea."

## Current Code Pattern

```cpp
// src/ml_optimiser.cpp:6399 — recomputed from scratch every iteration, for every particle
transformer.FourierTransform(img(), Faux);
```
```cpp
// src/exp_model.h:92-121 — ExpParticle has a raw-pixel cache field, no Fourier-domain field
class ExpParticle {
public:
    long int id;
    FileName name;
    MultidimArray<float> img;   // <-- raw pixels only, cached by --preread_images
    // ... no Complex-valued field anywhere in this class
};
```
```cpp
// src/rwMRC.h:208-211 — explicit block on reading MRC's native complex modes
case 3: REPORT_ERROR("readMRC: only real-space images may be read into RELION.");
case 4: REPORT_ERROR("readMRC: only real-space images may be read into RELION.");
```

## Proposed Optimization Strategy (with concrete diff or pseudocode)

**Step 1 (low cost, no format change, gets most of the benefit) — cache the Fourier transform in RAM, analogous to `--preread_images`.**
```cpp
// src/exp_model.h: add a Fourier-domain cache field alongside the existing raw-pixel one
class ExpParticle {
    // ... existing fields ...
    MultidimArray<float> img;          // existing: raw pixels, cached by --preread_images
    MultidimArray<Complex> Fimg_cache; // NEW: this particle's base FFT, computed once
    bool Fimg_cache_valid = false;
};
```
```cpp
// src/ml_optimiser.cpp, inside getFourierTransformsAndCtfs, replacing the unconditional transform:
if (do_cache_ffts && mydata.particles[part_id].Fimg_cache_valid) {
    Faux = mydata.particles[part_id].Fimg_cache;           // reuse: skip the FFT entirely
} else {
    transformer.FourierTransform(img(), Faux);             // existing line 6399, unchanged
    if (do_cache_ffts) {
        mydata.particles[part_id].Fimg_cache = Faux;
        mydata.particles[part_id].Fimg_cache_valid = true;  // cached for all subsequent iterations
    }
}
```
This needs no new file format, no change to `rwMRC.h`, and no change to the Extract job — it is a pure in-memory optimization, gated behind a new flag (`--cache_ffts`, off by default, analogous in spirit to `--preread_images`) so memory-constrained runs can opt out. Memory cost: one additional `Complex` array per particle, same half-transform shape `(N/2+1) x N` confirmed in the Disk Space Analysis below — essentially the same total bytes as the real-space image `--preread_images` already holds, not meaningfully more.

**Step 2 (higher cost, genuine on-disk format work, subsumes [[T1-Multi-Resolution-Particle-Stack-IO]]'s Option B) — write pre-transformed stacks using MRC's own complex modes, not a new format.**
If Step 1's RAM cost is prohibitive for very large particle counts, or if skipping the FFT on the *first* iteration also matters, extend the Extract job to optionally write particle stacks in MRC mode 4 (32-bit complex) instead of mode 2 (32-bit float real-space) — reusing the existing MRC reader/writer infrastructure (`rwMRC.h`) rather than inventing anything new:
```cpp
// src/rwMRC.h — remove the hard block, add a complex read/write path:
case 4:
    datatype = ComplexFloat;   // NEW datatype branch, mirroring the existing Float (mode 2) path
    break;
// write path: header->mode = 4; when writing a MultidimArray<Complex> stack
```
```cpp
// src/preprocessing.cpp — Extract job, new option alongside existing do_rescale:
if (do_write_fourier_stack) {
    FourierTransformer transformer;
    MultidimArray<Complex> Fpart;
    transformer.FourierTransform(Ipart(), Fpart);
    // write Fpart to the mode-4 MRC stack instead of (or alongside) the real-space one
}
```
`ml_optimiser.cpp`'s read path then reads `Faux` directly from this stack instead of calling `transformer.FourierTransform()` at all — genuinely skipping the FFT on every iteration including the first, at the cost of a one-time Extract-job pass and (per particle) roughly the same disk footprint as today's real-space stack (complex storage is ~2x a same-resolution real array, but if combined with [[T1-Multi-Resolution-Particle-Stack-IO]]'s per-tier truncation, the coarse tiers are far smaller regardless).

**Step 2 also answers the earlier partial-resolution-read question more precisely than [[T1-Multi-Resolution-Particle-Stack-IO]]'s Option A did.** That note concluded real-space MRC pixels cannot be meaningfully byte-truncated for a clean lower-resolution read, because real-space pixels are not frequency-ordered. **Fourier-space storage is exactly the representation where that becomes possible**, since coefficients are naturally indexed by spatial frequency — a resolution-limited read genuinely can skip reading/decoding the high-frequency coefficients, provided the on-disk layout groups low-frequency coefficients contiguously (FFTW's standard wrap-around/quadrant layout clusters low frequencies near the array edges/DC corner, which gets most of the benefit for modest crop ratios, but an exactly shell-sorted re-layout would be needed for a precise, resolution-radius-exact partial read — a modest additional engineering step on top of Step 2, not a different idea).

## Disk Space Analysis: Do Modes 3/4 Cost More Space? — No, Mode 4 Is Size-Neutral; Mode 3 Is Smaller but Lossy

Checked directly against the MRC2014 specification (ccpem.ac.uk/mrc-format/mrc2014) and RELION's own FFT output layout — the answer depends entirely on whether the *full* dense complex array is stored or the *non-redundant half* RELION already computes internally.

**RELION's `FourierTransformer` already produces the non-redundant (Hermitian) half, not a full dense array — confirmed in its own documentation comment:**
```cpp
// src/fftw.h:83 — for an NxN real image's forward transform:
// kx = [0, 1, 2, 3], XSIZE = 4 = N/2 + 1      <- only the non-redundant half of one axis is stored
// ky = [0, 1, 2, 3, -2, -1], YSIZE = 6         <- the other axis keeps its full extent
```
This is standard real-to-complex FFT behavior (a real-valued image's Fourier transform is Hermitian-symmetric, `F(-k) = conj(F(k))`, so half the spectrum is fully redundant) and it is exactly the array shape (`(N/2+1) x N` complex values) that `transformer.FourierTransform(img(), Faux)` already produces today in memory — no new computation needed to get this shape, only a decision to write it to disk instead of discarding it after use.

**MRC2014 spec, confirmed via official documentation (ccpem.ac.uk/mrc-format/mrc2014):**
- Mode 2 (today's particle stacks): 32-bit real, **4 bytes/pixel**.
- Mode 4: "complex 32-bit reals" — a (real, imaginary) float32 pair, **8 bytes per complex value**.
- Mode 3: "complex 16-bit integers" — a (real, imaginary) int16 pair, **4 bytes per complex value**.
- Per the format's own documentation, the file is free to store either a full or a half transform — "a half transform is not expanded" — so RELION, as the writer, chooses the shape; writing the half-transform RELION already computes is a natural, not forced, choice.

**The arithmetic, for an N x N particle box:**

| Representation | Shape | Bytes/pixel | Total bytes | vs. today's mode-2 real stack |
|---|---|---|---|---|
| Today: mode 2, real-space | N x N | 4 | `4N²` | baseline |
| Mode 4, **full dense** complex (naive, not what RELION computes) | N x N | 8 | `8N²` | **2x larger** |
| Mode 4, **half-transform** (what `FourierTransformer` already produces) | (N/2+1) x N | 8 | `≈4N² + 8N ≈ 4N²` for large N | **size-neutral** |
| Mode 3, half-transform, 16-bit | (N/2+1) x N | 4 | `≈2N² + 4N ≈ 2N²` | **~2x smaller**, but lossy (see risk below) |

**Answer: no, if RELION writes the half-transform it already computes internally (the natural, lowest-effort choice), mode-4 complex storage costs essentially the same disk space as today's real-space float32 stacks — not double.** The earlier draft of this note incorrectly assumed a full dense complex array; corrected here. Mode 3 would be smaller still, but at reduced per-coefficient numeric precision (16-bit integers for both real and imaginary parts) — the same category of risk already flagged for FP16 compute in [[T1-Mixed-Precision-Feasibility]], except baked into the *stored data itself* rather than an intermediate kernel step, which is harder to recover from (every downstream computation inherits the quantization, not just one kernel pass). Not recommended as a default; mode 4 (size-neutral, full float32 precision) is the right choice if Step 2 is pursued at all.

## Validation & Numerical/Behavioral Stability Risks

| Risk | Severity | Mitigation |
|---|---|---|
| Step 1: cached `Faux` silently stale if raw pixels ever change mid-run (e.g. a future feature adds in-job polishing/CTF refinement) | Medium | Gate `Fimg_cache_valid` invalidation on any code path that mutates `mydata.particles[part_id].img`; today none exists (confirmed), but the flag makes future violations loud rather than silent |
| Step 1: added memory (~1x extra per particle) stacks with `--preread_images`'s existing RAM requirement for very large datasets | Medium | Make `--cache_ffts` independently togglable from `--preread_images`; document the combined RAM estimate in the CLI help text (mirroring the existing `--preread_images` "Be careful you have enough RAM" warning, `src/ml_optimiser.cpp:476`) |
| Step 2: new MRC mode-4 write/read path is new, moderately-trafficked I/O code — a bug here corrupts particle data silently | High | Round-trip test (write mode-4, read back, inverse-FFT, compare to original real-space image within float precision) before enabling in any production Extract job; keep the real-space mode-2 path as the default, mode-4 opt-in |
| Step 2: mode-3 (16-bit complex) variant trades disk space for coefficient precision, if ever used instead of the size-neutral mode-4 default | Medium | Default to mode 4 (float32, size-neutral per the Disk Space Analysis above); only consider mode 3 for explicitly space-constrained deployments, with explicit validation that 16-bit coefficient quantization does not measurably affect diff2/FSC outcomes |
| Validation protocol | — | Step 1: confirm bit-identical `exp_local_Fimgs_shifted`/diff2 results with and without the cache (it must be a pure memoization, zero numerical difference) on a fixed test run. Step 2: confirm round-trip fidelity of the new mode-4 path, then confirm identical FSC/throughput vs. Step 1's RAM-only cache on a controlled benchmark before preferring the more invasive on-disk approach |

## Related Notes

- [[00-MOC-RELION-CUDA-Optimization]]
- [[T1-Multi-Resolution-Particle-Stack-IO]]
- [[T2-Two-Pass-Redundant-CTF-Eval]]
- [[T3-Per-Particle-Adaptive-Budget-and-Convergence]]
- [[T3-Per-Particle-CTF-Envelope-Fourier-Cutoff]]
