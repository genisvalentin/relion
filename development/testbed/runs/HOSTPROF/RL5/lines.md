## CPU samples by E-step stage and leaf category (% of all samples)

| stage | total | RELION code | CUDA driver/runtime | profiler | libc/libm/omp | FFTW | kernel | other |
|---|---|---|---|---|---|---|---|---|
| `(outside E-step)` | 54.0 | 18.2 | 1.9 | 3.2 | 8.7 | 18.0 | 3.7 | 0.2 |
| `getFourierTransformsAndCtfs` | 12.1 | 4.4 | 2.1 | 3.3 | 2.3 | 0.0 | 0.1 | 0.0 |
| `convertAllSquaredDifferencesToWeights` | 10.2 | 0.3 | 1.5 | 6.6 | 1.7 | 0.0 | 0.1 | 0.0 |
| `storeWeightedSums` | 7.2 | 2.0 | 1.6 | 2.7 | 0.9 | 0.0 | 0.0 | 0.0 |
| `getAllSquaredDifferencesCoarse` | 5.3 | 0.8 | 0.7 | 2.8 | 0.9 | 0.0 | 0.1 | 0.0 |
| `getAllSquaredDifferencesFine` | 4.8 | 1.5 | 0.5 | 1.9 | 0.8 | 0.0 | 0.0 | 0.0 |
| `accDoExpectationOneParticle` | 3.9 | 0.1 | 0.2 | 0.7 | 2.8 | 0.0 | 0.0 | 0.0 |
| `windowFourierTransform2` | 0.5 | 0.0 | 0.1 | 0.3 | 0.1 | 0.0 | 0.0 | 0.0 |
| `runDiff2KernelCoarse` | 0.3 | 0.0 | 0.1 | 0.2 | 0.0 | 0.0 | 0.0 | 0.0 |
| `buildCorrImage` | 0.3 | 0.3 | 0.0 | 0.0 | 0.0 | 0.0 | 0.0 | 0.0 |
| `AccPtr<float>::cpToHost` | 0.3 | 0.0 | 0.1 | 0.1 | 0.0 | 0.0 | 0.0 | 0.0 |
| `runWavgKernel` | 0.2 | 0.0 | 0.1 | 0.2 | 0.0 | 0.0 | 0.0 | 0.0 |
| `runDiff2KernelFine` | 0.2 | 0.0 | 0.1 | 0.1 | 0.0 | 0.0 | 0.0 | 0.0 |
| `runBackProjectKernel` | 0.2 | 0.0 | 0.0 | 0.1 | 0.0 | 0.0 | 0.0 | 0.0 |

# Line attribution — /opt/relion-opt-tools/testbed/runs/HOSTPROF/RL5/prof.sqlite

CPU samples 15369; charged to acc_ml_optimiser_impl.h,acc_helper_functions_impl.h: 7069 (46.0%). Load base 0x5a2e0319a000.

## CPU samples by E-step source line

| line | enclosing function (inlined) | samples | share |
|---|---|---|---|
| `acc_ml_optimiser_impl.h:1162` | `void getAllSquaredDifferencesCoarse<MlOptimiserCuda>` | 283 | 1.8% |
| `acc_ml_optimiser_impl.h:527` | `void getFourierTransformsAndCtfs<MlOptimiserCuda>` | 231 | 1.5% |
| `acc_ml_optimiser_impl.h:3947` | `void accDoExpectationOneParticle<MlOptimiserCuda>` | 223 | 1.5% |
| `acc_ml_optimiser_impl.h:703` | `void getFourierTransformsAndCtfs<MlOptimiserCuda>` | 221 | 1.4% |
| `acc_ml_optimiser_impl.h:867` | `getFourierTransformsAndCtfs<MlOptimiserCuda>` | 195 | 1.3% |
| `acc_ml_optimiser_impl.h:4152` | `void accDoExpectationOneParticle<MlOptimiserCuda>` | 172 | 1.1% |
| `acc_ml_optimiser_impl.h:440` | `void getFourierTransformsAndCtfs<MlOptimiserCuda>` | 167 | 1.1% |
| `acc_ml_optimiser_impl.h:1515` | `void getAllSquaredDifferencesFine<MlOptimiserCuda>` | 160 | 1.0% |
| `acc_ml_optimiser_impl.h:175` | `void getFourierTransformsAndCtfs<MlOptimiserCuda>` | 144 | 0.9% |
| `acc_ml_optimiser_impl.h:3642` | `void storeWeightedSums<MlOptimiserCuda>` | 129 | 0.8% |
| `acc_ml_optimiser_impl.h:2738` | `void convertAllSquaredDifferencesToWeights<MlOptimiserCuda>` | 128 | 0.8% |
| `acc_ml_optimiser_impl.h:2358` | `void convertAllSquaredDifferencesToWeights<MlOptimiserCuda>` | 119 | 0.8% |
| `acc_ml_optimiser_impl.h:2661` | `void convertAllSquaredDifferencesToWeights<MlOptimiserCuda>` | 117 | 0.8% |
| `acc_ml_optimiser_impl.h:367` | `void getFourierTransformsAndCtfs<MlOptimiserCuda>` | 100 | 0.7% |
| `acc_ml_optimiser_impl.h:2317` | `void convertAllSquaredDifferencesToWeights<MlOptimiserCuda>` | 98 | 0.6% |
| `acc_ml_optimiser_impl.h:2347` | `void convertAllSquaredDifferencesToWeights<MlOptimiserCuda>` | 94 | 0.6% |
| `acc_ml_optimiser_impl.h:2650` | `void convertAllSquaredDifferencesToWeights<MlOptimiserCuda>` | 92 | 0.6% |
| `acc_ml_optimiser_impl.h:1482` | `void getAllSquaredDifferencesCoarse<MlOptimiserCuda>` | 90 | 0.6% |
| `acc_ml_optimiser_impl.h:272` | `void getFourierTransformsAndCtfs<MlOptimiserCuda>` | 87 | 0.6% |
| `acc_ml_optimiser_impl.h:1945` | `void getAllSquaredDifferencesFine<MlOptimiserCuda>` | 84 | 0.5% |
| `acc_ml_optimiser_impl.h:1092` | `void getAllSquaredDifferencesCoarse<MlOptimiserCuda>` | 84 | 0.5% |
| `acc_ml_optimiser_impl.h:3147` | `void storeWeightedSums<MlOptimiserCuda>` | 81 | 0.5% |
| `acc_ml_optimiser_impl.h:661` | `void getFourierTransformsAndCtfs<MlOptimiserCuda>` | 75 | 0.5% |
| `acc_ml_optimiser_impl.h:4155` | `void accDoExpectationOneParticle<MlOptimiserCuda>` | 68 | 0.4% |
| `acc_ml_optimiser_impl.h:1471` | `void getAllSquaredDifferencesCoarse<MlOptimiserCuda>` | 61 | 0.4% |
| `acc_ml_optimiser_impl.h:660` | `void getFourierTransformsAndCtfs<MlOptimiserCuda>` | 59 | 0.4% |
| `acc_ml_optimiser_impl.h:2272` | `void convertAllSquaredDifferencesToWeights<MlOptimiserCuda>` | 59 | 0.4% |
| `acc_ml_optimiser_impl.h:2346` | `void convertAllSquaredDifferencesToWeights<MlOptimiserCuda>` | 53 | 0.3% |
| `acc_ml_optimiser_impl.h:2649` | `void convertAllSquaredDifferencesToWeights<MlOptimiserCuda>` | 51 | 0.3% |
| `acc_ml_optimiser_impl.h:2765` | `void storeWeightedSums<MlOptimiserCuda>` | 50 | 0.3% |

## CUDA runtime time by API and E-step line (public entry points only; total 1828 ms)

| API | line | calls | total ms | mean µs |
|---|---|---|---|---|
| `cudaMemcpyAsync` | `(outside E-step files)` | 10 | 166.5 | 16652.0 |
| `cudaMemcpyAsync` | `acc_ml_optimiser_impl.h:3642` | 1,000 | 103.1 | 103.1 |
| `cudaMemcpyAsync` | `acc_ml_optimiser_impl.h:527` | 2,000 | 89.0 | 44.5 |
| `cudaEventRecord` | `(outside E-step files)` | 56,032 | 82.5 | 1.5 |
| `cudaMemcpyAsync` | `acc_ml_optimiser_impl.h:703` | 2,000 | 74.2 | 37.1 |
| `cuModuleUnload` | `(outside E-step files)` | 38 | 70.6 | 1859.0 |
| `cuModuleLoadData` | `(outside E-step files)` | 38 | 69.3 | 1824.0 |
| `cudaEventQuery` | `(outside E-step files)` | 73,942 | 62.1 | 0.8 |
| `cudaMemcpyAsync` | `acc_ml_optimiser_impl.h:440` | 1,000 | 39.8 | 39.8 |
| `cudaMemcpyAsync` | `acc_ml_optimiser_impl.h:3238` | 1,000 | 27.8 | 27.8 |
| `cudaMemcpyAsync` | `acc_ml_optimiser_impl.h:1162` | 6,000 | 27.0 | 4.5 |
| `cudaMemcpyAsync` | `acc_ml_optimiser_impl.h:3286` | 1,000 | 21.1 | 21.1 |
| `cudaEventRecord` | `acc_ml_optimiser_impl.h:666` | 2,000 | 20.4 | 10.2 |
| `cudaMemcpyAsync` | `acc_ml_optimiser_impl.h:771` | 1,000 | 19.6 | 19.6 |
| `cuLaunchKernel` | `(outside E-step files)` | 4,006 | 19.0 | 4.7 |
| `cudaMemcpyAsync` | `acc_ml_optimiser_impl.h:3305` | 1,000 | 17.8 | 17.8 |
| `cudaMemcpyAsync` | `acc_ml_optimiser_impl.h:1664` | 1,000 | 16.7 | 16.7 |
| `cudaMemcpyAsync` | `acc_ml_optimiser_impl.h:2368` | 1,000 | 15.5 | 15.5 |
| `cudaMemcpyAsync` | `acc_ml_optimiser_impl.h:2317` | 1,000 | 15.4 | 15.4 |
| `cudaMemcpyAsync` | `acc_ml_optimiser_impl.h:2717` | 1,000 | 15.3 | 15.3 |
| `cudaMemcpyAsync` | `acc_ml_optimiser_impl.h:3001` | 1,000 | 15.3 | 15.3 |
| `cudaLaunchKernel` | `acc_ml_optimiser_impl.h:2358` | 3,000 | 15.2 | 5.1 |
| `cudaMemcpyAsync` | `acc_ml_optimiser_impl.h:2664` | 1,000 | 15.2 | 15.2 |
| `cudaMemsetAsync` | `acc_ml_optimiser_impl.h:434` | 1,000 | 15.2 | 15.2 |
| `cudaLaunchKernel` | `acc_ml_optimiser_impl.h:2661` | 3,000 | 14.8 | 4.9 |
| `cudaMemcpyAsync` | `acc_ml_optimiser_impl.h:2369` | 1,000 | 14.5 | 14.5 |
| `cudaMemcpyAsync` | `acc_ml_optimiser_impl.h:3002` | 1,000 | 13.7 | 13.7 |
| `cudaMemcpyAsync` | `acc_ml_optimiser_impl.h:1665` | 1,000 | 13.6 | 13.6 |
| `cudaMemcpyAsync` | `acc_ml_optimiser_impl.h:1338` | 1,000 | 13.3 | 13.3 |
| `cudaMemcpy3D` | `(outside E-step files)` | 3 | 13.3 | 4433.5 |
