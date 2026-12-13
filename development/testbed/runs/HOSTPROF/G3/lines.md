## CPU samples by E-step stage and leaf category (% of all samples)

| stage | total | RELION code | CUDA driver/runtime | profiler | libc/libm/omp | FFTW | kernel | other |
|---|---|---|---|---|---|---|---|---|
| `convertAllSquaredDifferencesToWeights` | 40.6 | 0.6 | 27.1 | 9.0 | 3.9 | 0.0 | 0.1 | 0.0 |
| `(outside E-step)` | 21.4 | 6.0 | 0.5 | 2.9 | 4.1 | 6.6 | 1.2 | 0.2 |
| `getFourierTransformsAndCtfs` | 12.9 | 1.0 | 7.8 | 2.9 | 1.1 | 0.0 | 0.0 | 0.0 |
| `storeWeightedSums` | 10.3 | 0.3 | 6.6 | 2.3 | 1.0 | 0.0 | 0.0 | 0.0 |
| `AccPtr<float>::cpToHost` | 5.9 | 0.0 | 5.2 | 0.1 | 0.5 | 0.0 | 0.0 | 0.0 |
| `accDoExpectationOneParticle` | 3.0 | 1.6 | 0.1 | 0.8 | 0.5 | 0.0 | 0.0 | 0.0 |
| `getAllSquaredDifferencesFine` | 2.6 | 0.2 | 0.3 | 1.7 | 0.4 | 0.0 | 0.0 | 0.0 |
| `getAllSquaredDifferencesCoarse` | 1.9 | 0.1 | 0.2 | 1.3 | 0.2 | 0.0 | 0.0 | 0.0 |
| `windowFourierTransform2` | 0.4 | 0.0 | 0.1 | 0.3 | 0.1 | 0.0 | 0.0 | 0.0 |
| `runDiff2KernelCoarse` | 0.2 | 0.0 | 0.0 | 0.1 | 0.0 | 0.0 | 0.0 | 0.0 |
| `generateProjectionSetupFine` | 0.2 | 0.2 | 0.0 | 0.0 | 0.0 | 0.0 | 0.0 | 0.0 |
| `runDiff2KernelFine` | 0.1 | 0.0 | 0.1 | 0.1 | 0.0 | 0.0 | 0.0 | 0.0 |
| `runCollect2jobs` | 0.1 | 0.0 | 0.0 | 0.1 | 0.0 | 0.0 | 0.0 | 0.0 |
| `runBackProjectKernel` | 0.1 | 0.0 | 0.0 | 0.1 | 0.0 | 0.0 | 0.0 | 0.0 |

# Line attribution — /opt/relion-opt-tools/testbed/runs/HOSTPROF/G3/prof.sqlite

CPU samples 21069; charged to acc_ml_optimiser_impl.h,acc_helper_functions_impl.h: 16556 (78.6%). Load base 0x61a239369000.

## CPU samples by E-step source line

| line | enclosing function (inlined) | samples | share |
|---|---|---|---|
| `acc_ml_optimiser_impl.h:2317` | `void convertAllSquaredDifferencesToWeights<MlOptimiserCuda>` | 4006 | 19.0% |
| `acc_ml_optimiser_impl.h:2717` | `AccPtr<float>::cpToHost` | 1234 | 5.9% |
| `acc_ml_optimiser_impl.h:2044` | `void convertAllSquaredDifferencesToWeights<MlOptimiserCuda>` | 880 | 4.2% |
| `acc_ml_optimiser_impl.h:527` | `void getFourierTransformsAndCtfs<MlOptimiserCuda>` | 857 | 4.1% |
| `acc_ml_optimiser_impl.h:3642` | `void storeWeightedSums<MlOptimiserCuda>` | 837 | 4.0% |
| `acc_ml_optimiser_impl.h:2368` | `void convertAllSquaredDifferencesToWeights<MlOptimiserCuda>` | 749 | 3.6% |
| `acc_ml_optimiser_impl.h:703` | `void getFourierTransformsAndCtfs<MlOptimiserCuda>` | 629 | 3.0% |
| `acc_ml_optimiser_impl.h:3001` | `void storeWeightedSums<MlOptimiserCuda>` | 619 | 2.9% |
| `acc_ml_optimiser_impl.h:2664` | `void convertAllSquaredDifferencesToWeights<MlOptimiserCuda>` | 395 | 1.9% |
| `acc_ml_optimiser_impl.h:771` | `void getFourierTransformsAndCtfs<MlOptimiserCuda>` | 350 | 1.7% |
| `acc_ml_optimiser_impl.h:4078` | `void accDoExpectationOneParticle<MlOptimiserCuda>` | 313 | 1.5% |
| `acc_ml_optimiser_impl.h:2369` | `void convertAllSquaredDifferencesToWeights<MlOptimiserCuda>` | 251 | 1.2% |
| `acc_ml_optimiser_impl.h:440` | `void getFourierTransformsAndCtfs<MlOptimiserCuda>` | 231 | 1.1% |
| `acc_ml_optimiser_impl.h:2015` | `void convertAllSquaredDifferencesToWeights<MlOptimiserCuda>` | 197 | 0.9% |
| `acc_ml_optimiser_impl.h:2272` | `void convertAllSquaredDifferencesToWeights<MlOptimiserCuda>` | 160 | 0.8% |
| `acc_ml_optimiser_impl.h:2358` | `void convertAllSquaredDifferencesToWeights<MlOptimiserCuda>` | 152 | 0.7% |
| `acc_ml_optimiser_impl.h:2738` | `void convertAllSquaredDifferencesToWeights<MlOptimiserCuda>` | 138 | 0.7% |
| `acc_ml_optimiser_impl.h:2016` | `void convertAllSquaredDifferencesToWeights<MlOptimiserCuda>` | 125 | 0.6% |
| `acc_ml_optimiser_impl.h:2559` | `void convertAllSquaredDifferencesToWeights<MlOptimiserCuda>` | 121 | 0.6% |
| `acc_ml_optimiser_impl.h:2019` | `void convertAllSquaredDifferencesToWeights<MlOptimiserCuda>` | 118 | 0.6% |
| `acc_ml_optimiser_impl.h:2018` | `void convertAllSquaredDifferencesToWeights<MlOptimiserCuda>` | 113 | 0.5% |
| `acc_ml_optimiser_impl.h:1471` | `void getAllSquaredDifferencesCoarse<MlOptimiserCuda>` | 108 | 0.5% |
| `acc_ml_optimiser_impl.h:2026` | `void convertAllSquaredDifferencesToWeights<MlOptimiserCuda>` | 106 | 0.5% |
| `acc_ml_optimiser_impl.h:2311` | `void convertAllSquaredDifferencesToWeights<MlOptimiserCuda>` | 98 | 0.5% |
| `acc_ml_optimiser_impl.h:2661` | `void convertAllSquaredDifferencesToWeights<MlOptimiserCuda>` | 92 | 0.4% |
| `acc_ml_optimiser_impl.h:2347` | `void convertAllSquaredDifferencesToWeights<MlOptimiserCuda>` | 91 | 0.4% |
| `acc_ml_optimiser_impl.h:1945` | `void getAllSquaredDifferencesFine<MlOptimiserCuda>` | 90 | 0.4% |
| `acc_ml_optimiser_impl.h:2650` | `void convertAllSquaredDifferencesToWeights<MlOptimiserCuda>` | 84 | 0.4% |
| `acc_ml_optimiser_impl.h:3147` | `void storeWeightedSums<MlOptimiserCuda>` | 80 | 0.4% |
| `acc_ml_optimiser_impl.h:4097` | `void accDoExpectationOneParticle<MlOptimiserCuda>` | 76 | 0.4% |

## CUDA runtime time by API and E-step line (public entry points only; total 10671 ms)

| API | line | calls | total ms | mean µs |
|---|---|---|---|---|
| `cudaMemcpyAsync` | `acc_ml_optimiser_impl.h:2317` | 1,000 | 2900.5 | 2900.5 |
| `cudaMemcpyAsync` | `acc_ml_optimiser_impl.h:2717` | 1,000 | 1065.5 | 1065.5 |
| `cudaMemcpyAsync` | `acc_ml_optimiser_impl.h:3642` | 1,000 | 876.8 | 876.8 |
| `cudaMemcpyAsync` | `acc_ml_optimiser_impl.h:527` | 2,000 | 805.1 | 402.5 |
| `cudaMemcpyAsync` | `acc_ml_optimiser_impl.h:2044` | 2,000 | 792.0 | 396.0 |
| `cudaMemcpyAsync` | `acc_ml_optimiser_impl.h:2368` | 1,000 | 567.6 | 567.6 |
| `cudaMemcpyAsync` | `acc_ml_optimiser_impl.h:703` | 2,000 | 486.8 | 243.4 |
| `cudaMemcpyAsync` | `acc_ml_optimiser_impl.h:3001` | 1,000 | 468.7 | 468.7 |
| `cudaEventRecord` | `(outside E-step files)` | 54,038 | 352.0 | 6.5 |
| `cudaMemcpyAsync` | `acc_ml_optimiser_impl.h:771` | 1,000 | 303.9 | 303.9 |
| `cudaMemcpyAsync` | `acc_ml_optimiser_impl.h:2664` | 1,000 | 291.8 | 291.8 |
| `cudaMemcpyAsync` | `acc_ml_optimiser_impl.h:2369` | 1,000 | 232.6 | 232.6 |
| `cudaEventRecord` | `acc_ml_optimiser_impl.h:666` | 2,000 | 180.6 | 90.3 |
| `cudaMemcpyAsync` | `acc_ml_optimiser_impl.h:440` | 1,000 | 153.4 | 153.4 |
| `cudaEventQuery` | `(outside E-step files)` | 274,414 | 147.6 | 0.5 |
| `cudaEventRecord` | `acc_ml_optimiser_impl.h:779` | 1,000 | 126.6 | 126.6 |
| `cudaMemcpyAsync` | `(outside E-step files)` | 15 | 36.1 | 2406.9 |
| `cudaMemcpyAsync` | `acc_ml_optimiser_impl.h:3002` | 1,000 | 28.6 | 28.6 |
| `cuModuleLoadData` | `(outside E-step files)` | 38 | 26.9 | 707.7 |
| `cudaLaunchKernel` | `acc_ml_optimiser_impl.h:2358` | 4,000 | 18.7 | 4.7 |
| `cuLaunchKernel` | `(outside E-step files)` | 4,006 | 16.8 | 4.2 |
| `cuModuleUnload` | `(outside E-step files)` | 38 | 16.2 | 425.9 |
| `cudaEventQuery` | `acc_ml_optimiser_impl.h:2015` | 22,546 | 15.3 | 0.7 |
| `cudaLaunchKernel` | `acc_ml_optimiser_impl.h:2661` | 3,000 | 13.8 | 4.6 |
| `cudaLaunchKernel` | `acc_ml_optimiser_impl.h:440` | 2,000 | 13.1 | 6.5 |
| `cudaLaunchKernel` | `acc_helper_functions_impl.h:2323` | 2,000 | 13.0 | 6.5 |
| `cudaEventQuery` | `acc_ml_optimiser_impl.h:2317` | 24,801 | 12.5 | 0.5 |
| `cudaLaunchKernel` | `acc_ml_optimiser_impl.h:2045` | 2,000 | 12.5 | 6.3 |
| `cudaMemsetAsync` | `acc_ml_optimiser_impl.h:434` | 1,000 | 11.7 | 11.7 |
| `cudaLaunchKernel` | `acc_helper_functions_impl.h:1215` | 2,000 | 10.8 | 5.4 |
