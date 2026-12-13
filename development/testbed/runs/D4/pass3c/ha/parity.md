native repeats: 2; schedules: 2222223333344555; trunk 2222223333344555

## cont
schedule 2222223333344555 (16 updates); strict gate vs trunk: PASS (d0.143 +0.0053, d0.5 +0.0097, dmeanFSC -0.0011); 0.10 A gate PASS
per-update/final values checked: 93; |arm-trunk| > native spread: 16; (info: outside native+trunk [min,max]: 40); VERDICT FAIL
  - u7 acc_angles_deg 3.087: |arm-trunk| 0.005 > native spread 0
  - u9 d_angles_deg 8.17608: |arm-trunk| 0.0281 > native spread 0.0234
  - u10 fsc0143_A 5.08856: |arm-trunk| 0.00437 > native spread 0.00273
  - u11 d_angles_deg 7.35634: |arm-trunk| 0.0242 > native spread 0.0231
  - u12 offset_step_A 1.63095: |arm-trunk| 0.00982 > native spread 0.00589
  - u12 fsc0143_A 5.26903: |arm-trunk| 0.0168 > native spread 0.0109
  - u12 fsc05_A 7.02748: |arm-trunk| 0.0247 > native spread 0.0241
  - u12 mean_fsc_60_120 0.467793: |arm-trunk| 0.00498 > native spread 0.0033
  - u13 offset_step_A 1.63095: |arm-trunk| 0.00982 > native spread 0.00589
  - u13 fsc05_A 7.05181: |arm-trunk| 0.0155 > native spread 0.0135
  - u14 offset_step_A 1.52877: |arm-trunk| 0.00393 > native spread 0.00196
  - u14 mean_fsc_60_120 0.439366: |arm-trunk| 0.00159 > native spread 0.000965
  - u15 offset_step_A 1.52877: |arm-trunk| 0.00393 > native spread 0.00196
  - u15 mean_fsc_60_120 0.419387: |arm-trunk| 0.00297 > native spread 0.00166
  - u16 offset_step_A 1.52877: |arm-trunk| 0.00393 > native spread 0.00196
  - u16 fsc0143_A 5.26123: |arm-trunk| 0.0133 > native spread 0.00444
| update | metric | arm | trunk | native+trunk min | native+trunk max | in [min,max] | abs(arm-trunk) <= spread |
|---|---|---|---|---|---|---|---|
| 4 | log_resolution_A | 9.064 | 9.064 | 9.064 | 9.064 | y | y |
| 4 | offset_step_A | 2.62 | 2.62 | 2.62 | 2.62 | y | y |
| 4 | d_angles_deg | 17.68 | 17.68 | 17.68 | 17.68 | y | y |
| 4 | acc_angles_deg | 4.455 | 4.455 | 4.455 | 4.455 | y | y |
| 4 | fsc05_A | 7.634 | 7.634 | 7.634 | 7.635 | n | y |
| 4 | mean_fsc_60_120 | 0.7707 | 0.7707 | 0.7707 | 0.7708 | n | y |
| 5 | log_resolution_A | 8.825 | 8.825 | 8.825 | 8.825 | y | y |
| 5 | offset_step_A | 2.62 | 2.62 | 2.62 | 2.62 | y | y |
| 5 | d_angles_deg | 13.78 | 13.78 | 13.77 | 13.78 | n | y |
| 5 | acc_angles_deg | 3.94 | 3.94 | 3.94 | 3.94 | y | y |
| 5 | fsc0143_A | 4.974 | 4.974 | 4.973 | 4.974 | n | y |
| 5 | fsc05_A | 8.121 | 8.121 | 8.118 | 8.123 | y | y |
| 5 | mean_fsc_60_120 | 0.6373 | 0.6375 | 0.638 | 0.6394 | n | y |
| 6 | log_resolution_A | 8.825 | 8.825 | 8.825 | 8.825 | y | y |
| 6 | offset_step_A | 2.62 | 2.62 | 2.62 | 2.62 | y | y |
| 6 | d_angles_deg | 16.58 | 16.57 | 16.58 | 16.58 | y | y |
| 6 | acc_angles_deg | 3.885 | 3.88 | 3.885 | 3.885 | y | y |
| 6 | fsc0143_A | 4.943 | 4.943 | 4.944 | 4.944 | n | y |
| 6 | fsc05_A | 8.183 | 8.182 | 8.185 | 8.186 | y | y |
| 6 | mean_fsc_60_120 | 0.6483 | 0.6478 | 0.6461 | 0.647 | n | y |
| 7 | log_resolution_A | 8.384 | 8.384 | 8.384 | 8.384 | y | y |
| 7 | offset_step_A | 2.366 | 2.366 | 2.37 | 2.37 | y | y |
| 7 | d_angles_deg | 15.3 | 15.31 | 15.31 | 15.32 | n | y |
| 7 | acc_angles_deg | 3.087 | 3.082 | 3.082 | 3.082 | n | **n** |
| 7 | fsc0143_A | 4.92 | 4.917 | 4.928 | 4.932 | y | y |
| 7 | fsc05_A | 7.401 | 7.401 | 7.398 | 7.401 | y | y |
| 7 | mean_fsc_60_120 | 0.6046 | 0.6061 | 0.6021 | 0.6027 | y | y |
| 8 | log_resolution_A | 8.18 | 8.18 | 8.18 | 8.18 | y | y |
| 8 | offset_step_A | 2.366 | 2.366 | 2.37 | 2.37 | y | y |
| 8 | d_angles_deg | 10.32 | 10.34 | 10.31 | 10.33 | y | y |
| 8 | acc_angles_deg | 2.695 | 2.695 | 2.695 | 2.695 | y | y |
| 8 | fsc0143_A | 4.757 | 4.743 | 4.738 | 4.753 | n | y |
| 8 | fsc05_A | 7.127 | 7.128 | 7.121 | 7.123 | y | y |
| 8 | mean_fsc_60_120 | 0.5758 | 0.5778 | 0.578 | 0.5798 | n | y |
| 9 | log_resolution_A | 8.18 | 8.18 | 8.18 | 8.18 | y | y |
| 9 | offset_step_A | 2.366 | 2.366 | 2.37 | 2.37 | y | y |
| 9 | d_angles_deg | 8.176 | 8.204 | 8.181 | 8.191 | n | **n** |
| 9 | acc_angles_deg | 2.576 | 2.574 | 2.572 | 2.574 | n | y |
| 9 | fsc0143_A | 5.253 | 5.254 | 5.256 | 5.259 | n | y |
| 9 | fsc05_A | 7.108 | 7.104 | 7.096 | 7.104 | n | y |
| 9 | mean_fsc_60_120 | 0.5234 | 0.5203 | 0.5212 | 0.5236 | y | y |
| 10 | log_resolution_A | 8.18 | 8.18 | 8.18 | 8.18 | y | y |
| 10 | offset_step_A | 2.366 | 2.366 | 2.37 | 2.37 | y | y |
| 10 | d_angles_deg | 7.332 | 7.382 | 7.285 | 7.33 | y | y |
| 10 | acc_angles_deg | 2.513 | 2.518 | 2.525 | 2.528 | n | y |
| 10 | fsc0143_A | 5.089 | 5.093 | 5.09 | 5.093 | n | **n** |
| 10 | fsc05_A | 7.1 | 7.104 | 7.099 | 7.101 | y | y |
| 10 | mean_fsc_60_120 | 0.5357 | 0.5345 | 0.5365 | 0.5381 | y | y |
| 11 | log_resolution_A | 8.18 | 8.18 | 8.18 | 8.18 | y | y |
| 11 | offset_step_A | 2.366 | 2.366 | 2.37 | 2.37 | y | y |
| 11 | d_angles_deg | 7.356 | 7.381 | 7.368 | 7.391 | n | **n** |
| 11 | acc_angles_deg | 2.537 | 2.523 | 2.514 | 2.53 | n | y |
| 11 | fsc0143_A | 5.245 | 5.247 | 5.243 | 5.246 | y | y |
| 11 | fsc05_A | 7.362 | 7.372 | 7.331 | 7.356 | y | y |
| 11 | mean_fsc_60_120 | 0.5237 | 0.5276 | 0.5342 | 0.5365 | n | y |
| 12 | log_resolution_A | 7.799 | 7.799 | 7.799 | 7.799 | y | y |
| 12 | offset_step_A | 1.631 | 1.621 | 1.625 | 1.627 | n | **n** |
| 12 | d_angles_deg | 1.934 | 1.935 | 1.933 | 1.936 | y | y |
| 12 | acc_angles_deg | 2.253 | 2.25 | 2.252 | 2.255 | y | y |
| 12 | fsc0143_A | 5.269 | 5.252 | 5.262 | 5.263 | n | **n** |
| 12 | fsc05_A | 7.027 | 7.052 | 7.028 | 7.032 | n | **n** |
| 12 | mean_fsc_60_120 | 0.4678 | 0.4728 | 0.4695 | 0.4705 | n | **n** |
| 13 | log_resolution_A | 7.985 | 7.985 | 7.985 | 7.985 | y | y |
| 13 | offset_step_A | 1.631 | 1.621 | 1.625 | 1.627 | n | **n** |
| 13 | d_angles_deg | 1.205 | 1.203 | 1.205 | 1.206 | y | y |
| 13 | acc_angles_deg | 2.157 | 2.154 | 2.156 | 2.161 | y | y |
| 13 | fsc0143_A | 5.26 | 5.259 | 5.251 | 5.252 | n | y |
| 13 | fsc05_A | 7.052 | 7.067 | 7.054 | 7.057 | n | **n** |
| 13 | mean_fsc_60_120 | 0.4484 | 0.4478 | 0.4495 | 0.4527 | y | y |
| 14 | log_resolution_A | 7.799 | 7.799 | 7.799 | 7.799 | y | y |
| 14 | offset_step_A | 1.529 | 1.525 | 1.523 | 1.523 | n | **n** |
| 14 | d_angles_deg | 0.8836 | 0.8824 | 0.8802 | 0.8803 | n | y |
| 14 | acc_angles_deg | 2.051 | 2.05 | 2.05 | 2.055 | y | y |
| 14 | fsc0143_A | 5.249 | 5.111 | 4.873 | 4.885 | n | y |
| 14 | fsc05_A | 7.142 | 7.152 | 7.116 | 7.139 | y | y |
| 14 | mean_fsc_60_120 | 0.4394 | 0.441 | 0.4402 | 0.4412 | n | **n** |
| 15 | log_resolution_A | 7.985 | 7.985 | 7.985 | 7.985 | y | y |
| 15 | offset_step_A | 1.529 | 1.525 | 1.523 | 1.523 | n | **n** |
| 15 | d_angles_deg | 0.6445 | 0.644 | 0.6419 | 0.6437 | n | y |
| 15 | acc_angles_deg | 2.019 | 2.023 | 2.016 | 2.025 | y | y |
| 15 | fsc0143_A | 5.256 | 5.245 | 5.09 | 5.241 | n | y |
| 15 | fsc05_A | 7.272 | 7.253 | 7.196 | 7.242 | n | y |
| 15 | mean_fsc_60_120 | 0.4194 | 0.4164 | 0.418 | 0.4181 | n | **n** |
| 16 | log_resolution_A | 7.985 | 7.985 | 7.985 | 7.985 | y | y |
| 16 | offset_step_A | 1.529 | 1.525 | 1.523 | 1.523 | n | **n** |
| 16 | d_angles_deg | 0.5949 | 0.5951 | 0.5918 | 0.5924 | y | y |
| 16 | acc_angles_deg | 1.984 | 1.983 | 1.977 | 1.986 | y | y |
| 16 | fsc0143_A | 5.261 | 5.248 | 5.245 | 5.25 | n | **n** |
| 16 | fsc05_A | 7.311 | 7.298 | 7.243 | 7.295 | n | y |
| 16 | mean_fsc_60_120 | 0.4345 | 0.4339 | 0.4306 | 0.4326 | n | y |
| final | masked_0143 | 4.773 | 4.767 | 4.752 | 4.773 | y | y |
| final | masked_05 | 6.255 | 6.246 | 6.246 | 6.285 | y | y |
| final | mean_fsc_60_120 | 0.06198 | 0.06305 | 0.05883 | 0.06305 | y | y |
