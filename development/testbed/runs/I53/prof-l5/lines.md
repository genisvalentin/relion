## CPU samples by E-step stage and leaf category (% of all samples)

| stage | total | RELION code | CUDA driver/runtime | profiler | libc/libm/omp | FFTW | kernel | other |
|---|---|---|---|---|---|---|---|---|
| `(outside E-step)` | 38.7 | 12.4 | 1.0 | 4.6 | 6.5 | 11.5 | 2.5 | 0.2 |
| `convertAllSquaredDifferencesToWeights` | 16.3 | 0.5 | 3.0 | 9.9 | 2.6 | 0.0 | 0.2 | 0.0 |
| `getFourierTransformsAndCtfs` | 14.8 | 6.5 | 2.0 | 4.2 | 1.9 | 0.0 | 0.1 | 0.0 |
| `storeWeightedSums` | 9.4 | 3.9 | 1.6 | 2.8 | 1.0 | 0.0 | 0.1 | 0.0 |
| `getAllSquaredDifferencesCoarse` | 6.9 | 2.0 | 0.7 | 3.3 | 0.9 | 0.0 | 0.1 | 0.0 |
| `getAllSquaredDifferencesFine` | 5.2 | 1.7 | 0.6 | 2.2 | 0.5 | 0.0 | 0.1 | 0.0 |
| `accDoExpectationOneParticle` | 4.0 | 1.8 | 0.1 | 0.9 | 1.2 | 0.0 | 0.0 | 0.0 |
| `buildCorrImage` | 2.0 | 2.0 | 0.0 | 0.0 | 0.0 | 0.0 | 0.0 | 0.0 |
| `windowFourierTransform2` | 0.7 | 0.0 | 0.1 | 0.5 | 0.1 | 0.0 | 0.0 | 0.0 |
| `runDiff2KernelCoarse` | 0.5 | 0.0 | 0.1 | 0.3 | 0.1 | 0.0 | 0.0 | 0.0 |
| `runWavgKernel` | 0.3 | 0.0 | 0.1 | 0.2 | 0.1 | 0.0 | 0.0 | 0.0 |
| `runCollect2jobs` | 0.3 | 0.0 | 0.1 | 0.2 | 0.0 | 0.0 | 0.0 | 0.0 |
| `runDiff2KernelFine` | 0.3 | 0.0 | 0.1 | 0.1 | 0.0 | 0.0 | 0.0 | 0.0 |
| `runBackProjectKernel` | 0.2 | 0.0 | 0.0 | 0.2 | 0.0 | 0.0 | 0.0 | 0.0 |

# Line attribution — /opt/relion-opt-tools/testbed/runs/I53/prof-l5/prof.sqlite

CPU samples 11484; charged to acc_ml_optimiser_impl.h,acc_helper_functions_impl.h: 7036 (61.3%). Load base 0x5c11d1777000.

## CPU samples by E-step source line

| line | enclosing function (inlined) | samples | share |
|---|---|---|---|
| `acc_ml_optimiser_impl.h:439` | `void getFourierTransformsAndCtfs<MlOptimiserCuda>` | 250 | 2.2% |
| `acc_ml_optimiser_impl.h:1161` | `void getAllSquaredDifferencesCoarse<MlOptimiserCuda>` | 224 | 2.0% |
| `acc_ml_optimiser_impl.h:702` | `void getFourierTransformsAndCtfs<MlOptimiserCuda>` | 224 | 2.0% |
| `acc_ml_optimiser_impl.h:526` | `void getFourierTransformsAndCtfs<MlOptimiserCuda>` | 215 | 1.9% |
| `acc_ml_optimiser_impl.h:271` | `void getFourierTransformsAndCtfs<MlOptimiserCuda>` | 186 | 1.6% |
| `acc_ml_optimiser_impl.h:4021` | `void accDoExpectationOneParticle<MlOptimiserCuda>` | 165 | 1.4% |
| `acc_ml_optimiser_impl.h:174` | `void getFourierTransformsAndCtfs<MlOptimiserCuda>` | 142 | 1.2% |
| `acc_ml_optimiser_impl.h:2387` | `void convertAllSquaredDifferencesToWeights<MlOptimiserCuda>` | 136 | 1.2% |
| `acc_helper_functions_impl.h:187` | `buildCorrImage` | 123 | 1.1% |
| `acc_ml_optimiser_impl.h:2598` | `void convertAllSquaredDifferencesToWeights<MlOptimiserCuda>` | 120 | 1.0% |
| `acc_ml_optimiser_impl.h:2316` | `void convertAllSquaredDifferencesToWeights<MlOptimiserCuda>` | 119 | 1.0% |
| `acc_ml_optimiser_impl.h:2624` | `void convertAllSquaredDifferencesToWeights<MlOptimiserCuda>` | 109 | 0.9% |
| `acc_ml_optimiser_impl.h:2602` | `void convertAllSquaredDifferencesToWeights<MlOptimiserCuda>` | 107 | 0.9% |
| `acc_ml_optimiser_impl.h:2496` | `void convertAllSquaredDifferencesToWeights<MlOptimiserCuda>` | 101 | 0.9% |
| `acc_ml_optimiser_impl.h:2353` | `void convertAllSquaredDifferencesToWeights<MlOptimiserCuda>` | 94 | 0.8% |
| `acc_ml_optimiser_impl.h:2346` | `void convertAllSquaredDifferencesToWeights<MlOptimiserCuda>` | 90 | 0.8% |
| `acc_ml_optimiser_impl.h:2574` | `void convertAllSquaredDifferencesToWeights<MlOptimiserCuda>` | 89 | 0.8% |
| `acc_ml_optimiser_impl.h:3518` | `void storeWeightedSums<MlOptimiserCuda>` | 84 | 0.7% |
| `acc_ml_optimiser_impl.h:1481` | `void getAllSquaredDifferencesCoarse<MlOptimiserCuda>` | 83 | 0.7% |
| `acc_ml_optimiser_impl.h:3816` | `void accDoExpectationOneParticle<MlOptimiserCuda>` | 82 | 0.7% |
| `acc_ml_optimiser_impl.h:3033` | `void storeWeightedSums<MlOptimiserCuda>` | 72 | 0.6% |
| `acc_ml_optimiser_impl.h:1331` | `void getAllSquaredDifferencesCoarse<MlOptimiserCuda>` | 72 | 0.6% |
| `acc_ml_optimiser_impl.h:660` | `void getFourierTransformsAndCtfs<MlOptimiserCuda>` | 68 | 0.6% |
| `acc_ml_optimiser_impl.h:659` | `void getFourierTransformsAndCtfs<MlOptimiserCuda>` | 66 | 0.6% |
| `acc_ml_optimiser_impl.h:1944` | `void getAllSquaredDifferencesFine<MlOptimiserCuda>` | 63 | 0.5% |
| `acc_ml_optimiser_impl.h:2271` | `void convertAllSquaredDifferencesToWeights<MlOptimiserCuda>` | 62 | 0.5% |
| `acc_helper_functions_impl.h:1215` | `runDiff2KernelCoarse` | 56 | 0.5% |
| `acc_ml_optimiser_impl.h:2345` | `void convertAllSquaredDifferencesToWeights<MlOptimiserCuda>` | 56 | 0.5% |

## CUDA runtime time by API and E-step line (public entry points only; total 1486 ms)

| API | line | calls | total ms | mean µs |
|---|---|---|---|---|
| `cudaEventRecord` | `(outside E-step files)` | 73,030 | 88.6 | 1.2 |
| `cudaMemcpyAsync` | `acc_ml_optimiser_impl.h:3518` | 1,000 | 82.1 | 82.1 |
| `cudaMemcpyAsync` | `acc_ml_optimiser_impl.h:526` | 2,000 | 73.0 | 36.5 |
| `cudaMemcpyAsync` | `acc_ml_optimiser_impl.h:702` | 2,000 | 56.7 | 28.3 |
| `cudaMemcpyAsync` | `(outside E-step files)` | 10 | 52.8 | 5283.2 |
| `cudaEventQuery` | `(outside E-step files)` | 74,304 | 49.3 | 0.7 |
| `cudaMemcpyAsync` | `acc_ml_optimiser_impl.h:439` | 1,000 | 29.8 | 29.8 |
| `cudaMemcpyAsync` | `acc_ml_optimiser_impl.h:1161` | 6,000 | 24.9 | 4.1 |
| `cuModuleLoadData` | `(outside E-step files)` | 38 | 23.8 | 627.0 |
| `cudaMemcpy` | `acc_ml_optimiser_impl.h:3521` | 1,000 | 18.0 | 18.0 |
| `cuLaunchKernel` | `(outside E-step files)` | 4,006 | 18.0 | 4.5 |
| `cudaMemcpyAsync` | `acc_ml_optimiser_impl.h:2598` | 2,000 | 17.5 | 8.7 |
| `cudaMemcpyAsync` | `acc_ml_optimiser_impl.h:2353` | 1,996 | 16.8 | 8.4 |
| `cudaMemcpyAsync` | `acc_ml_optimiser_impl.h:770` | 1,000 | 16.5 | 16.5 |
| `cuModuleUnload` | `(outside E-step files)` | 38 | 16.5 | 433.0 |
| `cudaMemcpyAsync` | `acc_ml_optimiser_impl.h:2411` | 1,000 | 15.8 | 15.8 |
| `cudaMemcpyAsync` | `acc_ml_optimiser_impl.h:2887` | 1,000 | 15.0 | 15.0 |
| `cudaMemcpyAsync` | `acc_ml_optimiser_impl.h:2316` | 1,000 | 14.8 | 14.8 |
| `cudaMemcpyAsync` | `acc_ml_optimiser_impl.h:2496` | 1,000 | 14.8 | 14.8 |
| `cudaEventRecord` | `acc_ml_optimiser_impl.h:665` | 2,000 | 14.6 | 7.3 |
| `cudaMemcpyAsync` | `acc_ml_optimiser_impl.h:3124` | 1,000 | 14.5 | 14.5 |
| `cudaMemcpyAsync` | `acc_ml_optimiser_impl.h:2350` | 1,000 | 14.2 | 14.2 |
| `cudaLaunchKernel` | `acc_ml_optimiser_impl.h:439` | 2,000 | 13.9 | 7.0 |
| `cudaMemcpyAsync` | `acc_ml_optimiser_impl.h:2579` | 1,000 | 13.8 | 13.8 |
| `cudaMemcpyAsync` | `acc_ml_optimiser_impl.h:2550` | 1,000 | 13.7 | 13.7 |
| `cudaMemcpyAsync` | `acc_ml_optimiser_impl.h:2602` | 1,000 | 12.9 | 12.9 |
| `cudaMemcpyAsync` | `acc_ml_optimiser_impl.h:2888` | 1,000 | 12.8 | 12.8 |
| `cudaMemcpyAsync` | `acc_ml_optimiser_impl.h:2387` | 1,000 | 12.8 | 12.8 |
