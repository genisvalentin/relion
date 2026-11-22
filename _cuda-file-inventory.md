# CUDA Acceleration Layer — File Inventory

> For inclusion in [[00-MOC-RELION-CUDA-Optimization]]
> Path prefix: `src/acc/cuda/`

## `src/acc/cuda/` — Top-level files

| File | Lines | Purpose |
|------|------:|---------|
| `cuda_autopicker.cu` | 1156 | Full GPU implementation of particle auto-picking (LoG + reference-based); contains CUDA kernel launches for cross-correlation and peak detection |
| `cuda_autopicker.h` | 99 | `AutoPickerCuda` class declaration; wraps device setup, projectors, and stream management for auto-picking |
| `cuda_backprojector.cu` | 7 | Thin compilation unit that includes `src/acc/acc_backprojector.h` to force separate CUDA object compilation of the backprojector |
| `cuda_benchmark_utils.cu` | 118 | Non-concurrent Linux timing utilities (`relion_timer`): `tic`/`toc` via `clock_gettime`; used to instrument the E-step |
| `cuda_benchmark_utils.h` | 73 | `relion_timer` class declaration and inline helpers for named timing regions |
| `cuda_fft.h` | 334 | `CudaFFT` class: cuFFT plan management, forward/inverse transforms, and cuFFT error-to-string mapping |
| `cuda_helper_functions.cu` | 29 | Explicit instantiation translation unit for templated CUDA helper functions defined in headers |
| `cuda_mem_utils.h` | 88 | `AccPtr<T>` forward declaration and memory-layout utilities; unified host/device pointer abstraction |
| `cuda_ml_optimiser.cu` | 299 | Core: `MlDeviceBundle::setupFixedSizedObjects`, `setupTunableSizedObjects`, `MlOptimiserCuda::resetData` (stream creation), and `doThreadExpectationSomeParticles` |
| `cuda_ml_optimiser.h` | 146 | `MlDeviceBundle` (owns projectors, backprojectors, allocator, coarse plans) and `MlOptimiserCuda` (owns `classStreams`, transformers) class declarations |
| `cuda_projector.cu` | 5 | Thin compilation unit for the projector; forces separate CUDA build of `src/acc/acc_projector.h` |
| `cuda_projector_plan.cu` | 16 | `AccProjectorPlan` implementation: Euler matrix precomputation and orientation-sampling plan construction on the GPU |
| `cuda_settings.h` | 155 | CUDA error-handling macros (`HANDLE_ERROR`, `DEBUG_HANDLE_ERROR`), device capability guards, and CUDA-to-string utilities |
| `cuda_utils_cub.cuh` | 359 | CUB-backed GPU utilities: `sortOnDevice` (radix sort), prefix-sum, and reduction wrappers over `AccPtr` arrays |
| `custom_allocator.cuh` | ~620 | `CudaCustomAllocator`: single-slab pool allocator with first-fit + alignment, doubly-linked free list, coalescing, deferred-free via `cudaEvent_t`, OMP mutex; fallback to per-call `cudaMalloc` when `totalSize==0` |
| `shortcuts.cuh` | 71 | `CudaShortcuts` namespace: `cpyDeviceToHost`, `cpyHostToDevice`, `memInit`, `printMemInfo` — thin typed wrappers around `cudaMemcpy` / `cudaMemset` |

## `src/acc/cuda/cuda_kernels/` — Device kernel headers

| File | Lines | Purpose |
|------|------:|---------|
| `BP.cuh` | 826 | Backprojection CUDA kernels: `cuda_kernel_backproject2D` and `cuda_kernel_backproject3D`; performs gridded direct Fourier insertion with tri-linear interpolation onto the reconstruction volume |
| `cuda_device_utils.cuh` | 311 | Device-side utility functions: warp-shuffle reductions, atomic `floatAtomicAdd`, `blockReduceSum`; building blocks used by all other kernel files |
| `diff2.cuh` | 613 | Difference-squared (log-likelihood) CUDA kernels: `cuda_kernel_diff2_coarse` (coarse angular sampling, one thread per orientation) and `cuda_kernel_diff2_fine` (fine pass, with preloaded reference slices) |
| `helper.cu` | 843 | Explicit instantiations of templated helper kernels: Euler matrix constructors (`cuda_kernel_make_eulers_2D/3D`), weight-exponent kernels; forces separate compilation |
| `helper.cuh` | 1192 | Helper CUDA kernels: `cuda_kernel_weights_exponent_coarse/fine` (converts diff2 → weights), `cuda_kernel_make_eulers_2D/3D`, CTF application, translation shifts, normalisation utilities |
| `wavg.cuh` | 154 | Weighted-average kernel `cuda_kernel_wavg`: accumulates particle images scaled by posterior weights into the reconstruction sum-of-images and sum-of-weights arrays (precursor to backprojection) |
