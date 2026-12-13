| point | checkpoint | active bodies | HEALPix order | image size | P update s | C update s | T update s |
|---|---|---:|---:|---:|---:|---:|---:|
| U1 | it000 | 3 | 4 | 136 | 100.9 | 97.1 | 101.7 |
| U7 | it006 | 2 | 5 | 212 | 93.6 | 86.8 | 87.3 |
| U12 | it011 | 1 | 7 | 218 | 181.3 | 199.6 | 173.1 |
| J14 | it013 | 3 | 7 | 288 | 963.2 | 971.1 | 1031.4 |

| point | iterate s | expectation s | follower set-up s | first loop s | second follower H10 wait s | second loop s | leader solvent FSC s | maximization s |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| U1 | 97.9 | 75.5 | 6.0 | 33.4 (r2) | 33.4 | 35.0 | 16.8 | 1.4 |
| U7 | 87.4 | 72.5 | 5.8 | 30.8 (r2) | 30.9 | 33.1 | 11.1 | 1.1 |
| U12 | 200.5 | 191.6 | 5.8 | 82.2 (r2) | 82.2 | 101.1 | 5.4 | 0.6 |
| J14 | 972.2 | 939.5 | 5.8 | 450.3 (r2) | 450.4 | 478.7 | 18.0 | 6.0 |

| point | follower | loop wall s | worker total s | priors | other-body subtraction | image read/prep/FFT | CTF + aberration (image) | coarse scoring | fine scoring | weighted sums + BP |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| U1 | 1 | 35.0 | 67.1 | 8.6 (13%) | 23.1 (34%) | 6.5 (10%) | 0.3 (0%) | 5.3 (8%) | 7.2 (11%) | 16.0 (24%) |
| U1 | 2 | 33.4 | 63.8 | 8.2 (13%) | 22.3 (35%) | 6.1 (10%) | 0.3 (0%) | 5.0 (8%) | 6.9 (11%) | 15.0 (23%) |
| U7 | 1 | 33.1 | 62.9 | 19.6 (31%) | 27.7 (44%) | 3.4 (5%) | 0.4 (1%) | 5.4 (9%) | 3.7 (6%) | 2.8 (4%) |
| U7 | 2 | 30.8 | 59.6 | 18.8 (31%) | 25.3 (42%) | 3.3 (6%) | 0.4 (1%) | 5.5 (9%) | 3.6 (6%) | 2.8 (5%) |
| U12 | 1 | 101.1 | 195.2 | 170.2 (87%) | 15.6 (8%) | 3.3 (2%) | 0.4 (0%) | 2.4 (1%) | 1.5 (1%) | 1.8 (1%) |
| U12 | 2 | 82.2 | 160.0 | 136.4 (85%) | 14.6 (9%) | 3.1 (2%) | 0.3 (0%) | 2.4 (1%) | 1.4 (1%) | 1.8 (1%) |
| J14 | 1 | 478.7 | 930.3 | 429.2 (46%) | 77.5 (8%) | 86.9 (9%) | 1.7 (0%) | 23.1 (2%) | 86.4 (9%) | 225.5 (24%) |
| J14 | 2 | 450.3 | 877.4 | 366.5 (42%) | 69.3 (8%) | 96.9 (11%) | 1.6 (0%) | 23.5 (3%) | 89.3 (10%) | 230.2 (26%) |

| point | rank 0 host VmHWM MiB | rank 1 host / GPU MiB | rank 2 host / GPU MiB | device used peak MiB | cgroup peak MiB |
|---|---:|---:|---:|---:|---:|
| U1 | 3490 | 3655 / 2922 | 3655 / 2922 | 5869 | 13616 |
| U7 | 3498 | 4013 / 2922 | 4016 / 3012 | 5959 | 17942 |
| U12 | 3539 | 4237 / 2922 | 4271 / 2956 | 5903 | 18213 |
| J14 | 3538 | 6192 / 2922 | 5670 / 3138 | 6085 | 19165 |

| point | follower | traced loop s | GPU kernel+copy union s | busy % | top shares (s) |
|---|---:|---:|---:|---:|---|
| U1 | 1 | 37.6 | 17.0 | 45 | cuda_kernel_backproject3D_bp 9.8, cuda_kernel_diff2_fine_pre_g 2.1, cuda_kernel_wavg_tiled 1.5 |
| U1 | 2 | 35.2 | 16.6 | 47 | cuda_kernel_backproject3D_bp 9.6, cuda_kernel_diff2_fine_pre_g 2.1, cuda_kernel_wavg_tiled 1.5 |
| U7 | 1 | 33.9 | 7.7 | 23 | diff2_coarse_v3_kernel 2.4, cuda_kernel_diff2_fine_pre_g 1.3, [memcpy H2D] 1.1 |
| U7 | 2 | 31.8 | 7.5 | 24 | diff2_coarse_v3_kernel 2.4, cuda_kernel_diff2_fine_pre_g 1.2, [memcpy H2D] 1.1 |
| U12 | 1 | 81.3 | 3.7 | 5 | [memcpy H2D] 0.9, cuda_kernel_backproject3D_bp 0.7, diff2_coarse_v3_kernel 0.6 |
| U12 | 2 | 76.1 | 3.6 | 5 | [memcpy H2D] 0.8, cuda_kernel_backproject3D_bp 0.7, diff2_coarse_v3_kernel 0.6 |
| J14 | 1 | 503.5 | 280.3 | 56 | cuda_kernel_backproject3D_bp 138.8, cuda_kernel_wavg_tiled 67.1, cuda_kernel_diff2_fine_pre_g 63.9 |
| J14 | 2 | 483.0 | 280.2 | 58 | cuda_kernel_backproject3D_bp 139.1, cuda_kernel_wavg_tiled 66.8, cuda_kernel_diff2_fine_pre_g 63.8 |
