---
tags: [relion, cuda, optimization, tier-2]
status: proposed
impact: high
risk: low
files:
  - src/ml_optimiser.cpp
---

# Two-Pass Coarse-to-Fine: Redundant CTF/Minvsigma2 Recomputation in Pass 1

> [!warning] Revision round 6 (2026-11-21)
> **Merged into #16.** The recompute is not redundant within an iteration; the real waste is the per-iteration particle FFT (work package Q6). See [[04-Revision-Round-6]].


## Bottleneck & Root Cause (with exact file:line references)

`MlOptimiser::doThreadExpectationSomeParticles` runs a two-pass coarse-to-fine sampling loop (`src/ml_optimiser.cpp:4563–4618`). Each pass calls `getAllSquaredDifferences(..., exp_ipass, exp_current_oversampling, ...)` (`ml_optimiser.cpp:4581`) then `convertAllSquaredDifferencesToWeights(...)` (`ml_optimiser.cpp:4601`), followed by a single `storeWeightedSums(...)` (`ml_optimiser.cpp:4689`).

Inside `getAllSquaredDifferences`, the first action is an unconditional call to `precalculateShiftedImagesCtfsAndInvSigma2s(false, false, ...)` (`ml_optimiser.cpp:7179`), which resolves the image size (`ml_optimiser.cpp:6822–6840`):
```cpp
if (strict_highres_exp > 0.)
    exp_current_image_size = image_coarse_size[optics_group];
else if (adaptive_oversampling > 0)
    exp_current_image_size = (exp_current_oversampling == 0)
        ? image_coarse_size[optics_group]   // pass 0
        : image_current_size[optics_group]; // pass 1
```
and guards recomputation on a size-change check (`ml_optimiser.cpp:6842–6843`):
```cpp
bool do_ctf_invsig = (exp_local_Fctf.size() > 0)
    ? YSIZE(exp_local_Fctf[0]) != exp_current_image_size : true;
bool do_masked_shifts = (do_ctf_invsig || nr_shifts != exp_local_Fimgs_shifted[0].size());
```
Because pass 0 leaves `exp_local_Fctf` at coarse size and pass 1 demands fine size, `do_ctf_invsig` is always `true` at the start of pass 1, triggering a full recompute of:

| Work item | Location | Cost |
|-----------|----------|------|
| `windowFourierTransform(exp_Fctf[img_id], exp_local_Fctf[img_id], fine_size)` | `ml_optimiser.cpp:6881` | O(N^2) per image |
| `exp_local_Minvsigma2` rebuild loop | `ml_optimiser.cpp:6862-6880` | O(N^2) per particle |
| Fine-size pre-shifted image variants | `ml_optimiser.cpp:6945-7030` | O(N^2 x N_trans) |

`storeWeightedSums` (`ml_optimiser.cpp:8310`) also calls the helper with `(true,true)`, but since it reuses `image_current_size` (same as pass 1), `do_ctf_invsig=false` there — no extra CTF/Minvsigma2 recompute, only the full unmasked shift array.

**Net waste per particle per iteration**: one full windowFourierTransform+Minvsigma2 recompute at fine resolution, triggered purely because pass 0 left the cache at coarse size.

## Current Code Pattern

```cpp
// ml_optimiser.cpp:4563-4618 — two-pass loop
for (int exp_ipass = 0; exp_ipass < nr_sampling_passes; exp_ipass++)
{
    exp_current_oversampling = (exp_ipass == 0) ? 0 : adaptive_oversampling;
    getAllSquaredDifferences(part_id, ibody, exp_ipass, exp_current_oversampling, ...);
    convertAllSquaredDifferencesToWeights(part_id, ibody, exp_ipass, exp_current_oversampling, ...);
}
storeWeightedSums(...);
```
```cpp
// ml_optimiser.cpp:7179 and 6842-6881 — recompute triggered both passes, guard fires every pass-1
precalculateShiftedImagesCtfsAndInvSigma2s(false, false, part_id, exp_current_oversampling, ...);
bool do_ctf_invsig = YSIZE(exp_local_Fctf[0]) != exp_current_image_size; // true in pass 1
if (do_ctf_invsig) {
    windowFourierTransform(exp_Fctf[img_id], exp_local_Fctf[img_id], exp_current_image_size);
    // full Minvsigma2 rebuild loop
}
```

## Proposed Optimization Strategy (with concrete C++/CUDA pseudocode or patch diff)

Pre-warm both coarse and fine CTF + Minvsigma2 before the two-pass loop, caching the fine versions so pass 1 skips the recompute:

```cpp
std::vector<MultidimArray<RFLOAT>> exp_fine_Fctf;
MultidimArray<RFLOAT>              exp_fine_Minvsigma2;

if (adaptive_oversampling > 0 && nr_sampling_passes == 2)
{
    precalculateShiftedImagesCtfsAndInvSigma2s(
        /*do_also_unmasked=*/false, /*is_for_store_wsums=*/false,
        part_id, adaptive_oversampling, metadata_offset, ...,
        dummy_shifts, exp_fine_Fctf, exp_local_sqrtXi2, exp_fine_Minvsigma2, ...);
}

for (int exp_ipass = 0; exp_ipass < nr_sampling_passes; exp_ipass++)
{
    exp_current_oversampling = (exp_ipass == 0) ? 0 : adaptive_oversampling;
    if (exp_ipass == 1 && adaptive_oversampling > 0)
    {
        exp_local_Fctf       = exp_fine_Fctf;       // O(N^2) swap, not recompute
        exp_local_Minvsigma2 = exp_fine_Minvsigma2;  // O(N^2) swap
    }
    getAllSquaredDifferences(...);     // do_ctf_invsig=false in pass 1 -> no CTF redo
    convertAllSquaredDifferencesToWeights(...);
}
```
Simpler alternative: add a `bool precomputed_fine_ctf` flag inside `precalculateShiftedImagesCtfsAndInvSigma2s` that short-circuits the rebuild when called for pass 1, reusing values stored from an earlier fine-oversampling call.

## Validation & Numerical Stability Risks

- Bit-exact equivalence with current code: the bypassed `windowFourierTransform` is a deterministic crop at a fixed resolution ring; Minvsigma2 values are identical regardless of when built.
- `sigma2_noise`, `image_current_size`, `exp_Fctf` are fixed for a given particle within one E-step call; none change between passes.
- GPU path: coarse-pass CTF is baked into the per-pixel `corr_img` buffer uploaded once per particle; fine pass re-uploads a new `corr_img` — the same pre-warming logic applies there.
- Regression test: compare `exp_local_Mweight` after pass-1 `convertAllSquaredDifferencesToWeights`, with and without the patch, using a saved STAR + reference. Expect bit-exact match.

## Related Notes

- [[00-MOC-RELION-CUDA-Optimization]]
- [[T1-Multi-Resolution-Particle-Stack-IO]]
- [[T1-Precomputed-Fourier-Particle-Stacks]]
