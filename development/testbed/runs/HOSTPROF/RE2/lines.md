## CPU samples by E-step stage and leaf category (% of all samples)

| stage | total | RELION code | CUDA driver/runtime | profiler | libc/libm/omp | FFTW | kernel | other |
|---|---|---|---|---|---|---|---|---|
| `(outside E-step)` | 52.9 | 17.2 | 1.5 | 3.5 | 8.3 | 18.8 | 3.3 | 0.2 |
| `convertAllSquaredDifferencesToWeights` | 17.0 | 0.4 | 5.2 | 9.0 | 2.2 | 0.0 | 0.2 | 0.0 |
| `getFourierTransformsAndCtfs` | 9.4 | 2.5 | 2.2 | 3.7 | 1.0 | 0.0 | 0.1 | 0.0 |
| `storeWeightedSums` | 8.2 | 0.4 | 3.6 | 3.0 | 1.0 | 0.0 | 0.1 | 0.0 |
| `getAllSquaredDifferencesFine` | 3.7 | 0.2 | 0.8 | 2.1 | 0.5 | 0.0 | 0.1 | 0.0 |
| `accDoExpectationOneParticle` | 2.5 | 0.4 | 0.1 | 0.8 | 1.2 | 0.0 | 0.0 | 0.0 |
| `getAllSquaredDifferencesCoarse` | 2.2 | 0.1 | 0.3 | 1.5 | 0.2 | 0.0 | 0.0 | 0.0 |
| `AccPtr<float>::cpToHost` | 1.4 | 0.0 | 1.1 | 0.1 | 0.1 | 0.0 | 0.0 | 0.0 |
| `windowFourierTransform2` | 0.5 | 0.0 | 0.1 | 0.4 | 0.0 | 0.0 | 0.0 | 0.0 |
| `makeJobsForDiff2Fine` | 0.4 | 0.4 | 0.0 | 0.0 | 0.0 | 0.0 | 0.0 | 0.0 |
| `generateProjectionSetupFine` | 0.4 | 0.2 | 0.0 | 0.0 | 0.2 | 0.0 | 0.0 | 0.0 |
| `runDiff2KernelCoarse` | 0.3 | 0.0 | 0.0 | 0.2 | 0.1 | 0.0 | 0.0 | 0.0 |
| `generateEulerMatrices` | 0.3 | 0.3 | 0.0 | 0.0 | 0.0 | 0.0 | 0.0 | 0.0 |
| `runWavgKernel` | 0.2 | 0.0 | 0.0 | 0.2 | 0.0 | 0.0 | 0.0 | 0.0 |

# Line attribution — /opt/relion-opt-tools/testbed/runs/HOSTPROF/RE2/prof.sqlite

CPU samples 14952; charged to acc_ml_optimiser_impl.h,acc_helper_functions_impl.h: 7046 (47.1%). Load base 0x5dac160f3000.

## CPU samples by E-step source line

| line | enclosing function (inlined) | samples | share |
|---|---|---|---|
| `acc_ml_optimiser_impl.h:3642` | `void storeWeightedSums<MlOptimiserCuda>` | 476 | 3.2% |
| `acc_ml_optimiser_impl.h:2317` | `void convertAllSquaredDifferencesToWeights<MlOptimiserCuda>` | 266 | 1.8% |
| `acc_ml_optimiser_impl.h:2346` | `void convertAllSquaredDifferencesToWeights<MlOptimiserCuda>` | 236 | 1.6% |
| `acc_ml_optimiser_impl.h:527` | `void getFourierTransformsAndCtfs<MlOptimiserCuda>` | 236 | 1.6% |
| `acc_ml_optimiser_impl.h:2664` | `void convertAllSquaredDifferencesToWeights<MlOptimiserCuda>` | 214 | 1.4% |
| `acc_ml_optimiser_impl.h:2717` | `AccPtr<float>::cpToHost` | 203 | 1.4% |
| `acc_ml_optimiser_impl.h:703` | `void getFourierTransformsAndCtfs<MlOptimiserCuda>` | 197 | 1.3% |
| `acc_ml_optimiser_impl.h:2368` | `void convertAllSquaredDifferencesToWeights<MlOptimiserCuda>` | 171 | 1.1% |
| `acc_ml_optimiser_impl.h:440` | `void getFourierTransformsAndCtfs<MlOptimiserCuda>` | 162 | 1.1% |
| `acc_ml_optimiser_impl.h:2358` | `void convertAllSquaredDifferencesToWeights<MlOptimiserCuda>` | 151 | 1.0% |
| `acc_ml_optimiser_impl.h:3947` | `void accDoExpectationOneParticle<MlOptimiserCuda>` | 141 | 0.9% |
| `acc_ml_optimiser_impl.h:2738` | `void convertAllSquaredDifferencesToWeights<MlOptimiserCuda>` | 135 | 0.9% |
| `acc_ml_optimiser_impl.h:2661` | `void convertAllSquaredDifferencesToWeights<MlOptimiserCuda>` | 122 | 0.8% |
| `acc_ml_optimiser_impl.h:2650` | `void convertAllSquaredDifferencesToWeights<MlOptimiserCuda>` | 105 | 0.7% |
| `acc_ml_optimiser_impl.h:367` | `void getFourierTransformsAndCtfs<MlOptimiserCuda>` | 103 | 0.7% |
| `acc_ml_optimiser_impl.h:2649` | `void convertAllSquaredDifferencesToWeights<MlOptimiserCuda>` | 103 | 0.7% |
| `acc_ml_optimiser_impl.h:1945` | `void getAllSquaredDifferencesFine<MlOptimiserCuda>` | 101 | 0.7% |
| `acc_ml_optimiser_impl.h:2272` | `void convertAllSquaredDifferencesToWeights<MlOptimiserCuda>` | 95 | 0.6% |
| `acc_ml_optimiser_impl.h:2347` | `void convertAllSquaredDifferencesToWeights<MlOptimiserCuda>` | 92 | 0.6% |
| `acc_ml_optimiser_impl.h:3001` | `void storeWeightedSums<MlOptimiserCuda>` | 78 | 0.5% |
| `acc_ml_optimiser_impl.h:1471` | `void getAllSquaredDifferencesCoarse<MlOptimiserCuda>` | 76 | 0.5% |
| `acc_ml_optimiser_impl.h:661` | `void getFourierTransformsAndCtfs<MlOptimiserCuda>` | 73 | 0.5% |
| `acc_ml_optimiser_impl.h:3147` | `void storeWeightedSums<MlOptimiserCuda>` | 72 | 0.5% |
| `acc_ml_optimiser_impl.h:272` | `void getFourierTransformsAndCtfs<MlOptimiserCuda>` | 72 | 0.5% |
| `acc_ml_optimiser_impl.h:2015` | `void convertAllSquaredDifferencesToWeights<MlOptimiserCuda>` | 69 | 0.5% |

## CUDA runtime time by API and E-step line (public entry points only; total 3046 ms)

| API | line | calls | total ms | mean µs |
|---|---|---|---|---|
| `cudaMemcpyAsync` | `acc_ml_optimiser_impl.h:3642` | 1,000 | 451.8 | 451.8 |
| `cudaMemcpyAsync` | `acc_ml_optimiser_impl.h:2717` | 1,000 | 359.0 | 359.0 |
| `cudaMemcpyAsync` | `acc_ml_optimiser_impl.h:527` | 2,000 | 177.0 | 88.5 |
| `cudaMemcpyAsync` | `acc_ml_optimiser_impl.h:2664` | 1,000 | 163.5 | 163.5 |
| `cudaMemcpyAsync` | `acc_ml_optimiser_impl.h:703` | 2,000 | 141.8 | 70.9 |
| `cudaMemcpyAsync` | `acc_ml_optimiser_impl.h:2317` | 1,000 | 121.8 | 121.8 |
| `cudaMemcpyAsync` | `acc_ml_optimiser_impl.h:2368` | 1,000 | 114.7 | 114.7 |
| `cudaMemcpyAsync` | `(outside E-step files)` | 15 | 99.1 | 6605.2 |
| `cudaEventRecord` | `(outside E-step files)` | 54,038 | 98.7 | 1.8 |
| `cudaMemcpyAsync` | `acc_ml_optimiser_impl.h:2369` | 1,000 | 77.9 | 77.9 |
| `cudaMemcpyAsync` | `acc_ml_optimiser_impl.h:3001` | 1,000 | 74.2 | 74.2 |
| `cudaEventQuery` | `(outside E-step files)` | 91,206 | 61.3 | 0.7 |
| `cuModuleUnload` | `(outside E-step files)` | 38 | 60.7 | 1598.1 |
| `cuModuleLoadData` | `(outside E-step files)` | 38 | 54.8 | 1442.6 |
| `cudaMemcpyAsync` | `acc_ml_optimiser_impl.h:771` | 1,000 | 42.6 | 42.6 |
| `cudaEventRecord` | `acc_ml_optimiser_impl.h:666` | 2,000 | 40.5 | 20.3 |
| `cudaMemcpyAsync` | `acc_ml_optimiser_impl.h:440` | 1,000 | 35.3 | 35.3 |
| `cudaMemcpyAsync` | `acc_ml_optimiser_impl.h:1817` | 1,000 | 29.4 | 29.4 |
| `cudaMemsetAsync` | `acc_ml_optimiser_impl.h:2346` | 6,000 | 27.4 | 4.6 |
| `cudaLaunchKernel` | `acc_ml_optimiser_impl.h:2346` | 6,000 | 27.3 | 4.5 |
| `cudaMemcpyAsync` | `acc_ml_optimiser_impl.h:1816` | 1,000 | 25.2 | 25.2 |
| `cudaMemcpyAsync` | `acc_ml_optimiser_impl.h:1815` | 1,000 | 21.3 | 21.3 |
| `cudaMemcpyAsync` | `acc_ml_optimiser_impl.h:3002` | 1,000 | 18.7 | 18.7 |
| `cudaLaunchKernel` | `acc_ml_optimiser_impl.h:2358` | 4,000 | 18.3 | 4.6 |
| `cudaEventRecord` | `acc_ml_optimiser_impl.h:779` | 1,000 | 17.2 | 17.2 |
