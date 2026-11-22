---
tags: [relion, cuda, optimization, tier-2]
status: proposed
impact: medium
risk: low
files:
  - src/acc/acc_ml_optimiser.h
  - src/acc/acc_ml_optimiser_impl.h
  - src/acc/acc_ptr.h
---

# IndexedDataArray: Fragmented PCIe Transfers from Separate-Array Metadata Layout

> [!warning] Revision round 6 (2026-11-21)
> **Superseded by #24** (batched driver, GPU-resident cache). Only the free clean-ups remain.


## Bottleneck & Root Cause (with exact file:line references)

`IndexedDataArray` (`src/acc/acc_ml_optimiser.h:296`) holds per-weight orientation/translation index metadata as five independent `AccPtr` members:
```cpp
class IndexedDataArray
{
public:
    AccPtr<XFLOAT>  weights;
    AccPtr<size_t>  rot_id;
    AccPtr<size_t>  rot_idx;
    AccPtr<size_t>  trans_idx;
    AccPtr<size_t>  ihidden_overs;
};
```
Each has its own allocation and its own host->device transfer call. In `getAllSquaredDifferencesFine` (`src/acc/acc_ml_optimiser_impl.h:1748-1750`):
```cpp
FinePassWeights.rot_id.cpToDevice();    // FIXME: "this is not used"
FinePassWeights.rot_idx.cpToDevice();
FinePassWeights.trans_idx.cpToDevice();
```
Plus each of `N_classes` `FPCMask` entries transfers two more arrays (`acc_ml_optimiser_impl.h:1690-1693`):
```cpp
FPCMasks[exp_iclass].jobOrigin.deviceAlloc();
FPCMasks[exp_iclass].jobExtent.deviceAlloc();
FPCMasks[exp_iclass].jobOrigin.cpToDevice();
FPCMasks[exp_iclass].jobExtent.cpToDevice();
```
For `N_classes` classes this is `2*N_classes + 3` separate `cudaMemcpyAsync` launches per particle per fine pass (~5-10 us DMA setup overhead each). At 100 particles/batch and 4 classes that is ~1,100 DMA launches per batch.

`AccPtrBundle` (`src/acc/acc_ptr.h:1547`) was designed for exactly this consolidation (packs multiple `AccPtr` into one contiguous allocation, one DMA call) but its use for the index arrays was commented out, with no explanation:
```cpp
// acc_ml_optimiser_impl.h:1678-1679 (commented out)
//bundleD2.pack(FPCMasks[exp_iclass].jobOrigin);
//bundleD2.pack(FPCMasks[exp_iclass].jobExtent);
//bundleD2.cpToDevice();   // line 1745 — also commented out
```
The `rot_id` transfer remains annotated with `//FIXME this is not used` at line 1748.

## Current Code Pattern

```cpp
// acc_ml_optimiser_impl.h:1604-1612 — AllEulers IS already bundled (reference pattern)
AccPtrBundle AllEulers = ptrFactory.makeBundle();
AllEulers.setSize(9 * FineProjectionData.orientationNumAllClasses * sizeof(XFLOAT));
AllEulers.allAlloc();
AllEulers.pack(eulers[exp_iclass - sp.iclass_min]);   // bundled
AllEulers.cpToDevice();                                // one DMA transfer

// But index arrays are NOT bundled:
FinePassWeights.rot_id.cpToDevice();    // 1st DMA launch (unused — FIXME)
FinePassWeights.rot_idx.cpToDevice();   // 2nd DMA launch
FinePassWeights.trans_idx.cpToDevice(); // 3rd DMA launch
// + 2 x N_class DMA launches for FPCMasks[*].jobOrigin / jobExtent
```

## Proposed Optimization Strategy (with concrete C++/CUDA pseudocode or patch diff)

Re-enable and complete `AccPtrBundle` consolidation for `FinePassWeights` index arrays and `FPCMasks`, mirroring the existing `AllEulers` pattern.

```cpp
// Step 1 — compute total bundle size before the class loop
size_t idx_bytes = dataSize * (sizeof(size_t) * 3); // rot_idx, trans_idx, ihidden_overs
size_t mask_bytes = 0;
for (int c = sp.iclass_min; c <= sp.iclass_max; c++)
    mask_bytes += FPCMasks[c].jobNum * sizeof(size_t) * 2;
AccPtrBundle indexBundle = ptrFactory.makeBundle();
indexBundle.setSize(idx_bytes + mask_bytes);
indexBundle.allAlloc();

// Step 2 — pack inside per-class loop (replaces lines 1686-1693)
indexBundle.pack(FPCMasks[exp_iclass].jobOrigin);
indexBundle.pack(FPCMasks[exp_iclass].jobExtent);

// Step 3 — pack FinePassWeights index arrays, one transfer (replaces lines 1748-1750)
// FinePassWeights.rot_id — drop entirely (confirmed unused, FIXME at line 1748)
indexBundle.pack(FinePassWeights.rot_idx);
indexBundle.pack(FinePassWeights.trans_idx);
indexBundle.pack(FinePassWeights.ihidden_overs);
indexBundle.cpToDevice();   // ONE DMA launch for all index metadata
```
Expected improvement: for a 4-class fine pass with 10,000 significant weights, DMA launch count drops from 11 to 2 (AllEulers + indexBundle) — roughly 63 us/particle/fine-pass saved at ~7 us/launch, most impactful when batches are small or kernels are fast (coarse pass).

## Validation & Numerical Stability Risks

- No numerical impact — only transfer order/allocation strategy changes; values are identical.
- `AccPtrBundle::pack()` calls `freeIfSet()` on each constituent `AccPtr` and replaces pointers with bundle offsets; ensure no code path accesses the old per-array device pointers after packing. The existing `AllEulers` bundle demonstrates the pattern is safe.
- SYCL path: `setStreamAccType` calls on individual `FPCMasks` members must be applied to the bundle instead, or retained on members before packing.
- The bundle must be fully populated (all classes packed) before `cpToDevice()`; move the single call to after the class loop, matching `AllEulers.cpToDevice()` placement.
- Regression test: compare `FinePassWeights.rot_idx`/`trans_idx` on device (via `cpToHost` after kernel) between patched and unpatched builds on a single test particle — expect bit-exact match.

## Related Notes

- [[00-MOC-RELION-CUDA-Optimization]]
