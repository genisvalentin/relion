# A3 GEMM screen (shared projection matrix + batched FP32 SGEMM) vs production v3

Source `0fd2fa30a294bbae6de3ead69ab475056991f5ed`; tool `tests/a3_gemm_screen.cu`; build command in `build.cmd`.

## RG3: O=36864 T=21 P=1300 (8 distinct particles, NVIDIA RTX 2000 Ada Generation Laptop GPU)

- slot b uses captured particle b % 8 (distinct particles up to B=8, cycled beyond); eulers and translations identical across captures
- cublasGemmEx FP32 in/out, CUBLAS_COMPUTE_32F, CUBLAS_DEFAULT_MATH, CUBLAS_GEMM_DEFAULT; layout0 X: m=T*B n=O k=2P (X^T = RHS^T Proj); layout1 X: m=O n=T*B k=2P; R: m=B n=O k=P
- repeats 7; CUDA events, median; GEMM batch = per-particle production prep_kernel + RHS build + image norm + X and R GEMMs + combine (seed + R + I - 2X into per-particle [o*T+t] layout); production = d2c_tiled::run (prep + v3), interleaved with the GEMM batches

Sustained (back-to-back, GPU at its 35 W power cap): proj build 3.314 ms; production v3 3.099 ms/particle (isolated 3.448, of which prep 0.012); square SGEMM 4096 5.52 TFLOP/s

| B | layout | batch ms | per-particle ms | GEMM-only per particle ms | GEMM TFLOP/s | speedup vs v3 |
|---|---|---|---|---|---|---|
| 1 | 0 | 3.419 | 3.419 | 3.349 | 1.23 | 0.91x |
| 1 | 1 | 3.494 | 3.494 | 3.372 | 1.22 | 0.89x |
| 2 | 0 | 4.320 | 2.160 | 2.105 | 1.96 | 1.43x |
| 2 | 1 | 4.245 | 2.122 | 1.991 | 2.07 | 1.46x |
| 4 | 0 | 6.506 | 1.627 | 1.618 | 2.55 | 1.91x |
| 4 | 1 | 7.225 | 1.806 | 1.667 | 2.47 | 1.72x |
| 8 | 0 | 10.043 | 1.255 | 1.202 | 3.43 | 2.47x |
| 8 | 1 | 10.618 | 1.327 | 1.182 | 3.49 | 2.33x |
| 16 | 0 | 18.974 | 1.186 | 1.094 | 3.77 | 2.61x |
| 16 | 1 | 19.548 | 1.222 | 1.107 | 3.72 | 2.54x |
| 32 | 0 | 33.820 | 1.057 | 0.943 | 4.37 | 2.93x |
| 32 | 1 | 34.859 | 1.089 | 0.964 | 4.28 | 2.84x |

Duty-cycled (40 ms idle before each sample, layout 0): proj build 3.252 ms; production v3 2.618 ms

| B | per-particle ms | speedup vs v3 |
|---|---|---|
| 1 | 3.450 | 0.76x |
| 2 | 2.047 | 1.28x |
| 4 | 1.494 | 1.75x |
| 8 | 1.066 | 2.46x |
| 16 | 0.994 | 2.63x |
| 32 | 0.888 | 2.95x |

Memory: Proj 365.6 MiB + |Proj|^2 182.8 MiB = 548.4 MiB; batch workspace at B=32 294.8 MiB (+ prep scratch 5.4 MiB); model textures 8.4 MiB

Batch(B=8) vs B=1 max |diff| per layout: [0.000854492, 0.000854492]; PEDANTIC vs DEFAULT math max |diff|: [0, 0]

| particle | arm | max rel | max abs(score-min) | same, d<30 | argmin | top-1000 rank changed / set missing | top-1000 orient. rank changed / missing |
|---|---|---|---|---|---|---|---|
| 506 | gemm_l0_vs_golden | 6.10e-07 | 8.54e-04 | 3.66e-04 | same | 2 / 0 | 6 / 0 |
| 506 | gemm_l1_vs_golden | 6.10e-07 | 8.54e-04 | 3.66e-04 | same | 2 / 0 | 6 / 0 |
| 506 | production_vs_golden | 0.00e+00 | 0.00e+00 | 0.00e+00 | same | 0 / 0 | 0 / 0 |
| 506 | gemm_l0_vs_fp64 | 3.81e-07 | 5.36e-04 | 2.14e-04 | same | 4 / 0 | 2 / 0 |
| 506 | golden_vs_fp64 | 5.37e-07 | 7.50e-04 | 2.85e-04 | same | 2 / 0 | 4 / 0 |
| 339 | gemm_l0_vs_golden | 6.10e-07 | 9.77e-04 | 1.22e-04 | same | 6 / 0 | 8 / 0 |
| 339 | gemm_l1_vs_golden | 6.10e-07 | 9.77e-04 | 1.22e-04 | same | 6 / 0 | 8 / 0 |
| 339 | production_vs_golden | 0.00e+00 | 0.00e+00 | 0.00e+00 | same | 0 / 0 | 0 / 0 |
| 339 | gemm_l0_vs_fp64 | 5.10e-07 | 6.66e-04 | 6.98e-05 | same | 6 / 0 | 2 / 0 |
| 339 | golden_vs_fp64 | 4.92e-07 | 6.22e-04 | 5.23e-05 | same | 8 / 0 | 6 / 0 |
| 954 | gemm_l0_vs_golden | 5.98e-07 | 8.54e-04 | 1.22e-04 | same | 6 / 0 | 4 / 0 |
| 954 | gemm_l1_vs_golden | 5.98e-07 | 8.54e-04 | 1.22e-04 | same | 6 / 0 | 4 / 0 |
| 954 | production_vs_golden | 0.00e+00 | 0.00e+00 | 0.00e+00 | same | 0 / 0 | 0 / 0 |
| 954 | gemm_l0_vs_fp64 | 4.05e-07 | 6.46e-04 | 1.85e-04 | same | 4 / 0 | 2 / 0 |
| 954 | golden_vs_fp64 | 4.83e-07 | 6.54e-04 | 1.51e-04 | same | 6 / 0 | 2 / 0 |
| 812 | gemm_l0_vs_golden | 6.90e-07 | 7.93e-04 | 6.10e-04 | same | 8 / 0 | 4 / 0 |
| 812 | gemm_l1_vs_golden | 6.90e-07 | 7.93e-04 | 6.10e-04 | same | 8 / 0 | 4 / 0 |
| 812 | production_vs_golden | 0.00e+00 | 0.00e+00 | 0.00e+00 | same | 0 / 0 | 0 / 0 |
| 812 | gemm_l0_vs_fp64 | 5.81e-07 | 6.36e-04 | 4.27e-04 | same | 2 / 0 | 2 / 0 |
| 812 | golden_vs_fp64 | 4.39e-07 | 5.38e-04 | 2.37e-04 | same | 6 / 0 | 2 / 0 |
| 417 | gemm_l0_vs_golden | 5.97e-07 | 7.32e-04 | 4.88e-04 | same | 8 / 0 | 4 / 0 |
| 417 | gemm_l1_vs_golden | 5.97e-07 | 7.32e-04 | 4.88e-04 | same | 8 / 0 | 4 / 0 |
| 417 | production_vs_golden | 0.00e+00 | 0.00e+00 | 0.00e+00 | same | 0 / 0 | 0 / 0 |
| 417 | gemm_l0_vs_fp64 | 4.84e-07 | 5.97e-04 | 4.14e-04 | same | 6 / 0 | 0 / 0 |
| 417 | golden_vs_fp64 | 4.79e-07 | 7.03e-04 | 2.85e-04 | same | 10 / 0 | 4 / 0 |
| 504 | gemm_l0_vs_golden | 6.08e-07 | 9.77e-04 | 6.10e-04 | same | 10 / 0 | 12 / 0 |
| 504 | gemm_l1_vs_golden | 6.08e-07 | 9.77e-04 | 6.10e-04 | same | 10 / 0 | 12 / 0 |
| 504 | production_vs_golden | 0.00e+00 | 0.00e+00 | 0.00e+00 | same | 0 / 0 | 0 / 0 |
| 504 | gemm_l0_vs_fp64 | 5.04e-07 | 7.73e-04 | 4.91e-04 | same | 6 / 0 | 12 / 0 |
| 504 | golden_vs_fp64 | 5.34e-07 | 7.05e-04 | 3.36e-04 | same | 4 / 0 | 7 / 0 |
| 752 | gemm_l0_vs_golden | 5.97e-07 | 7.32e-04 | 3.66e-04 | same | 10 / 0 | 8 / 0 |
| 752 | gemm_l1_vs_golden | 5.97e-07 | 7.32e-04 | 3.66e-04 | same | 10 / 0 | 8 / 0 |
| 752 | production_vs_golden | 0.00e+00 | 0.00e+00 | 0.00e+00 | same | 0 / 0 | 0 / 0 |
| 752 | gemm_l0_vs_fp64 | 4.21e-07 | 6.40e-04 | 3.97e-04 | same | 6 / 0 | 10 / 0 |
| 752 | golden_vs_fp64 | 4.55e-07 | 7.36e-04 | 4.32e-04 | same | 8 / 0 | 2 / 0 |
| 913 | gemm_l0_vs_golden | 6.91e-07 | 7.93e-04 | 4.27e-04 | same | 14 / 0 | 2 / 0 |
| 913 | gemm_l1_vs_golden | 6.91e-07 | 7.93e-04 | 4.27e-04 | same | 14 / 0 | 2 / 0 |
| 913 | production_vs_golden | 0.00e+00 | 0.00e+00 | 0.00e+00 | same | 0 / 0 | 0 / 0 |
| 913 | gemm_l0_vs_fp64 | 4.43e-07 | 4.73e-04 | 3.60e-04 | same | 6 / 0 | 2 / 0 |
| 913 | golden_vs_fp64 | 5.22e-07 | 5.97e-04 | 3.47e-04 | same | 8 / 0 | 4 / 0 |

## G3: O=36864 T=21 P=1860 (8 distinct particles, NVIDIA RTX 2000 Ada Generation Laptop GPU)

- slot b uses captured particle b % 8 (distinct particles up to B=8, cycled beyond); eulers and translations identical across captures
- cublasGemmEx FP32 in/out, CUBLAS_COMPUTE_32F, CUBLAS_DEFAULT_MATH, CUBLAS_GEMM_DEFAULT; layout0 X: m=T*B n=O k=2P (X^T = RHS^T Proj); layout1 X: m=O n=T*B k=2P; R: m=B n=O k=P
- repeats 7; CUDA events, median; GEMM batch = per-particle production prep_kernel + RHS build + image norm + X and R GEMMs + combine (seed + R + I - 2X into per-particle [o*T+t] layout); production = d2c_tiled::run (prep + v3), interleaved with the GEMM batches

Sustained (back-to-back, GPU at its 35 W power cap): proj build 4.848 ms; production v3 4.530 ms/particle (isolated 4.265, of which prep 0.015); square SGEMM 4096 5.51 TFLOP/s

| B | layout | batch ms | per-particle ms | GEMM-only per particle ms | GEMM TFLOP/s | speedup vs v3 |
|---|---|---|---|---|---|---|
| 1 | 0 | 4.822 | 4.822 | 4.749 | 1.24 | 0.94x |
| 1 | 1 | 4.899 | 4.899 | 4.765 | 1.24 | 0.93x |
| 2 | 0 | 5.949 | 2.975 | 2.908 | 2.03 | 1.52x |
| 2 | 1 | 5.725 | 2.863 | 2.736 | 2.15 | 1.58x |
| 4 | 0 | 9.533 | 2.383 | 2.358 | 2.50 | 1.90x |
| 4 | 1 | 10.291 | 2.573 | 2.504 | 2.35 | 1.76x |
| 8 | 0 | 14.901 | 1.863 | 1.745 | 3.38 | 2.43x |
| 8 | 1 | 15.055 | 1.882 | 1.756 | 3.36 | 2.41x |
| 16 | 0 | 27.085 | 1.693 | 1.548 | 3.81 | 2.68x |
| 16 | 1 | 27.300 | 1.706 | 1.610 | 3.66 | 2.65x |
| 32 | 0 | 47.047 | 1.470 | 1.328 | 4.44 | 3.08x |
| 32 | 1 | 47.754 | 1.492 | 1.389 | 4.25 | 3.04x |

Duty-cycled (40 ms idle before each sample, layout 0): proj build 4.753 ms; production v3 3.694 ms

| B | per-particle ms | speedup vs v3 |
|---|---|---|
| 1 | 4.832 | 0.76x |
| 2 | 2.829 | 1.31x |
| 4 | 2.102 | 1.76x |
| 8 | 1.493 | 2.47x |
| 16 | 1.392 | 2.65x |
| 32 | 1.241 | 2.98x |

Memory: Proj 523.1 MiB + |Proj|^2 261.6 MiB = 784.7 MiB; batch workspace at B=32 297.8 MiB (+ prep scratch 7.7 MiB); model textures 3.5 MiB

Batch(B=8) vs B=1 max |diff| per layout: [0.000732422, 0.000732422]; PEDANTIC vs DEFAULT math max |diff|: [0, 0]

| particle | arm | max rel | max abs(score-min) | same, d<30 | argmin | top-1000 rank changed / set missing | top-1000 orient. rank changed / missing |
|---|---|---|---|---|---|---|---|
| 5 | gemm_l0_vs_golden | 6.49e-07 | 1.46e-03 | 7.32e-04 | same | 6 / 0 | 10 / 0 |
| 5 | gemm_l1_vs_golden | 6.49e-07 | 1.46e-03 | 7.32e-04 | same | 6 / 0 | 10 / 0 |
| 5 | production_vs_golden | 0.00e+00 | 0.00e+00 | 0.00e+00 | same | 0 / 0 | 0 / 0 |
| 5 | gemm_l0_vs_fp64 | 4.05e-07 | 7.80e-04 | 5.08e-04 | same | 4 / 0 | 2 / 0 |
| 5 | golden_vs_fp64 | 5.37e-07 | 1.14e-03 | 2.24e-04 | same | 6 / 0 | 8 / 0 |
| 157 | gemm_l0_vs_golden | 6.06e-07 | 8.54e-04 | 7.32e-04 | same | 2 / 0 | 4 / 0 |
| 157 | gemm_l1_vs_golden | 6.06e-07 | 8.54e-04 | 7.32e-04 | same | 2 / 0 | 4 / 0 |
| 157 | production_vs_golden | 0.00e+00 | 0.00e+00 | 0.00e+00 | same | 0 / 0 | 0 / 0 |
| 157 | gemm_l0_vs_fp64 | 4.43e-07 | 6.74e-04 | 3.73e-04 | same | 0 / 0 | 2 / 0 |
| 157 | golden_vs_fp64 | 5.45e-07 | 7.75e-04 | 3.59e-04 | same | 2 / 0 | 2 / 0 |
| 19 | gemm_l0_vs_golden | 6.94e-07 | 1.34e-03 | 6.10e-04 | same | 4 / 0 | 6 / 0 |
| 19 | gemm_l1_vs_golden | 6.94e-07 | 1.34e-03 | 6.10e-04 | same | 4 / 0 | 6 / 0 |
| 19 | production_vs_golden | 0.00e+00 | 0.00e+00 | 0.00e+00 | same | 0 / 0 | 0 / 0 |
| 19 | gemm_l0_vs_fp64 | 6.93e-07 | 1.35e-03 | 4.57e-04 | same | 2 / 0 | 6 / 0 |
| 19 | golden_vs_fp64 | 5.74e-07 | 8.42e-04 | 3.45e-04 | same | 2 / 0 | 0 / 0 |
| 87 | gemm_l0_vs_golden | 5.77e-07 | 1.22e-03 | 6.10e-04 | same | 10 / 0 | 4 / 0 |
| 87 | gemm_l1_vs_golden | 5.77e-07 | 1.22e-03 | 6.10e-04 | same | 10 / 0 | 4 / 0 |
| 87 | production_vs_golden | 0.00e+00 | 0.00e+00 | 0.00e+00 | same | 0 / 0 | 0 / 0 |
| 87 | gemm_l0_vs_fp64 | 3.46e-07 | 8.61e-04 | 7.18e-04 | same | 8 / 0 | 0 / 0 |
| 87 | golden_vs_fp64 | 5.00e-07 | 1.06e-03 | 2.29e-04 | same | 6 / 0 | 4 / 0 |
| 155 | gemm_l0_vs_golden | 9.48e-07 | 1.34e-03 | 9.77e-04 | same | 0 / 0 | 2 / 0 |
| 155 | gemm_l1_vs_golden | 9.48e-07 | 1.34e-03 | 9.77e-04 | same | 0 / 0 | 2 / 0 |
| 155 | production_vs_golden | 0.00e+00 | 0.00e+00 | 0.00e+00 | same | 0 / 0 | 0 / 0 |
| 155 | gemm_l0_vs_fp64 | 7.64e-07 | 1.05e-03 | 1.05e-03 | same | 0 / 0 | 0 / 0 |
| 155 | golden_vs_fp64 | 6.00e-07 | 1.23e-03 | 5.45e-04 | same | 0 / 0 | 2 / 0 |
| 84 | gemm_l0_vs_golden | 6.42e-07 | 1.10e-03 | 6.10e-04 | same | 2 / 0 | 7 / 0 |
| 84 | gemm_l1_vs_golden | 6.42e-07 | 1.10e-03 | 6.10e-04 | same | 2 / 0 | 7 / 0 |
| 84 | production_vs_golden | 0.00e+00 | 0.00e+00 | 0.00e+00 | same | 0 / 0 | 0 / 0 |
| 84 | gemm_l0_vs_fp64 | 5.03e-07 | 9.60e-04 | 8.20e-04 | same | 2 / 0 | 2 / 0 |
| 84 | golden_vs_fp64 | 4.97e-07 | 1.12e-03 | 2.09e-04 | same | 0 / 0 | 6 / 0 |
| 151 | gemm_l0_vs_golden | 7.78e-07 | 9.77e-04 | 4.88e-04 | same | 2 / 0 | 6 / 0 |
| 151 | gemm_l1_vs_golden | 7.78e-07 | 9.77e-04 | 4.88e-04 | same | 2 / 0 | 6 / 0 |
| 151 | production_vs_golden | 0.00e+00 | 0.00e+00 | 0.00e+00 | same | 0 / 0 | 0 / 0 |
| 151 | gemm_l0_vs_fp64 | 5.93e-07 | 7.01e-04 | 5.12e-04 | same | 6 / 0 | 4 / 0 |
| 151 | golden_vs_fp64 | 5.96e-07 | 8.71e-04 | 4.26e-04 | same | 8 / 0 | 2 / 0 |
| 69 | gemm_l0_vs_golden | 6.22e-07 | 1.46e-03 | 1.10e-03 | same | 6 / 0 | 2 / 0 |
| 69 | gemm_l1_vs_golden | 6.22e-07 | 1.46e-03 | 1.10e-03 | same | 6 / 0 | 2 / 0 |
| 69 | production_vs_golden | 0.00e+00 | 0.00e+00 | 0.00e+00 | same | 0 / 0 | 0 / 0 |
| 69 | gemm_l0_vs_fp64 | 4.18e-07 | 9.43e-04 | 8.03e-04 | same | 2 / 0 | 2 / 0 |
| 69 | golden_vs_fp64 | 5.39e-07 | 1.13e-03 | 6.65e-04 | same | 4 / 0 | 4 / 0 |

