## CPU samples by E-step stage and leaf category (% of all samples)

| stage | total | RELION code | CUDA driver/runtime | profiler | libc/libm/omp | FFTW | kernel | other |
|---|---|---|---|---|---|---|---|---|
| `(outside E-step)` | 44.9 | 13.8 | 1.1 | 4.6 | 8.2 | 14.1 | 2.8 | 0.4 |
| `convertAllSquaredDifferencesToWeights` | 15.3 | 0.3 | 2.1 | 10.3 | 2.5 | 0.0 | 0.1 | 0.0 |
| `getFourierTransformsAndCtfs` | 12.5 | 3.4 | 2.4 | 5.2 | 1.4 | 0.0 | 0.1 | 0.0 |
| `storeWeightedSums` | 8.5 | 1.5 | 1.6 | 4.2 | 1.2 | 0.0 | 0.1 | 0.0 |
| `getAllSquaredDifferencesCoarse` | 6.8 | 0.9 | 0.5 | 4.2 | 1.1 | 0.0 | 0.1 | 0.0 |
| `getAllSquaredDifferencesFine` | 4.9 | 0.7 | 0.7 | 2.8 | 0.7 | 0.0 | 0.0 | 0.0 |
| `accDoExpectationOneParticle` | 3.7 | 0.3 | 0.3 | 1.2 | 2.0 | 0.0 | 0.0 | 0.0 |
| `windowFourierTransform2` | 0.8 | 0.0 | 0.1 | 0.6 | 0.2 | 0.0 | 0.0 | 0.0 |
| `runDiff2KernelCoarse` | 0.6 | 0.0 | 0.1 | 0.4 | 0.1 | 0.0 | 0.0 | 0.0 |
| `mapAllWeightsToMweights` | 0.3 | 0.0 | 0.0 | 0.3 | 0.0 | 0.0 | 0.0 | 0.0 |
| `runDiff2KernelFine` | 0.3 | 0.0 | 0.1 | 0.2 | 0.1 | 0.0 | 0.0 | 0.0 |
| `AccPtr<float>::cpToHost` | 0.3 | 0.0 | 0.1 | 0.1 | 0.0 | 0.0 | 0.0 | 0.0 |
| `runBackProjectKernel` | 0.3 | 0.0 | 0.1 | 0.2 | 0.0 | 0.0 | 0.0 | 0.0 |
| `runWavgKernel` | 0.3 | 0.0 | 0.0 | 0.2 | 0.0 | 0.0 | 0.0 | 0.0 |

# Line attribution — /opt/relion-opt-tools/testbed/runs/HOSTPROF/L5/prof.sqlite

CPU samples 9970; charged to acc_ml_optimiser_impl.h,acc_helper_functions_impl.h: 5489 (55.1%). Load base 0x5a0cd009c000.

## CPU samples by E-step source line

| line | enclosing function (inlined) | samples | share |
|---|---|---|---|
| `acc_ml_optimiser_impl.h:1162` | `void getAllSquaredDifferencesCoarse<MlOptimiserCuda>` | 262 | 2.6% |
| `acc_ml_optimiser_impl.h:527` | `void getFourierTransformsAndCtfs<MlOptimiserCuda>` | 204 | 2.0% |
| `acc_ml_optimiser_impl.h:703` | `void getFourierTransformsAndCtfs<MlOptimiserCuda>` | 154 | 1.5% |
| `acc_ml_optimiser_impl.h:2661` | `void convertAllSquaredDifferencesToWeights<MlOptimiserCuda>` | 124 | 1.2% |
| `acc_ml_optimiser_impl.h:440` | `void getFourierTransformsAndCtfs<MlOptimiserCuda>` | 124 | 1.2% |
| `acc_ml_optimiser_impl.h:175` | `void getFourierTransformsAndCtfs<MlOptimiserCuda>` | 121 | 1.2% |
| `acc_ml_optimiser_impl.h:2738` | `void convertAllSquaredDifferencesToWeights<MlOptimiserCuda>` | 118 | 1.2% |
| `acc_ml_optimiser_impl.h:2317` | `void convertAllSquaredDifferencesToWeights<MlOptimiserCuda>` | 115 | 1.2% |
| `acc_ml_optimiser_impl.h:2650` | `void convertAllSquaredDifferencesToWeights<MlOptimiserCuda>` | 108 | 1.1% |
| `acc_ml_optimiser_impl.h:2358` | `void convertAllSquaredDifferencesToWeights<MlOptimiserCuda>` | 104 | 1.0% |
| `acc_ml_optimiser_impl.h:2347` | `void convertAllSquaredDifferencesToWeights<MlOptimiserCuda>` | 97 | 1.0% |
| `acc_ml_optimiser_impl.h:1482` | `void getAllSquaredDifferencesCoarse<MlOptimiserCuda>` | 94 | 0.9% |
| `acc_ml_optimiser_impl.h:3642` | `void storeWeightedSums<MlOptimiserCuda>` | 91 | 0.9% |
| `acc_ml_optimiser_impl.h:4152` | `void accDoExpectationOneParticle<MlOptimiserCuda>` | 89 | 0.9% |
| `acc_ml_optimiser_impl.h:3147` | `void storeWeightedSums<MlOptimiserCuda>` | 87 | 0.9% |
| `acc_ml_optimiser_impl.h:3947` | `void accDoExpectationOneParticle<MlOptimiserCuda>` | 84 | 0.8% |
| `acc_ml_optimiser_impl.h:1945` | `void getAllSquaredDifferencesFine<MlOptimiserCuda>` | 74 | 0.7% |
| `acc_ml_optimiser_impl.h:2272` | `void convertAllSquaredDifferencesToWeights<MlOptimiserCuda>` | 68 | 0.7% |
| `acc_ml_optimiser_impl.h:4155` | `void accDoExpectationOneParticle<MlOptimiserCuda>` | 65 | 0.7% |
| `acc_ml_optimiser_impl.h:661` | `void getFourierTransformsAndCtfs<MlOptimiserCuda>` | 60 | 0.6% |
| `acc_helper_functions_impl.h:1215` | `runDiff2KernelCoarse` | 58 | 0.6% |
| `acc_ml_optimiser_impl.h:2559` | `void convertAllSquaredDifferencesToWeights<MlOptimiserCuda>` | 58 | 0.6% |
| `acc_ml_optimiser_impl.h:660` | `void getFourierTransformsAndCtfs<MlOptimiserCuda>` | 54 | 0.5% |
| `acc_ml_optimiser_impl.h:1092` | `void getAllSquaredDifferencesCoarse<MlOptimiserCuda>` | 52 | 0.5% |
| `acc_ml_optimiser_impl.h:1471` | `void getAllSquaredDifferencesCoarse<MlOptimiserCuda>` | 51 | 0.5% |
| `acc_ml_optimiser_impl.h:272` | `void getFourierTransformsAndCtfs<MlOptimiserCuda>` | 48 | 0.5% |
| `acc_helper_functions_impl.h:2323` | `windowFourierTransform2` | 42 | 0.4% |
| `acc_ml_optimiser_impl.h:1958` | `void getAllSquaredDifferencesFine<MlOptimiserCuda>` | 42 | 0.4% |
| `acc_ml_optimiser_impl.h:2015` | `void convertAllSquaredDifferencesToWeights<MlOptimiserCuda>` | 41 | 0.4% |
| `acc_ml_optimiser_impl.h:2364` | `void convertAllSquaredDifferencesToWeights<MlOptimiserCuda>` | 41 | 0.4% |

## CUDA runtime time by API and E-step line (public entry points only; total 1318 ms)

| API | line | calls | total ms | mean µs |
|---|---|---|---|---|
| `cudaEventRecord` | `(outside E-step files)` | 56,032 | 62.2 | 1.1 |
| `cudaMemcpyAsync` | `acc_ml_optimiser_impl.h:3642` | 1,000 | 55.7 | 55.7 |
| `cudaMemcpyAsync` | `acc_ml_optimiser_impl.h:527` | 2,000 | 55.6 | 27.8 |
| `cudaMemcpyAsync` | `(outside E-step files)` | 10 | 52.7 | 5271.5 |
| `cudaEventQuery` | `(outside E-step files)` | 72,821 | 52.6 | 0.7 |
| `cudaMemcpyAsync` | `acc_ml_optimiser_impl.h:703` | 2,000 | 48.6 | 24.3 |
| `cuModuleLoadData` | `(outside E-step files)` | 38 | 33.1 | 871.5 |
| `cuMemcpyHtoD` | `(outside E-step files)` | 47 | 25.1 | 534.5 |
| `cudaMemcpyAsync` | `acc_ml_optimiser_impl.h:1162` | 6,000 | 24.2 | 4.0 |
| `cudaMemcpyAsync` | `acc_ml_optimiser_impl.h:440` | 1,000 | 23.7 | 23.7 |
| `cuLaunchKernel` | `(outside E-step files)` | 4,006 | 17.4 | 4.3 |
| `cuModuleUnload` | `(outside E-step files)` | 38 | 16.0 | 422.1 |
| `cudaMemcpyAsync` | `acc_ml_optimiser_impl.h:771` | 1,000 | 16.0 | 16.0 |
| `cudaMemcpyAsync` | `acc_ml_optimiser_impl.h:2368` | 1,000 | 15.5 | 15.5 |
| `cudaMemcpyAsync` | `acc_ml_optimiser_impl.h:2664` | 1,000 | 15.3 | 15.3 |
| `cudaMemcpyAsync` | `acc_ml_optimiser_impl.h:2317` | 1,000 | 15.1 | 15.1 |
| `cuMemcpyHtoD` | `acc_ml_optimiser_impl.h:357` | 33 | 15.0 | 454.2 |
| `cudaMemcpyAsync` | `acc_ml_optimiser_impl.h:3001` | 1,000 | 14.5 | 14.5 |
| `cudaLaunchKernel` | `acc_ml_optimiser_impl.h:2358` | 2,998 | 14.5 | 4.9 |
| `cudaMemcpyAsync` | `acc_ml_optimiser_impl.h:2717` | 1,000 | 14.3 | 14.3 |
| `cudaLaunchKernel` | `acc_ml_optimiser_impl.h:2661` | 3,000 | 14.0 | 4.7 |
| `cudaLaunchKernel` | `acc_ml_optimiser_impl.h:440` | 2,000 | 13.8 | 6.9 |
| `cudaEventRecord` | `acc_ml_optimiser_impl.h:666` | 2,000 | 13.5 | 6.8 |
| `cudaMemcpyAsync` | `acc_ml_optimiser_impl.h:2369` | 1,000 | 13.3 | 13.3 |
| `cudaMemcpyAsync` | `acc_ml_optimiser_impl.h:3238` | 1,000 | 13.1 | 13.1 |
| `cudaMemsetAsync` | `acc_ml_optimiser_impl.h:434` | 1,000 | 12.6 | 12.6 |
| `cudaMemcpyAsync` | `acc_ml_optimiser_impl.h:3002` | 1,000 | 12.1 | 12.1 |
| `cudaLaunchKernel` | `acc_helper_functions_impl.h:1215` | 2,000 | 11.4 | 5.7 |
| `cudaLaunchKernel` | `acc_ml_optimiser_impl.h:2045` | 2,000 | 10.9 | 5.5 |
| `cudaLaunchKernel` | `acc_ml_optimiser_impl.h:2317` | 2,000 | 9.9 | 5.0 |
