# Compile guards (review items 6 and 11)
Preprocessed with the A2b-dpacc build's include list (nvcc -E / g++ -E); counts of A2 code in the translation units.

| TU / defines | doBlock | cublasGemmEx( | rescore_kernel | stub release fns | ml_optimiser.cpp block-size code |
|---|---|---|---|---|---|
| cuda_ml_optimiser.cu, -DACC_DOUBLE_PRECISION (CMake DoublePrec_ACC=ON: RELION_A2_BATCH_ENABLED not defined) | 0 | 0 | 0 | 1 | - |
| cuda_ml_optimiser.cu, -DACC_DOUBLE_PRECISION -DRELION_A2_BATCH_ENABLED (forced) | 0 | 0 | 0 | 1 | 0 |
| cuda_ml_optimiser.cu, single precision + RELION_A2_BATCH_ENABLED | 2 | 5 | 2 | 0 | 1 |
| cuda_ml_optimiser.cu, single precision, A2_BATCH=OFF | 0 | 0 | 0 | 1 | 0 |

CMake: `A2b-dpacc.configure.log` / `A2b-off.configure.log` print "A2 batched coarse scorer compiled out"; builds/A2b-off/bin/relion_refine
links no libcublas (ldd), builds/A2b links libcublas + libcublasLt. A full DoublePrec_ACC build does not compile on this tree for an
unrelated, pre-existing reason (src/acc/acc_projector_impl.h: mdlReal/mdlImag undefined under PROJECTOR_NO_TEXTURES; file untouched
since 4e887dad), so the double-precision guard is verified at preprocessor level only.
The CUDART_VERSION >= 11010 guard was not exercised (only CUDA 13.2 is installed).
