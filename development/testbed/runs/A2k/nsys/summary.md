| regime | build | SGEMM kernels: calls / total ms | top SGEMM kernel (calls, avg us) | A2 kernels ms (proj build / rhs / norm / combine / rescore) | diff2_coarse v3 ms |
|---|---|---|---|---|---|
| G3 | A2c | 250 / 1534.41 | ampere_sgemm_64x64_tn (125, 10580.9) | 4.32 / 5.41 / 7.40 / 54.97 / 53.27 | 0.00 |
| G3 | A2k | 250 / 1157.78 | ampere_sgemm_64x64_tn (125, 7873.5) | 3.57 / 6.09 / 8.22 / 58.06 / 69.49 | 0.00 |
| RG3 | A2c | 250 / 1030.69 | ampere_sgemm_64x64_tn (125, 7042.8) | 2.97 / 4.82 / 5.45 / 52.74 / 43.22 | 0.00 |
| RG3 | A2k | 250 / 739.43 | ampere_sgemm_64x64_tn (125, 5093.9) | 2.13 / 4.57 / 5.20 / 45.50 / 46.61 | 0.00 |
