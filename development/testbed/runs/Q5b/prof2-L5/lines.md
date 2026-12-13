## CPU samples by E-step stage and leaf category (% of all samples)

| stage | total | RELION code | CUDA driver/runtime | profiler | libc/libm/omp | FFTW | kernel | other |
|---|---|---|---|---|---|---|---|---|
| `(outside E-step)` | 39.4 | 12.2 | 1.0 | 4.4 | 7.1 | 12.2 | 2.3 | 0.2 |
| `getFourierTransformsAndCtfs` | 15.1 | 6.7 | 1.9 | 4.5 | 2.0 | 0.0 | 0.0 | 0.0 |
| `convertAllSquaredDifferencesToWeights` | 13.9 | 0.5 | 2.2 | 8.8 | 2.2 | 0.0 | 0.2 | 0.0 |
| `storeWeightedSums` | 9.9 | 3.8 | 1.5 | 3.5 | 1.0 | 0.0 | 0.0 | 0.0 |
| `getAllSquaredDifferencesCoarse` | 7.2 | 2.0 | 0.7 | 3.3 | 1.1 | 0.0 | 0.1 | 0.0 |
| `getAllSquaredDifferencesFine` | 5.3 | 1.8 | 0.6 | 2.3 | 0.6 | 0.0 | 0.1 | 0.0 |
| `accDoExpectationOneParticle` | 4.1 | 1.8 | 0.1 | 1.0 | 1.2 | 0.0 | 0.0 | 0.0 |
| `buildCorrImage` | 2.4 | 2.4 | 0.0 | 0.0 | 0.0 | 0.0 | 0.0 | 0.0 |
| `windowFourierTransform2` | 0.9 | 0.0 | 0.1 | 0.6 | 0.1 | 0.0 | 0.0 | 0.0 |
| `runDiff2KernelCoarse` | 0.5 | 0.0 | 0.1 | 0.3 | 0.1 | 0.0 | 0.0 | 0.0 |
| `runDiff2KernelFine` | 0.2 | 0.0 | 0.1 | 0.1 | 0.0 | 0.0 | 0.0 | 0.0 |
| `runCollect2jobs` | 0.2 | 0.0 | 0.0 | 0.2 | 0.0 | 0.0 | 0.0 | 0.0 |
| `runWavgKernel` | 0.2 | 0.0 | 0.1 | 0.1 | 0.0 | 0.0 | 0.0 | 0.0 |
| `mapAllWeightsToMweights` | 0.2 | 0.0 | 0.1 | 0.1 | 0.0 | 0.0 | 0.0 | 0.0 |

# Line attribution — /opt/relion-opt-tools/testbed/runs/Q5b/prof2-L5/prof.sqlite

CPU samples 11756; charged to acc_ml_optimiser_impl.h,acc_helper_functions_impl.h: 7123 (60.6%). Load base 0x55c96633b000.

## CPU samples by E-step source line

| line | enclosing function (inlined) | samples | share |
|---|---|---|---|
| `acc_ml_optimiser_impl.h:440` | `void getFourierTransformsAndCtfs<MlOptimiserCuda>` | 279 | 2.4% |
| `acc_ml_optimiser_impl.h:1162` | `void getAllSquaredDifferencesCoarse<MlOptimiserCuda>` | 253 | 2.2% |
| `acc_ml_optimiser_impl.h:703` | `void getFourierTransformsAndCtfs<MlOptimiserCuda>` | 234 | 2.0% |
| `acc_ml_optimiser_impl.h:527` | `void getFourierTransformsAndCtfs<MlOptimiserCuda>` | 207 | 1.8% |
| `acc_ml_optimiser_impl.h:4111` | `void accDoExpectationOneParticle<MlOptimiserCuda>` | 188 | 1.6% |
| `acc_ml_optimiser_impl.h:272` | `void getFourierTransformsAndCtfs<MlOptimiserCuda>` | 187 | 1.6% |
| `acc_ml_optimiser_impl.h:2548` | `void convertAllSquaredDifferencesToWeights<MlOptimiserCuda>` | 140 | 1.2% |
| `acc_ml_optimiser_impl.h:2714` | `void convertAllSquaredDifferencesToWeights<MlOptimiserCuda>` | 135 | 1.1% |
| `acc_helper_functions_impl.h:187` | `buildCorrImage` | 132 | 1.1% |
| `acc_ml_optimiser_impl.h:175` | `void getFourierTransformsAndCtfs<MlOptimiserCuda>` | 118 | 1.0% |
| `acc_ml_optimiser_impl.h:2637` | `void convertAllSquaredDifferencesToWeights<MlOptimiserCuda>` | 115 | 1.0% |
| `acc_ml_optimiser_impl.h:2358` | `void convertAllSquaredDifferencesToWeights<MlOptimiserCuda>` | 110 | 0.9% |
| `acc_ml_optimiser_impl.h:2317` | `void convertAllSquaredDifferencesToWeights<MlOptimiserCuda>` | 109 | 0.9% |
| `acc_ml_optimiser_impl.h:2626` | `void convertAllSquaredDifferencesToWeights<MlOptimiserCuda>` | 102 | 0.9% |
| `acc_ml_optimiser_impl.h:3608` | `void storeWeightedSums<MlOptimiserCuda>` | 94 | 0.8% |
| `acc_ml_optimiser_impl.h:1482` | `void getAllSquaredDifferencesCoarse<MlOptimiserCuda>` | 94 | 0.8% |
| `acc_ml_optimiser_impl.h:2347` | `void convertAllSquaredDifferencesToWeights<MlOptimiserCuda>` | 92 | 0.8% |
| `acc_ml_optimiser_impl.h:3123` | `void storeWeightedSums<MlOptimiserCuda>` | 81 | 0.7% |
| `acc_ml_optimiser_impl.h:3906` | `void accDoExpectationOneParticle<MlOptimiserCuda>` | 78 | 0.7% |
| `acc_ml_optimiser_impl.h:661` | `void getFourierTransformsAndCtfs<MlOptimiserCuda>` | 73 | 0.6% |
| `acc_ml_optimiser_impl.h:1471` | `void getAllSquaredDifferencesCoarse<MlOptimiserCuda>` | 71 | 0.6% |
| `acc_ml_optimiser_impl.h:1945` | `void getAllSquaredDifferencesFine<MlOptimiserCuda>` | 71 | 0.6% |

## CUDA runtime time by API and E-step line (public entry points only; total 1382 ms)

| API | line | calls | total ms | mean µs |
|---|---|---|---|---|
| `cudaEventRecord` | `(outside E-step files)` | 71,032 | 86.1 | 1.2 |
| `cudaMemcpyAsync` | `acc_ml_optimiser_impl.h:3608` | 1,000 | 67.8 | 67.8 |
| `cudaMemcpyAsync` | `acc_ml_optimiser_impl.h:527` | 2,000 | 62.1 | 31.1 |
| `cudaMemcpyAsync` | `(outside E-step files)` | 10 | 53.9 | 5390.9 |
| `cudaEventQuery` | `(outside E-step files)` | 72,025 | 52.9 | 0.7 |
| `cudaMemcpyAsync` | `acc_ml_optimiser_impl.h:703` | 2,000 | 48.8 | 24.4 |
| `cudaMemcpyAsync` | `acc_ml_optimiser_impl.h:440` | 1,000 | 25.7 | 25.7 |
| `cudaMemcpyAsync` | `acc_ml_optimiser_impl.h:1162` | 6,000 | 24.8 | 4.1 |
| `cuModuleLoadData` | `(outside E-step files)` | 38 | 23.0 | 606.1 |
| `cuLaunchKernel` | `(outside E-step files)` | 4,006 | 17.6 | 4.4 |
| `cudaMalloc` | `(outside E-step files)` | 18 | 17.6 | 977.1 |
| `cuModuleUnload` | `(outside E-step files)` | 38 | 16.0 | 422.3 |
| `cudaMemcpy` | `acc_ml_optimiser_impl.h:3611` | 1,000 | 15.8 | 15.8 |
| `cudaMemcpyAsync` | `acc_ml_optimiser_impl.h:771` | 1,000 | 15.5 | 15.5 |
| `cudaMemcpyAsync` | `acc_ml_optimiser_impl.h:2368` | 1,000 | 14.7 | 14.7 |
| `cudaMemcpyAsync` | `acc_ml_optimiser_impl.h:2548` | 1,000 | 14.6 | 14.6 |
| `cudaMemcpyAsync` | `acc_ml_optimiser_impl.h:2317` | 1,000 | 14.5 | 14.5 |
| `cudaLaunchKernel` | `acc_ml_optimiser_impl.h:440` | 2,000 | 14.4 | 7.2 |
| `cudaMemcpyAsync` | `acc_ml_optimiser_impl.h:2640` | 1,000 | 14.4 | 14.4 |
| `cudaMemcpyAsync` | `acc_ml_optimiser_impl.h:3214` | 1,000 | 14.4 | 14.4 |
| `cudaLaunchKernel` | `acc_ml_optimiser_impl.h:2637` | 3,000 | 14.2 | 4.7 |
| `cudaLaunchKernel` | `acc_ml_optimiser_impl.h:2358` | 2,998 | 14.1 | 4.7 |
