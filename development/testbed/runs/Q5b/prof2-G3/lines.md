## CPU samples by E-step stage and leaf category (% of all samples)

| stage | total | RELION code | CUDA driver/runtime | profiler | libc/libm/omp | FFTW | kernel | other |
|---|---|---|---|---|---|---|---|---|
| `convertAllSquaredDifferencesToWeights` | 47.2 | 1.5 | 33.9 | 7.2 | 4.6 | 0.0 | 0.1 | 0.0 |
| `(outside E-step)` | 19.8 | 5.4 | 0.4 | 3.0 | 3.6 | 6.1 | 1.1 | 0.1 |
| `getFourierTransformsAndCtfs` | 15.0 | 2.3 | 8.5 | 2.6 | 1.5 | 0.0 | 0.0 | 0.0 |
| `storeWeightedSums` | 8.6 | 0.7 | 5.1 | 1.8 | 1.0 | 0.0 | 0.0 | 0.0 |
| `accDoExpectationOneParticle` | 3.3 | 2.1 | 0.1 | 0.7 | 0.3 | 0.0 | 0.0 | 0.0 |
| `getAllSquaredDifferencesFine` | 2.5 | 0.4 | 0.2 | 1.5 | 0.4 | 0.0 | 0.0 | 0.0 |
| `getAllSquaredDifferencesCoarse` | 1.8 | 0.2 | 0.2 | 1.0 | 0.3 | 0.0 | 0.0 | 0.0 |
| `windowFourierTransform2` | 0.4 | 0.0 | 0.1 | 0.3 | 0.1 | 0.0 | 0.0 | 0.0 |
| `generateProjectionSetupFine` | 0.4 | 0.3 | 0.0 | 0.0 | 0.0 | 0.0 | 0.0 | 0.0 |
| `runDiff2KernelCoarse` | 0.3 | 0.0 | 0.1 | 0.1 | 0.1 | 0.0 | 0.0 | 0.0 |
| `buildCorrImage` | 0.2 | 0.2 | 0.0 | 0.0 | 0.0 | 0.0 | 0.0 | 0.0 |
| `runDiff2KernelFine` | 0.2 | 0.0 | 0.1 | 0.1 | 0.0 | 0.0 | 0.0 | 0.0 |
| `runWavgKernel` | 0.1 | 0.0 | 0.0 | 0.1 | 0.0 | 0.0 | 0.0 | 0.0 |
| `runCollect2jobs` | 0.1 | 0.0 | 0.0 | 0.1 | 0.0 | 0.0 | 0.0 | 0.0 |

# Line attribution — /opt/relion-opt-tools/testbed/runs/Q5b/prof2-G3/prof.sqlite

CPU samples 23526; charged to acc_ml_optimiser_impl.h,acc_helper_functions_impl.h: 18878 (80.2%). Load base 0x5eb592d5b000.

## CPU samples by E-step source line

| line | enclosing function (inlined) | samples | share |
|---|---|---|---|
| `acc_ml_optimiser_impl.h:2317` | `void convertAllSquaredDifferencesToWeights<MlOptimiserCuda>` | 4546 | 19.3% |
| `acc_ml_optimiser_impl.h:2548` | `void convertAllSquaredDifferencesToWeights<MlOptimiserCuda>` | 1589 | 6.8% |
| `acc_ml_optimiser_impl.h:2044` | `void convertAllSquaredDifferencesToWeights<MlOptimiserCuda>` | 1236 | 5.3% |
| `acc_ml_optimiser_impl.h:527` | `void getFourierTransformsAndCtfs<MlOptimiserCuda>` | 1093 | 4.6% |
| `acc_ml_optimiser_impl.h:3608` | `void storeWeightedSums<MlOptimiserCuda>` | 822 | 3.5% |
| `acc_ml_optimiser_impl.h:2368` | `void convertAllSquaredDifferencesToWeights<MlOptimiserCuda>` | 691 | 2.9% |
| `acc_ml_optimiser_impl.h:703` | `void getFourierTransformsAndCtfs<MlOptimiserCuda>` | 654 | 2.8% |
| `acc_ml_optimiser_impl.h:440` | `void getFourierTransformsAndCtfs<MlOptimiserCuda>` | 583 | 2.5% |
| `acc_ml_optimiser_impl.h:2977` | `void storeWeightedSums<MlOptimiserCuda>` | 440 | 1.9% |
| `acc_ml_optimiser_impl.h:2640` | `void convertAllSquaredDifferencesToWeights<MlOptimiserCuda>` | 382 | 1.6% |
| `acc_ml_optimiser_impl.h:771` | `void getFourierTransformsAndCtfs<MlOptimiserCuda>` | 306 | 1.3% |
| `acc_ml_optimiser_impl.h:4037` | `void accDoExpectationOneParticle<MlOptimiserCuda>` | 302 | 1.3% |
| `acc_ml_optimiser_impl.h:2369` | `void convertAllSquaredDifferencesToWeights<MlOptimiserCuda>` | 277 | 1.2% |
| `acc_ml_optimiser_impl.h:2602` | `void convertAllSquaredDifferencesToWeights<MlOptimiserCuda>` | 182 | 0.8% |
| `acc_ml_optimiser_impl.h:272` | `void getFourierTransformsAndCtfs<MlOptimiserCuda>` | 174 | 0.7% |
| `acc_ml_optimiser_impl.h:2358` | `void convertAllSquaredDifferencesToWeights<MlOptimiserCuda>` | 154 | 0.7% |
| `acc_ml_optimiser_impl.h:2015` | `void convertAllSquaredDifferencesToWeights<MlOptimiserCuda>` | 150 | 0.6% |
| `acc_ml_optimiser_impl.h:2041` | `void convertAllSquaredDifferencesToWeights<MlOptimiserCuda>` | 148 | 0.6% |
| `acc_ml_optimiser_impl.h:2272` | `void convertAllSquaredDifferencesToWeights<MlOptimiserCuda>` | 135 | 0.6% |
| `acc_ml_optimiser_impl.h:1471` | `void getAllSquaredDifferencesCoarse<MlOptimiserCuda>` | 114 | 0.5% |
| `acc_ml_optimiser_impl.h:2714` | `void convertAllSquaredDifferencesToWeights<MlOptimiserCuda>` | 112 | 0.5% |
| `acc_ml_optimiser_impl.h:2016` | `void convertAllSquaredDifferencesToWeights<MlOptimiserCuda>` | 107 | 0.5% |

## CUDA runtime time by API and E-step line (public entry points only; total 11763 ms)

| API | line | calls | total ms | mean µs |
|---|---|---|---|---|
| `cudaMemcpyAsync` | `acc_ml_optimiser_impl.h:2317` | 1,000 | 3313.0 | 3313.0 |
| `cudaMemcpyAsync` | `acc_ml_optimiser_impl.h:2044` | 2,000 | 1220.3 | 610.2 |
| `cudaMemcpyAsync` | `acc_ml_optimiser_impl.h:2548` | 1,000 | 1101.3 | 1101.3 |
| `cudaMemcpyAsync` | `acc_ml_optimiser_impl.h:527` | 2,000 | 987.5 | 493.7 |
| `cudaMemcpyAsync` | `acc_ml_optimiser_impl.h:3608` | 1,000 | 860.1 | 860.1 |
| `cudaMemcpyAsync` | `acc_ml_optimiser_impl.h:2368` | 1,000 | 519.8 | 519.8 |
| `cudaMemcpyAsync` | `acc_ml_optimiser_impl.h:703` | 2,000 | 496.5 | 248.3 |
| `cudaMemcpyAsync` | `acc_ml_optimiser_impl.h:440` | 1,000 | 363.2 | 363.2 |
| `cudaMemcpyAsync` | `acc_ml_optimiser_impl.h:2977` | 1,000 | 331.2 | 331.2 |
| `cudaMemcpyAsync` | `acc_ml_optimiser_impl.h:2640` | 1,000 | 291.4 | 291.4 |
| `cudaEventRecord` | `(outside E-step files)` | 64,044 | 280.5 | 4.4 |
| `cudaMemcpyAsync` | `acc_ml_optimiser_impl.h:771` | 1,000 | 275.5 | 275.5 |
| `cudaMemcpyAsync` | `acc_ml_optimiser_impl.h:2369` | 1,000 | 238.1 | 238.1 |
| `cudaEventQuery` | `(outside E-step files)` | 274,932 | 144.0 | 0.5 |
| `cudaMemcpyAsync` | `acc_ml_optimiser_impl.h:2602` | 1,000 | 132.4 | 132.4 |
| `cudaEventRecord` | `acc_ml_optimiser_impl.h:779` | 1,000 | 88.1 | 88.1 |
| `cudaEventRecord` | `acc_ml_optimiser_impl.h:660` | 1,000 | 70.3 | 70.3 |
| `cudaEventRecord` | `acc_ml_optimiser_impl.h:661` | 1,000 | 39.2 | 39.2 |
| `cudaMemcpyAsync` | `(outside E-step files)` | 15 | 36.5 | 2433.0 |
| `cudaEventRecord` | `acc_ml_optimiser_impl.h:666` | 2,000 | 28.3 | 14.2 |
| `cudaEventCreateWithFlags` | `(outside E-step files)` | 72 | 27.6 | 383.5 |
| `cuModuleLoadData` | `(outside E-step files)` | 38 | 27.4 | 721.2 |
