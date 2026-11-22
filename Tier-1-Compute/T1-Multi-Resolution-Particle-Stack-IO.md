---
tags: [relion, cuda, optimization, tier-1]
status: proposed
impact: high
risk: medium
files: [src/rwMRC.h, src/image.h, src/preprocessing.cpp, src/preprocessing.h, src/ml_optimiser.cpp]
---
# T1: Reading Particle Stacks at Reduced Resolution Needs a Pre-Built Multi-Scale Representation — Fourier Cropping Alone Saves No I/O

> [!warning] Revision round 6 (2026-11-21)
> **Dropped:** subsumed by #26-C4 (GPU-resident whitened cache).


> Direct follow-up investigation (no delegation). Responds to: "could you read mrc stacks in a way that saves read and write times when not the full resolution is needed? Would it require an internal data representation...?" Verified against `3dem/relion` @ `afdd81670886e26362bd9d6d006f3e06ab481765`.

## Bottleneck & Root Cause (with exact file:line references)

**Confirmed directly: every per-particle resolution cutoff proposed so far in this audit ([[T3-Per-Particle-CTF-Envelope-Fourier-Cutoff]], [[T2-Two-Pass-Redundant-CTF-Eval]], and the `grad_ini_resol`/`grad_fin_resol` VDAM schedule in [[T2-VDAM-Gradient-Descent-Ideas-for-Auto-Refine]]) saves compute (FFT-domain kernel work) but saves ZERO disk I/O**, because the full-resolution real-space image is always read from disk and transformed BEFORE any Fourier cropping happens:

```cpp
// src/ml_optimiser.cpp:6192 — particle image read at its full, native box size
img.read(fn_img);
// ... only downstream of this does windowFourierTransform() crop in Fourier space
// (see T3-Per-Particle-CTF-Envelope-Fourier-Cutoff, T2-Two-Pass-Redundant-CTF-Eval) — by then the
// full-size read and its FFT have already happened.
```

**Why a smaller byte-range read cannot give a correct lower-resolution image directly, confirmed from the MRC reader itself.** `readMRC()` (`src/rwMRC.h:252`) already does efficient *slice-level* seeking for stacks — for particle `img_select` in a `.mrcs` stack it seeks directly to that slice's offset and reads only that slice's bytes, not the whole stack file:
```cpp
// src/rwMRC.h:524-527
fseek(fimg, 0, SEEK_END);
...
fseek(fimg, offset + datasize * img_select, SEEK_SET);   // offset = MRCSIZE + header->nsymbt (rwMRC.h:230, 477)
```
But within that one slice, the `datasize` bytes are a **row-major real-space pixel grid** — frequency content is not spatially sorted within the file, so there is no byte-prefix of a slice that corresponds to "just the low-frequency shells." Getting a properly band-limited, anti-aliased smaller image **requires reading every pixel of that slice, then Fourier-cropping** (exactly what `windowFourierTransform`-based approaches already do, downstream of the full read) — which is a compute-side saving, not an I/O-side one. A cheaper-but-lossy alternative (strided real-space subsampling via `fseek`, reading only every Nth row) *would* reduce bytes read, but introduces true aliasing (high-frequency real-space content folds into the subsampled low frequencies) rather than a clean Nyquist-limited crop — a materially different, lossier operation than every other resolution-cutoff idea in this audit, which all rely on clean Fourier-domain truncation.

**Confirmed: RELION already has the building block for a correct multi-resolution representation — it's just used as a whole-dataset, whole-job choice today, not a per-particle, intra-job one.** The Extract job's rescale option (`do_rescale`, `src/preprocessing.h:139`, driven by `scale` CLI parameter, `src/preprocessing.cpp:298-299`) already writes a separate, smaller-box, properly Fourier-cropped-and-inverse-transformed particle stack:
```cpp
// src/preprocessing.cpp:1303
if (do_rescale) rescale(Ipart, scale);   // proper band-limited resize, written to its own output stack
```
This is exactly the correct per-tier representation (a genuinely smaller file, with real I/O savings, no aliasing) — today a user runs this once to produce one binned stack for a separate, explicit "quick low-res pass" job, then re-extracts at full box size for a separate final job. There is no mechanism to maintain several resolution tiers of the *same* particle simultaneously and switch between them *automatically, per particle, within one run*.

## Current Code Pattern

```cpp
// src/ml_optimiser.cpp:6192 — always reads the single, full-box-size stack referenced by rlnImageName
img.read(fn_img);
```
```cpp
// src/preprocessing.cpp:1303 — the ALREADY-EXISTING proper-resize mechanism, run once, offline, per job
if (do_rescale) rescale(Ipart, scale);
```
```cpp
// src/rwMRC.h:524-527 — confirms slice-level (not whole-stack) seeking already happens;
// the unit of I/O granularity today is "one particle's full-box-size slice", not "one shell"
fseek(fimg, offset + datasize * img_select, SEEK_SET);
```

## Proposed Optimization Strategy (with concrete diff or pseudocode)

**Yes — this requires a genuine multi-scale on-disk representation; a single MRC file's real-space layout cannot provide it.** Two concrete designs, in increasing order of engineering cost:

**Option A (low cost, reuses existing `rescale()` machinery) — maintain N parallel pre-binned stacks, select which one to open per particle per tier.**
Run the Extract job's existing rescale path N times at the start of a project (e.g. box/4, box/2, box, matching the 3 `resolution_tier` levels already defined in [[T3-Per-Particle-CTF-Envelope-Fourier-Cutoff]]), producing `particles_tierA.mrcs`, `particles_tierB.mrcs`, `particles_tierC.mrcs` with a shared particle index. At read time:
```cpp
// src/ml_optimiser.cpp, replacing the single img.read(fn_img) call:
int tier = particle_quality[part_id].resolution_tier;  // from T3-Per-Particle-CTF-Envelope-Fourier-Cutoff
FileName fn_img_tiered = tiered_stack_path[tier][stack_id_of(part_id)];  // same slice index, different file
img.read(fn_img_tiered);
```
This gives REAL I/O savings (fewer bytes read, smaller decode) for coarse-tier particles, with correct, alias-free anti-aliasing baked in once at pre-processing time, using infrastructure that already exists (`rescale()`, `src/preprocessing.cpp:1303`). The cost is N x disk space (manageable: lower tiers are proportionally much smaller — a box/4 stack is ~1/64th the size of the full-box stack) and a one-time N-pass preprocessing cost.

**Option B (higher cost, new format) — a native pyramid/mip-mapped MRC-like container.**
A new file format storing progressively coarser versions of each particle contiguously (analogous to mip-mapped textures or pyramid TIFF/COG), so a reader can seek directly to the appropriately-sized block for a requested tier within ONE file, without the N-file management overhead of Option A, and without over-fetching finer levels. This would need a new header extension (per-level offsets/dimensions) and new read/write paths alongside `rwMRC.h`/`rwMRC.cpp`'s mode-2 float reader — a materially larger engineering lift than Option A, and not justified unless Option A's N-file disk/management overhead proves to be the actual bottleneck in practice.

**Recommendation: implement Option A first.** It reuses proven, already-correct RELION code (`rescale()`), requires no new file format, and directly plugs into the per-particle `resolution_tier` already designed in [[T3-Per-Particle-CTF-Envelope-Fourier-Cutoff]] — the same tier variable that already governs Fourier-domain cropping can now ALSO govern which physical file gets opened, closing the gap between "saves compute" (already designed) and "saves I/O" (what was asked here).

## Validation & Numerical/Behavioral Stability Risks

| Risk | Severity | Mitigation |
|---|---|---|
| A particle's `resolution_tier`/`ctf_cutoff_size` is now a PURE function of static metadata (`DeltafU`, optics) in [[T3-Per-Particle-CTF-Envelope-Fourier-Cutoff]] — after this note's split from the earlier design, it no longer mixes with behavioral state, so switching which file is opened is a one-time-per-optics-table decision, not a per-iteration one | Low (revised down after the split; was Medium when resolution_tier still mixed with behavior) | Compute the file tier once when the CTF-derived cutoff is computed; it never needs to be revisited mid-run unless the optics table itself changes |
| Reconstruction (backprojection) must still use full-resolution data for particles that will ultimately contribute real high-frequency signal | High | Per [[T3-Per-Particle-CTF-Envelope-Fourier-Cutoff]]'s Gold-Standard Guardrail ("Only the alignment comparison shrinks... both halfsets keep identical spectral completeness"): tiering (including which file is read) governs the E-step search only; `storeWeightedSums`'s final backprojection must read the full-resolution file regardless of the E-step's tier, so no particle's eventual map contribution is resolution-capped by this mechanism |
| N-file disk footprint and management (symlinks/paths per tier) adds operational complexity vs. today's single-stack-per-job model | Low | Lower tiers are small (box/4 ≈ 1/64 the bytes of full box); total overhead is dominated by the full-resolution copy already required today |
| Validation protocol | — | Benchmark wall-clock and I/O bytes-read for a full E-step pass under Option A vs. today's single-full-box-read baseline, at a fixed tier distribution; confirm final reconstruction FSC is unchanged (since reconstruction always reads full-resolution per the guardrail above) |

## Related Notes

- [[00-MOC-RELION-CUDA-Optimization]]
- [[T3-Per-Particle-CTF-Envelope-Fourier-Cutoff]]
- [[T2-Two-Pass-Redundant-CTF-Eval]]
- [[T2-VDAM-Gradient-Descent-Ideas-for-Auto-Refine]]
- [[T1-Precomputed-Fourier-Particle-Stacks]]
