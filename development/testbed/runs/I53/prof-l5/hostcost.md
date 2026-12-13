# Host cost attribution — /opt/relion-opt-tools/testbed/runs/I53/prof-l5/prof.sqlite

CPU samples: 11484

## 1. CPU samples by leaf module

| module | samples | share |
|---|---|---|
| `relion_refine` | 3577 | 31.1% |
| `libToolsInjection64.so` | 2981 | 26.0% |
| `libc.so.6` | 1433 | 12.5% |
| `libfftw3.so.3.6.10` | 1320 | 11.5% |
| `libcuda.so.595.99.02` | 1044 | 9.1% |
| `libcupti.so.13.2` | 371 | 3.2% |
| `[kernel.kallsyms]` | 353 | 3.1% |
| `libm.so.6` | 254 | 2.2% |
| `libcudart.so.13.2.86` | 65 | 0.6% |
| `[vdso]` | 20 | 0.2% |
| `libToolsInjectionMemoryAllocator.so` | 19 | 0.2% |
| `libstdc++.so.6.0.33` | 16 | 0.1% |

## 2. Samples inside CUDA runtime/driver (1480, 12.9%) by first RELION frame outside wrappers

| RELION call site | samples | share of all |
|---|---|---|
| `MlOptimiserCuda::doThreadExpectationSomeParticles(int)` | 629 | 5.5% |
| `void cudaCpyDeviceToHost<float>(float*, float*, unsigned long, CUstream_st*&)` | 199 | 1.7% |
| `void cudaCpyDeviceToHost<float2>(float2*, float2*, unsigned long, CUstream_st*&)` | 105 | 0.9% |
| `(no RELION frame)` | 99 | 0.9% |
| `void cudaMemInit<float>(float*, float, unsigned long, CUstream_st*&)` | 33 | 0.3% |
| `void cudaCpyDeviceToHost<unsigned long>(unsigned long*, unsigned long*, unsigned long, CUstream_st*&)` | 32 | 0.3% |
| `AccProjectorPlan::setup(HealpixSampling&, std::vector<double, std::allocator<double> >&, std::vector<double, s` | 31 | 0.3% |
| `Projector::computeFourierTransformMap(MultidimArray<double>&, MultidimArray<double>&, int, int, bool, bool, in` | 30 | 0.3% |
| `void cuda_kernel_init_value<float>(float*, float, unsigned long, int)` | 20 | 0.2% |
| `void CudaKernels::cuda_kernel_multi<float>(float*, float, int)` | 20 | 0.2% |
| `void cudaCpyDeviceToHost<bool>(bool*, bool*, unsigned long, CUstream_st*&)` | 17 | 0.1% |
| `void cuda_kernel_wavg_tiled<true, true, 128>(float const*, AccProjectorKernel, unsigned int, float const*, flo` | 16 | 0.1% |
| `cuda_kernel_initOrientations(double*, float*, bool*, unsigned long)` | 15 | 0.1% |
| `void cuda_kernel_window_fourier_transform<false>(float2*, float2*, unsigned long, unsigned long, unsigned long` | 15 | 0.1% |
| `void cuda_kernel_find_threshold_idx_in_cumulative<float>(float*, float, unsigned long, unsigned long*, int)` | 14 | 0.1% |
| `void cudaCpyDeviceToHost<int>(int*, int*, unsigned long, CUstream_st*&)` | 14 | 0.1% |
| `cuda_kernel_set_min_diff2(float const*, double*)` | 13 | 0.1% |
| `MlOptimiserCuda::joinFromClassStreams(unsigned long, unsigned long)` | 12 | 0.1% |
| `void cuda_kernel_make_eulers_3D<true, true, true>(float*, float*, float*, float*, unsigned int, float*, float*` | 12 | 0.1% |
| `MlOptimiserCuda::forkToClassStreams(unsigned long, unsigned long)` | 11 | 0.1% |
| `void cuda_kernel_collect2jobs<false>(float*, float*, float*, float*, float*, float, float, int, int, int, int,` | 10 | 0.1% |
| `cuda_kernel_update_min_diff2_byval(float, double*)` | 10 | 0.1% |

## 3. Inclusive samples per RELION function

| function | samples | share |
|---|---|---|
| `MlOptimiserCuda::doThreadExpectationSomeParticles(int)` | 7037 | 61.3% |
| `globalThreadExpectationSomeParticles(void*, int)` | 7037 | 61.3% |
| `MlOptimiser::expectationSomeParticles(long, long)` | 7037 | 61.3% |
| `void accDoExpectationOneParticle<MlOptimiserCuda>(MlOptimiserCuda*, unsigned long, int, AccPtrFactory)` | 7035 | 61.3% |
| `void convertAllSquaredDifferencesToWeights<MlOptimiserCuda>(unsigned int, OptimisationParamters&, SamplingPara` | 1867 | 16.3% |
| `void getFourierTransformsAndCtfs<MlOptimiserCuda>(long, OptimisationParamters&, SamplingParameters&, MlOptimis` | 1787 | 15.6% |
| `main` | 1624 | 14.1% |
| `__cudaLaunchKernel_helper(CUkern_st*, dim3, dim3, void**, unsigned long, CUstream_st*)` | 1223 | 10.6% |
| `void storeWeightedSums<MlOptimiserCuda>(OptimisationParamters&, SamplingParameters&, MlOptimiser*, MlOptimiser` | 1180 | 10.3% |
| `void getAllSquaredDifferencesCoarse<MlOptimiserCuda>(unsigned int, OptimisationParamters&, SamplingParameters&` | 977 | 8.5% |
| `MlOptimiser::initialise()` | 860 | 7.5% |
| `void getAllSquaredDifferencesFine<MlOptimiserCuda>(unsigned int, OptimisationParamters&, SamplingParameters&, ` | 754 | 6.6% |
| `CudaCustomAllocator::alloc(unsigned long)` | 723 | 6.3% |
| `CudaCustomAllocator::_freeReadyAllocs()` | 717 | 6.2% |
| `MlOptimiser::iterate()` | 671 | 5.8% |
| `MlOptimiser::initialiseSigma2Noise()` | 632 | 5.5% |
| `MlOptimiser::calculateSumOfPowerSpectraAndAverageImage(MultidimArray<double>&, bool)` | 629 | 5.5% |
| `void AccUtilities::normalizeAndTransformImage<MlOptimiserCuda>(AccPtr<float>&, MultidimArray<tComplex<double> ` | 500 | 4.4% |
| `AccPtr<float>::~AccPtr()` | 457 | 4.0% |
| `AccPtr<float>::freeIfSet()` | 455 | 4.0% |
| `MlOptimiser::maximization()` | 395 | 3.4% |
| `AccPtr<float>::cpToDevice()` | 373 | 3.2% |

## 4. CUDA runtime API time (total 2.51 s across threads)

| API | calls | total ms | mean µs |
|---|---|---|---|
| `cudaMemcpyAsync` | 55,006 | 680 | 12.4 |
| `cudaMemcpyAsync_ptsz` | 55,000 | 630 | 11.5 |
| `cudaLaunchKernel` | 53,003 | 304 | 5.7 |
| `cudaLaunchKernel_ptsz` | 53,003 | 299 | 5.6 |
| `cudaEventRecord` | 154,028 | 194 | 1.3 |
| `cudaEventQuery` | 148,518 | 105 | 0.7 |
| `cuLaunchKernel` | 8,006 | 37 | 4.6 |
| `cudaMemsetAsync` | 5,006 | 36 | 7.2 |
| `cudaMemsetAsync_ptsz` | 5,000 | 35 | 7.1 |
| `cuModuleLoadData` | 38 | 24 | 627.0 |
| `cudaStreamSynchronize` | 17,000 | 20 | 1.2 |
| `cudaMemcpy` | 1,000 | 18 | 18.0 |

### By RELION call site

| API | RELION call site | calls | total ms | mean µs |
|---|---|---|---|---|
| `cudaMemcpyAsync_ptsz` | `(no RELION frame)` | 55,000 | 630 | 11.5 |
| `cudaLaunchKernel_ptsz` | `(no RELION frame)` | 53,003 | 299 | 5.6 |
| `cudaMemcpyAsync` | `MlOptimiserCuda::doThreadExpectationSomeParticles(int)` | 32,998 | 226 | 6.8 |
| `cudaMemcpyAsync` | `void cudaCpyDeviceToHost<float>(float*, float*, unsigned long, CUstream_st*&)` | 10,000 | 208 | 20.8 |
| `cudaMemcpyAsync` | `void cudaCpyDeviceToHost<float2>(float2*, float2*, unsigned long, CUstream_st*&)` | 2,000 | 113 | 56.4 |
| `cudaEventRecord` | `(no RELION frame)` | 73,014 | 89 | 1.2 |
| `cudaLaunchKernel` | `MlOptimiserCuda::doThreadExpectationSomeParticles(int)` | 16,000 | 86 | 5.4 |
| `cudaEventRecord` | `MlOptimiserCuda::doThreadExpectationSomeParticles(int)` | 59,998 | 84 | 1.4 |
| `cudaEventQuery` | `MlOptimiserCuda::doThreadExpectationSomeParticles(int)` | 68,311 | 51 | 0.7 |
| `cudaEventQuery` | `(no RELION frame)` | 74,259 | 49 | 0.7 |
| `cudaMemsetAsync` | `void cudaMemInit<float>(float*, float, unsigned long, CUstream_st*&)` | 5,000 | 36 | 7.2 |
| `cudaMemsetAsync_ptsz` | `(no RELION frame)` | 5,000 | 35 | 7.1 |
| `cudaMemcpyAsync` | `void cudaCpyDeviceToHost<unsigned long>(unsigned long*, unsigned long*, unsigned long, CUs` | 1,998 | 25 | 12.7 |
| `cudaMemcpyAsync` | `AccProjectorPlan::setup(HealpixSampling&, std::vector<double, std::allocator<double> >&, s` | 6,000 | 25 | 4.1 |
| `cuModuleLoadData` | `(no RELION frame)` | 38 | 24 | 627.0 |
| `cudaMemcpyAsync` | `Projector::computeFourierTransformMap(MultidimArray<double>&, MultidimArray<double>&, int,` | 3 | 22 | 7359.8 |
| `cudaMemcpyAsync` | `(no RELION frame)` | 3 | 22 | 7359.7 |
| `cudaStreamSynchronize` | `MlOptimiserCuda::doThreadExpectationSomeParticles(int)` | 16,998 | 20 | 1.2 |
| `cudaLaunchKernel` | `void cuda_kernel_init_value<float>(float*, float, unsigned long, int)` | 3,000 | 19 | 6.4 |
| `cuLaunchKernel` | `CudaFFT::forward()` | 4,000 | 19 | 4.7 |
| `cudaMemcpy` | `MlOptimiserCuda::doThreadExpectationSomeParticles(int)` | 1,000 | 18 | 18.0 |
| `cuLaunchKernel` | `(no RELION frame)` | 4,003 | 18 | 4.5 |
