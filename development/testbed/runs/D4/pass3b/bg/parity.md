native repeats: 6; schedules: 22222222334455566777; trunk 22222222334455566777

## /opt/relion-opt-tools/testbed/runs/D4/pass3b/bg/cont-native-1
schedule 22222222334455566777 (20 updates); strict gate vs trunk: PASS (d0.143 -0.0013, d0.5 -0.0000, dmeanFSC -0.0004); 0.10 A gate PASS
per-update/final values checked: 122; |arm-trunk| > native spread: 30; (info: outside native+trunk [min,max]: 47); VERDICT FAIL
  - u4 d_angles_deg 6.2418: |arm-trunk| 0.00226 > native spread 0
  - u4 fsc0143_A 5.0335: |arm-trunk| 0.000526 > native spread 0.000178
  - u4 fsc05_A 7.69957: |arm-trunk| 0.00108 > native spread 0.000254
  - u4 mean_fsc_60_120 0.389076: |arm-trunk| 0.00024 > native spread 9.68e-05
  - u5 d_angles_deg 5.17219: |arm-trunk| 0.00078 > native spread 0.00058
  - u5 fsc0143_A 5.04545: |arm-trunk| 0.0065 > native spread 0.00242
  - u5 fsc05_A 7.60885: |arm-trunk| 0.00168 > native spread 0.000266
  - u5 mean_fsc_60_120 0.337753: |arm-trunk| 0.000341 > native spread 0.000112
  - u6 d_angles_deg 5.2065: |arm-trunk| 0.00612 > native spread 0.00082
  - u6 acc_angles_deg 1.636: |arm-trunk| 0.002 > native spread 0
  - u6 mean_fsc_60_120 0.325829: |arm-trunk| 0.00197 > native spread 0.000113
  - u7 d_angles_deg 5.13971: |arm-trunk| 0.00263 > native spread 0.00181
  - u7 fsc0143_A 5.01141: |arm-trunk| 0.000707 > native spread 0.000476
  - u7 fsc05_A 7.6193: |arm-trunk| 0.0013 > native spread 0.000165
  - u7 mean_fsc_60_120 0.337143: |arm-trunk| 0.00104 > native spread 2.8e-05
  - u8 fsc0143_A 5.01205: |arm-trunk| 0.0184 > native spread 0.00431
  - u8 fsc05_A 7.55993: |arm-trunk| 0.00306 > native spread 0.000197
  - u8 mean_fsc_60_120 0.336755: |arm-trunk| 7.36e-05 > native spread 1.98e-05
  - u9 d_angles_deg 3.95648: |arm-trunk| 0.00428 > native spread 0.00307
  - u9 fsc0143_A 4.53908: |arm-trunk| 0.000537 > native spread 0.000495
  - u9 fsc05_A 4.72671: |arm-trunk| 0.000199 > native spread 7.84e-05
  - u9 mean_fsc_60_120 -0.321275: |arm-trunk| 0.00366 > native spread 0.000786
  - u10 d_angles_deg 2.22689: |arm-trunk| 0.00365 > native spread 0.0013
  - u10 mean_fsc_60_120 -0.242743: |arm-trunk| 0.00437 > native spread 0.00125
  - u12 d_angles_deg 1.13089: |arm-trunk| 0.00343 > native spread 0.00113
  - u12 mean_fsc_60_120 0.126135: |arm-trunk| 0.00453 > native spread 0.00293
  - u15 fsc05_A 3.61793: |arm-trunk| 0.00849 > native spread 0.00394
  - u18 mean_fsc_60_120 0.357312: |arm-trunk| 0.00195 > native spread 0.00123
  - u19 fsc0143_A 3.20008: |arm-trunk| 0.00218 > native spread 0.00209
  - u20 fsc0143_A 3.20387: |arm-trunk| 0.00121 > native spread 0.000975
| update | metric | arm | trunk | native+trunk min | native+trunk max | in [min,max] | abs(arm-trunk) <= spread |
|---|---|---|---|---|---|---|---|
| 4 | log_resolution_A | 9.099 | 9.099 | 9.099 | 9.099 | y | y |
| 4 | offset_step_A | 2.488 | 2.488 | 2.488 | 2.488 | y | y |
| 4 | d_angles_deg | 6.242 | 6.244 | 6.244 | 6.244 | n | **n** |
| 4 | acc_angles_deg | 1.7 | 1.7 | 1.7 | 1.7 | y | y |
| 4 | fsc0143_A | 5.034 | 5.034 | 5.034 | 5.034 | n | **n** |
| 4 | fsc05_A | 7.7 | 7.698 | 7.698 | 7.699 | n | **n** |
| 4 | mean_fsc_60_120 | 0.3891 | 0.3888 | 0.3888 | 0.3889 | n | **n** |
| 5 | log_resolution_A | 9.367 | 9.367 | 9.367 | 9.367 | y | y |
| 5 | offset_step_A | 2.488 | 2.488 | 2.488 | 2.488 | y | y |
| 5 | d_angles_deg | 5.172 | 5.171 | 5.171 | 5.171 | n | **n** |
| 5 | acc_angles_deg | 1.684 | 1.684 | 1.684 | 1.684 | y | y |
| 5 | fsc0143_A | 5.045 | 5.052 | 5.05 | 5.052 | n | **n** |
| 5 | fsc05_A | 7.609 | 7.607 | 7.607 | 7.607 | n | **n** |
| 5 | mean_fsc_60_120 | 0.3378 | 0.3381 | 0.338 | 0.3381 | n | **n** |
| 6 | log_resolution_A | 9.099 | 9.099 | 9.099 | 9.099 | y | y |
| 6 | offset_step_A | 2.488 | 2.488 | 2.488 | 2.488 | y | y |
| 6 | d_angles_deg | 5.207 | 5.213 | 5.212 | 5.213 | n | **n** |
| 6 | acc_angles_deg | 1.636 | 1.638 | 1.638 | 1.638 | n | **n** |
| 6 | fsc0143_A | 5.026 | 5.026 | 5.026 | 5.026 | n | y |
| 6 | fsc05_A | 7.556 | 7.556 | 7.556 | 7.557 | n | y |
| 6 | mean_fsc_60_120 | 0.3258 | 0.3239 | 0.3239 | 0.324 | n | **n** |
| 7 | log_resolution_A | 8.846 | 8.846 | 8.846 | 8.846 | y | y |
| 7 | offset_step_A | 2.488 | 2.488 | 2.488 | 2.488 | y | y |
| 7 | d_angles_deg | 5.14 | 5.142 | 5.142 | 5.144 | n | **n** |
| 7 | acc_angles_deg | 1.63 | 1.63 | 1.63 | 1.63 | y | y |
| 7 | fsc0143_A | 5.011 | 5.011 | 5.01 | 5.011 | n | **n** |
| 7 | fsc05_A | 7.619 | 7.618 | 7.618 | 7.618 | n | **n** |
| 7 | mean_fsc_60_120 | 0.3371 | 0.3361 | 0.3361 | 0.3361 | n | **n** |
| 8 | log_resolution_A | 9.099 | 9.099 | 9.099 | 9.099 | y | y |
| 8 | offset_step_A | 2.488 | 2.488 | 2.488 | 2.488 | y | y |
| 8 | d_angles_deg | 5.212 | 5.211 | 5.211 | 5.212 | y | y |
| 8 | acc_angles_deg | 1.662 | 1.662 | 1.662 | 1.662 | y | y |
| 8 | fsc0143_A | 5.012 | 4.994 | 4.994 | 4.998 | n | **n** |
| 8 | fsc05_A | 7.56 | 7.557 | 7.557 | 7.557 | n | **n** |
| 8 | mean_fsc_60_120 | 0.3368 | 0.3368 | 0.3368 | 0.3368 | n | **n** |
| 9 | log_resolution_A | 7.582 | 7.582 | 7.582 | 7.582 | y | y |
| 9 | offset_step_A | 1.337 | 1.337 | 1.337 | 1.337 | y | y |
| 9 | d_angles_deg | 3.956 | 3.961 | 3.958 | 3.961 | n | **n** |
| 9 | acc_angles_deg | 1.039 | 1.039 | 1.039 | 1.039 | y | y |
| 9 | fsc0143_A | 4.539 | 4.539 | 4.538 | 4.539 | n | **n** |
| 9 | fsc05_A | 4.727 | 4.727 | 4.727 | 4.727 | n | **n** |
| 9 | mean_fsc_60_120 | -0.3213 | -0.3249 | -0.3249 | -0.3241 | n | **n** |
| 10 | log_resolution_A | 7.582 | 7.582 | 7.582 | 7.582 | y | y |
| 10 | offset_step_A | 1.337 | 1.337 | 1.337 | 1.337 | y | y |
| 10 | d_angles_deg | 2.227 | 2.231 | 2.231 | 2.232 | n | **n** |
| 10 | acc_angles_deg | 0.945 | 0.945 | 0.945 | 0.945 | y | y |
| 10 | fsc0143_A | 4.232 | 4.233 | 4.231 | 4.234 | y | y |
| 10 | fsc05_A | 4.311 | 4.311 | 4.311 | 4.312 | y | y |
| 10 | mean_fsc_60_120 | -0.2427 | -0.2471 | -0.2477 | -0.2465 | n | **n** |
| 11 | log_resolution_A | 6.635 | 6.635 | 6.635 | 6.635 | y | y |
| 11 | offset_step_A | 0.9166 | 0.9166 | 0.9166 | 0.9166 | y | y |
| 11 | d_angles_deg | 1.616 | 1.616 | 1.616 | 1.619 | n | y |
| 11 | acc_angles_deg | 0.728 | 0.728 | 0.728 | 0.729 | y | y |
| 11 | fsc0143_A | 3.591 | 3.593 | 3.593 | 3.596 | n | y |
| 11 | fsc05_A | 4.256 | 4.257 | 4.256 | 4.257 | y | y |
| 11 | mean_fsc_60_120 | 0.1481 | 0.1473 | 0.1448 | 0.1473 | n | y |
| 12 | log_resolution_A | 6.635 | 6.635 | 6.635 | 6.635 | y | y |
| 12 | offset_step_A | 0.9166 | 0.9166 | 0.9166 | 0.9166 | y | y |
| 12 | d_angles_deg | 1.131 | 1.127 | 1.127 | 1.128 | n | **n** |
| 12 | acc_angles_deg | 0.663 | 0.663 | 0.663 | 0.663 | y | y |
| 12 | fsc0143_A | 3.884 | 3.881 | 3.881 | 3.884 | y | y |
| 12 | fsc05_A | 3.977 | 3.976 | 3.976 | 3.978 | y | y |
| 12 | mean_fsc_60_120 | 0.1261 | 0.1307 | 0.1277 | 0.1306 | n | **n** |
| 13 | log_resolution_A | 4.825 | 4.825 | 4.825 | 4.825 | y | y |
| 13 | offset_step_A | 0.715 | 0.7112 | 0.7112 | 0.715 | y | y |
| 13 | d_angles_deg | 0.703 | 0.7041 | 0.7008 | 0.704 | y | y |
| 13 | acc_angles_deg | 0.576 | 0.576 | 0.576 | 0.576 | y | y |
| 13 | fsc0143_A | 3.571 | 3.569 | 3.568 | 3.572 | y | y |
| 13 | fsc05_A | 3.956 | 3.955 | 3.955 | 3.956 | y | y |
| 13 | mean_fsc_60_120 | 0.2539 | 0.2535 | 0.2522 | 0.2536 | n | y |
| 14 | log_resolution_A | 4.615 | 4.615 | 4.615 | 4.615 | y | y |
| 14 | offset_step_A | 0.715 | 0.7112 | 0.7112 | 0.715 | y | y |
| 14 | d_angles_deg | 0.5807 | 0.5805 | 0.5792 | 0.5822 | y | y |
| 14 | acc_angles_deg | 0.554 | 0.554 | 0.553 | 0.555 | y | y |
| 14 | fsc0143_A | 3.271 | 3.275 | 3.275 | 3.28 | n | y |
| 14 | fsc05_A | 3.629 | 3.625 | 3.625 | 3.63 | y | y |
| 14 | mean_fsc_60_120 | 0.3051 | 0.3045 | 0.3012 | 0.3049 | n | y |
| 15 | log_resolution_A | 4.615 | 4.615 | 4.615 | 4.825 | y | y |
| 15 | offset_step_A | 0.715 | 0.7112 | 0.7112 | 0.715 | y | y |
| 15 | d_angles_deg | 0.5546 | 0.5537 | 0.5506 | 0.5545 | n | y |
| 15 | acc_angles_deg | 0.551 | 0.55 | 0.549 | 0.55 | n | y |
| 15 | fsc0143_A | 3.22 | 3.221 | 3.221 | 3.236 | n | y |
| 15 | fsc05_A | 3.618 | 3.609 | 3.61 | 3.613 | n | **n** |
| 15 | mean_fsc_60_120 | 0.3233 | 0.3214 | 0.3153 | 0.3213 | n | y |
| 16 | log_resolution_A | 4.615 | 4.615 | 4.615 | 4.615 | y | y |
| 16 | offset_step_A | 0.56 | 0.56 | 0.56 | 0.56 | y | y |
| 16 | d_angles_deg | 0.3338 | 0.3354 | 0.3341 | 0.3366 | n | y |
| 16 | acc_angles_deg | 0.524 | 0.522 | 0.52 | 0.523 | n | y |
| 16 | fsc0143_A | 3.206 | 3.204 | 3.205 | 3.268 | y | y |
| 16 | fsc05_A | 3.538 | 3.537 | 3.535 | 3.538 | y | y |
| 16 | mean_fsc_60_120 | 0.3455 | 0.3464 | 0.3332 | 0.346 | y | y |
| 17 | log_resolution_A | 4.615 | 4.615 | 4.615 | 4.615 | y | y |
| 17 | offset_step_A | 0.56 | 0.56 | 0.56 | 0.56 | y | y |
| 17 | d_angles_deg | 0.2435 | 0.2428 | 0.2426 | 0.2457 | y | y |
| 17 | acc_angles_deg | 0.517 | 0.517 | 0.517 | 0.517 | y | y |
| 17 | fsc0143_A | 3.207 | 3.203 | 3.203 | 3.213 | y | y |
| 17 | fsc05_A | 3.531 | 3.532 | 3.528 | 3.531 | y | y |
| 17 | mean_fsc_60_120 | 0.3502 | 0.3498 | 0.3478 | 0.3504 | y | y |
| 18 | log_resolution_A | 4.615 | 4.615 | 4.615 | 4.615 | y | y |
| 18 | offset_step_A | 0.56 | 0.56 | 0.56 | 0.56 | y | y |
| 18 | d_angles_deg | 0.1654 | 0.1655 | 0.1646 | 0.166 | y | y |
| 18 | acc_angles_deg | 0.508 | 0.507 | 0.507 | 0.508 | y | y |
| 18 | fsc0143_A | 3.205 | 3.205 | 3.205 | 3.21 | y | y |
| 18 | fsc05_A | 3.52 | 3.521 | 3.518 | 3.52 | y | y |
| 18 | mean_fsc_60_120 | 0.3573 | 0.3554 | 0.3552 | 0.3564 | n | **n** |
| 19 | log_resolution_A | 4.615 | 4.615 | 4.615 | 4.615 | y | y |
| 19 | offset_step_A | 0.56 | 0.56 | 0.56 | 0.56 | y | y |
| 19 | d_angles_deg | 0.1353 | 0.1363 | 0.1355 | 0.1369 | n | y |
| 19 | acc_angles_deg | 0.505 | 0.505 | 0.505 | 0.506 | y | y |
| 19 | fsc0143_A | 3.2 | 3.202 | 3.201 | 3.203 | n | **n** |
| 19 | fsc05_A | 3.516 | 3.516 | 3.515 | 3.516 | y | y |
| 19 | mean_fsc_60_120 | 0.3592 | 0.3577 | 0.3575 | 0.3594 | y | y |
| 20 | log_resolution_A | 4.615 | 4.615 | 4.615 | 4.615 | y | y |
| 20 | offset_step_A | 0.56 | 0.56 | 0.56 | 0.56 | y | y |
| 20 | d_angles_deg | 0.1393 | 0.1393 | 0.1391 | 0.1397 | y | y |
| 20 | acc_angles_deg | 0.505 | 0.504 | 0.504 | 0.505 | y | y |
| 20 | fsc0143_A | 3.204 | 3.205 | 3.204 | 3.205 | n | **n** |
| 20 | fsc05_A | 3.518 | 3.517 | 3.516 | 3.517 | n | y |
| 20 | mean_fsc_60_120 | 0.3577 | 0.3569 | 0.3568 | 0.3581 | y | y |
| final | masked_0143 | 3.009 | 3.01 | 3.008 | 3.01 | y | y |
| final | masked_05 | 3.494 | 3.494 | 3.493 | 3.495 | y | y |
| final | mean_fsc_60_120 | 0.4968 | 0.4973 | 0.497 | 0.4976 | n | y |

## /opt/relion-opt-tools/testbed/runs/D4/pass3b/bg/cont-native-2
schedule 22222222334455566777 (20 updates); strict gate vs trunk: PASS (d0.143 +0.0002, d0.5 +0.0000, dmeanFSC -0.0005); 0.10 A gate PASS
per-update/final values checked: 122; |arm-trunk| > native spread: 30; (info: outside native+trunk [min,max]: 47); VERDICT FAIL
  - u4 d_angles_deg 6.2418: |arm-trunk| 0.00226 > native spread 0
  - u4 fsc0143_A 5.03351: |arm-trunk| 0.000524 > native spread 0.000178
  - u4 fsc05_A 7.69957: |arm-trunk| 0.00108 > native spread 0.000254
  - u4 mean_fsc_60_120 0.389077: |arm-trunk| 0.00024 > native spread 9.68e-05
  - u5 d_angles_deg 5.17219: |arm-trunk| 0.00078 > native spread 0.00058
  - u5 fsc0143_A 5.04545: |arm-trunk| 0.0065 > native spread 0.00242
  - u5 fsc05_A 7.60885: |arm-trunk| 0.00169 > native spread 0.000266
  - u5 mean_fsc_60_120 0.337752: |arm-trunk| 0.000341 > native spread 0.000112
  - u6 d_angles_deg 5.2065: |arm-trunk| 0.00612 > native spread 0.00082
  - u6 acc_angles_deg 1.636: |arm-trunk| 0.002 > native spread 0
  - u6 mean_fsc_60_120 0.325829: |arm-trunk| 0.00196 > native spread 0.000113
  - u7 d_angles_deg 5.13971: |arm-trunk| 0.00263 > native spread 0.00181
  - u7 fsc0143_A 5.01141: |arm-trunk| 0.000707 > native spread 0.000476
  - u7 fsc05_A 7.6193: |arm-trunk| 0.0013 > native spread 0.000165
  - u7 mean_fsc_60_120 0.337142: |arm-trunk| 0.00104 > native spread 2.8e-05
  - u8 fsc0143_A 5.01205: |arm-trunk| 0.0184 > native spread 0.00431
  - u8 fsc05_A 7.55993: |arm-trunk| 0.00305 > native spread 0.000197
  - u8 mean_fsc_60_120 0.336755: |arm-trunk| 7.33e-05 > native spread 1.98e-05
  - u9 d_angles_deg 3.95648: |arm-trunk| 0.00428 > native spread 0.00307
  - u9 fsc0143_A 4.53908: |arm-trunk| 0.00054 > native spread 0.000495
  - u9 fsc05_A 4.72671: |arm-trunk| 0.000197 > native spread 7.84e-05
  - u9 mean_fsc_60_120 -0.321276: |arm-trunk| 0.00366 > native spread 0.000786
  - u10 d_angles_deg 2.22689: |arm-trunk| 0.00365 > native spread 0.0013
  - u10 mean_fsc_60_120 -0.242744: |arm-trunk| 0.00437 > native spread 0.00125
  - u12 d_angles_deg 1.13089: |arm-trunk| 0.00343 > native spread 0.00113
  - u12 mean_fsc_60_120 0.126068: |arm-trunk| 0.0046 > native spread 0.00293
  - u15 fsc05_A 3.61803: |arm-trunk| 0.00859 > native spread 0.00394
  - u18 acc_angles_deg 0.509: |arm-trunk| 0.002 > native spread 0.001
  - u18 mean_fsc_60_120 0.357087: |arm-trunk| 0.00172 > native spread 0.00123
  - u20 fsc0143_A 3.20404: |arm-trunk| 0.00105 > native spread 0.000975
| update | metric | arm | trunk | native+trunk min | native+trunk max | in [min,max] | abs(arm-trunk) <= spread |
|---|---|---|---|---|---|---|---|
| 4 | log_resolution_A | 9.099 | 9.099 | 9.099 | 9.099 | y | y |
| 4 | offset_step_A | 2.488 | 2.488 | 2.488 | 2.488 | y | y |
| 4 | d_angles_deg | 6.242 | 6.244 | 6.244 | 6.244 | n | **n** |
| 4 | acc_angles_deg | 1.7 | 1.7 | 1.7 | 1.7 | y | y |
| 4 | fsc0143_A | 5.034 | 5.034 | 5.034 | 5.034 | n | **n** |
| 4 | fsc05_A | 7.7 | 7.698 | 7.698 | 7.699 | n | **n** |
| 4 | mean_fsc_60_120 | 0.3891 | 0.3888 | 0.3888 | 0.3889 | n | **n** |
| 5 | log_resolution_A | 9.367 | 9.367 | 9.367 | 9.367 | y | y |
| 5 | offset_step_A | 2.488 | 2.488 | 2.488 | 2.488 | y | y |
| 5 | d_angles_deg | 5.172 | 5.171 | 5.171 | 5.171 | n | **n** |
| 5 | acc_angles_deg | 1.684 | 1.684 | 1.684 | 1.684 | y | y |
| 5 | fsc0143_A | 5.045 | 5.052 | 5.05 | 5.052 | n | **n** |
| 5 | fsc05_A | 7.609 | 7.607 | 7.607 | 7.607 | n | **n** |
| 5 | mean_fsc_60_120 | 0.3378 | 0.3381 | 0.338 | 0.3381 | n | **n** |
| 6 | log_resolution_A | 9.099 | 9.099 | 9.099 | 9.099 | y | y |
| 6 | offset_step_A | 2.488 | 2.488 | 2.488 | 2.488 | y | y |
| 6 | d_angles_deg | 5.207 | 5.213 | 5.212 | 5.213 | n | **n** |
| 6 | acc_angles_deg | 1.636 | 1.638 | 1.638 | 1.638 | n | **n** |
| 6 | fsc0143_A | 5.026 | 5.026 | 5.026 | 5.026 | n | y |
| 6 | fsc05_A | 7.556 | 7.556 | 7.556 | 7.557 | n | y |
| 6 | mean_fsc_60_120 | 0.3258 | 0.3239 | 0.3239 | 0.324 | n | **n** |
| 7 | log_resolution_A | 8.846 | 8.846 | 8.846 | 8.846 | y | y |
| 7 | offset_step_A | 2.488 | 2.488 | 2.488 | 2.488 | y | y |
| 7 | d_angles_deg | 5.14 | 5.142 | 5.142 | 5.144 | n | **n** |
| 7 | acc_angles_deg | 1.63 | 1.63 | 1.63 | 1.63 | y | y |
| 7 | fsc0143_A | 5.011 | 5.011 | 5.01 | 5.011 | n | **n** |
| 7 | fsc05_A | 7.619 | 7.618 | 7.618 | 7.618 | n | **n** |
| 7 | mean_fsc_60_120 | 0.3371 | 0.3361 | 0.3361 | 0.3361 | n | **n** |
| 8 | log_resolution_A | 9.099 | 9.099 | 9.099 | 9.099 | y | y |
| 8 | offset_step_A | 2.488 | 2.488 | 2.488 | 2.488 | y | y |
| 8 | d_angles_deg | 5.212 | 5.211 | 5.211 | 5.212 | y | y |
| 8 | acc_angles_deg | 1.662 | 1.662 | 1.662 | 1.662 | y | y |
| 8 | fsc0143_A | 5.012 | 4.994 | 4.994 | 4.998 | n | **n** |
| 8 | fsc05_A | 7.56 | 7.557 | 7.557 | 7.557 | n | **n** |
| 8 | mean_fsc_60_120 | 0.3368 | 0.3368 | 0.3368 | 0.3368 | n | **n** |
| 9 | log_resolution_A | 7.582 | 7.582 | 7.582 | 7.582 | y | y |
| 9 | offset_step_A | 1.337 | 1.337 | 1.337 | 1.337 | y | y |
| 9 | d_angles_deg | 3.956 | 3.961 | 3.958 | 3.961 | n | **n** |
| 9 | acc_angles_deg | 1.039 | 1.039 | 1.039 | 1.039 | y | y |
| 9 | fsc0143_A | 4.539 | 4.539 | 4.538 | 4.539 | n | **n** |
| 9 | fsc05_A | 4.727 | 4.727 | 4.727 | 4.727 | n | **n** |
| 9 | mean_fsc_60_120 | -0.3213 | -0.3249 | -0.3249 | -0.3241 | n | **n** |
| 10 | log_resolution_A | 7.582 | 7.582 | 7.582 | 7.582 | y | y |
| 10 | offset_step_A | 1.337 | 1.337 | 1.337 | 1.337 | y | y |
| 10 | d_angles_deg | 2.227 | 2.231 | 2.231 | 2.232 | n | **n** |
| 10 | acc_angles_deg | 0.945 | 0.945 | 0.945 | 0.945 | y | y |
| 10 | fsc0143_A | 4.232 | 4.233 | 4.231 | 4.234 | y | y |
| 10 | fsc05_A | 4.311 | 4.311 | 4.311 | 4.312 | y | y |
| 10 | mean_fsc_60_120 | -0.2427 | -0.2471 | -0.2477 | -0.2465 | n | **n** |
| 11 | log_resolution_A | 6.635 | 6.635 | 6.635 | 6.635 | y | y |
| 11 | offset_step_A | 0.9166 | 0.9166 | 0.9166 | 0.9166 | y | y |
| 11 | d_angles_deg | 1.616 | 1.616 | 1.616 | 1.619 | n | y |
| 11 | acc_angles_deg | 0.728 | 0.728 | 0.728 | 0.729 | y | y |
| 11 | fsc0143_A | 3.591 | 3.593 | 3.593 | 3.596 | n | y |
| 11 | fsc05_A | 4.256 | 4.257 | 4.256 | 4.257 | y | y |
| 11 | mean_fsc_60_120 | 0.1481 | 0.1473 | 0.1448 | 0.1473 | n | y |
| 12 | log_resolution_A | 6.635 | 6.635 | 6.635 | 6.635 | y | y |
| 12 | offset_step_A | 0.9166 | 0.9166 | 0.9166 | 0.9166 | y | y |
| 12 | d_angles_deg | 1.131 | 1.127 | 1.127 | 1.128 | n | **n** |
| 12 | acc_angles_deg | 0.663 | 0.663 | 0.663 | 0.663 | y | y |
| 12 | fsc0143_A | 3.884 | 3.881 | 3.881 | 3.884 | y | y |
| 12 | fsc05_A | 3.977 | 3.976 | 3.976 | 3.978 | y | y |
| 12 | mean_fsc_60_120 | 0.1261 | 0.1307 | 0.1277 | 0.1306 | n | **n** |
| 13 | log_resolution_A | 4.825 | 4.825 | 4.825 | 4.825 | y | y |
| 13 | offset_step_A | 0.715 | 0.7112 | 0.7112 | 0.715 | y | y |
| 13 | d_angles_deg | 0.703 | 0.7041 | 0.7008 | 0.704 | y | y |
| 13 | acc_angles_deg | 0.576 | 0.576 | 0.576 | 0.576 | y | y |
| 13 | fsc0143_A | 3.571 | 3.569 | 3.568 | 3.572 | y | y |
| 13 | fsc05_A | 3.956 | 3.955 | 3.955 | 3.956 | y | y |
| 13 | mean_fsc_60_120 | 0.2537 | 0.2535 | 0.2522 | 0.2536 | n | y |
| 14 | log_resolution_A | 4.615 | 4.615 | 4.615 | 4.615 | y | y |
| 14 | offset_step_A | 0.715 | 0.7112 | 0.7112 | 0.715 | y | y |
| 14 | d_angles_deg | 0.5808 | 0.5805 | 0.5792 | 0.5822 | y | y |
| 14 | acc_angles_deg | 0.554 | 0.554 | 0.553 | 0.555 | y | y |
| 14 | fsc0143_A | 3.272 | 3.275 | 3.275 | 3.28 | n | y |
| 14 | fsc05_A | 3.629 | 3.625 | 3.625 | 3.63 | y | y |
| 14 | mean_fsc_60_120 | 0.3046 | 0.3045 | 0.3012 | 0.3049 | y | y |
| 15 | log_resolution_A | 4.615 | 4.615 | 4.615 | 4.825 | y | y |
| 15 | offset_step_A | 0.715 | 0.7112 | 0.7112 | 0.715 | y | y |
| 15 | d_angles_deg | 0.554 | 0.5537 | 0.5506 | 0.5545 | y | y |
| 15 | acc_angles_deg | 0.55 | 0.55 | 0.549 | 0.55 | y | y |
| 15 | fsc0143_A | 3.224 | 3.221 | 3.221 | 3.236 | y | y |
| 15 | fsc05_A | 3.618 | 3.609 | 3.61 | 3.613 | n | **n** |
| 15 | mean_fsc_60_120 | 0.3223 | 0.3214 | 0.3153 | 0.3213 | n | y |
| 16 | log_resolution_A | 4.615 | 4.615 | 4.615 | 4.615 | y | y |
| 16 | offset_step_A | 0.56 | 0.56 | 0.56 | 0.56 | y | y |
| 16 | d_angles_deg | 0.3338 | 0.3354 | 0.3341 | 0.3366 | n | y |
| 16 | acc_angles_deg | 0.524 | 0.522 | 0.52 | 0.523 | n | y |
| 16 | fsc0143_A | 3.206 | 3.204 | 3.205 | 3.268 | y | y |
| 16 | fsc05_A | 3.538 | 3.537 | 3.535 | 3.538 | y | y |
| 16 | mean_fsc_60_120 | 0.346 | 0.3464 | 0.3332 | 0.346 | y | y |
| 17 | log_resolution_A | 4.615 | 4.615 | 4.615 | 4.615 | y | y |
| 17 | offset_step_A | 0.56 | 0.56 | 0.56 | 0.56 | y | y |
| 17 | d_angles_deg | 0.2444 | 0.2428 | 0.2426 | 0.2457 | y | y |
| 17 | acc_angles_deg | 0.517 | 0.517 | 0.517 | 0.517 | y | y |
| 17 | fsc0143_A | 3.207 | 3.203 | 3.203 | 3.213 | y | y |
| 17 | fsc05_A | 3.532 | 3.532 | 3.528 | 3.531 | n | y |
| 17 | mean_fsc_60_120 | 0.3499 | 0.3498 | 0.3478 | 0.3504 | y | y |
| 18 | log_resolution_A | 4.615 | 4.615 | 4.615 | 4.615 | y | y |
| 18 | offset_step_A | 0.56 | 0.56 | 0.56 | 0.56 | y | y |
| 18 | d_angles_deg | 0.1652 | 0.1655 | 0.1646 | 0.166 | y | y |
| 18 | acc_angles_deg | 0.509 | 0.507 | 0.507 | 0.508 | n | **n** |
| 18 | fsc0143_A | 3.205 | 3.205 | 3.205 | 3.21 | n | y |
| 18 | fsc05_A | 3.521 | 3.521 | 3.518 | 3.52 | y | y |
| 18 | mean_fsc_60_120 | 0.3571 | 0.3554 | 0.3552 | 0.3564 | n | **n** |
| 19 | log_resolution_A | 4.615 | 4.615 | 4.615 | 4.615 | y | y |
| 19 | offset_step_A | 0.56 | 0.56 | 0.56 | 0.56 | y | y |
| 19 | d_angles_deg | 0.1358 | 0.1363 | 0.1355 | 0.1369 | y | y |
| 19 | acc_angles_deg | 0.505 | 0.505 | 0.505 | 0.506 | y | y |
| 19 | fsc0143_A | 3.201 | 3.202 | 3.201 | 3.203 | n | y |
| 19 | fsc05_A | 3.517 | 3.516 | 3.515 | 3.516 | n | y |
| 19 | mean_fsc_60_120 | 0.3585 | 0.3577 | 0.3575 | 0.3594 | y | y |
| 20 | log_resolution_A | 4.615 | 4.615 | 4.615 | 4.615 | y | y |
| 20 | offset_step_A | 0.56 | 0.56 | 0.56 | 0.56 | y | y |
| 20 | d_angles_deg | 0.1389 | 0.1393 | 0.1391 | 0.1397 | n | y |
| 20 | acc_angles_deg | 0.505 | 0.504 | 0.504 | 0.505 | y | y |
| 20 | fsc0143_A | 3.204 | 3.205 | 3.204 | 3.205 | n | **n** |
| 20 | fsc05_A | 3.518 | 3.517 | 3.516 | 3.517 | n | y |
| 20 | mean_fsc_60_120 | 0.3572 | 0.3569 | 0.3568 | 0.3581 | y | y |
| final | masked_0143 | 3.01 | 3.01 | 3.008 | 3.01 | y | y |
| final | masked_05 | 3.494 | 3.494 | 3.493 | 3.495 | y | y |
| final | mean_fsc_60_120 | 0.4968 | 0.4973 | 0.497 | 0.4976 | n | y |

## /opt/relion-opt-tools/testbed/runs/D4/pass3/bg/cont-native-1
schedule 22222233445566777 (17 updates); strict gate vs trunk: FAIL (d0.143 -0.0006, d0.5 -0.0101, dmeanFSC +0.0055); 0.10 A gate PASS
per-update/final values checked: 101; |arm-trunk| > native spread: 88; (info: outside native+trunk [min,max]: 90); VERDICT FAIL
  - schedule 22222233445566777 != trunk 22222222334455566777
  - u4 log_resolution_A 9.36659: |arm-trunk| 0.268 > native spread 0
  - u4 d_angles_deg 4.67789: |arm-trunk| 1.57 > native spread 0
  - u4 acc_angles_deg 1.708: |arm-trunk| 0.008 > native spread 0
  - u4 fsc0143_A 4.82591: |arm-trunk| 0.208 > native spread 0.000178
  - u4 fsc05_A 7.62754: |arm-trunk| 0.071 > native spread 0.000254
  - u4 mean_fsc_60_120 0.407024: |arm-trunk| 0.0182 > native spread 9.68e-05
  - u5 current_image_size 132 not in native+trunk values [134]
  - u5 log_resolution_A 9.09897: |arm-trunk| 0.268 > native spread 0
  - u5 d_angles_deg 5.12259: |arm-trunk| 0.0488 > native spread 0.00058
  - u5 acc_angles_deg 1.634: |arm-trunk| 0.05 > native spread 0
  - u5 fsc0143_A 4.69549: |arm-trunk| 0.356 > native spread 0.00242
  - u5 fsc05_A 7.60519: |arm-trunk| 0.00198 > native spread 0.000266
  - u5 mean_fsc_60_120 0.353315: |arm-trunk| 0.0152 > native spread 0.000112
  - u6 current_image_size 134 not in native+trunk values [132]
  - u6 d_angles_deg 5.35138: |arm-trunk| 0.139 > native spread 0.00082
  - u6 acc_angles_deg 1.653: |arm-trunk| 0.015 > native spread 0
  - u6 fsc0143_A 5.00507: |arm-trunk| 0.0207 > native spread 0.000116
  - u6 fsc05_A 7.59504: |arm-trunk| 0.0388 > native spread 0.000254
  - u6 mean_fsc_60_120 0.330144: |arm-trunk| 0.00628 > native spread 0.000113
  - u7 healpix_order 3 != trunk 2
  - u7 log_resolution_A 7.58248: |arm-trunk| 1.26 > native spread 0
  - u7 offset_step_A 1.33849: |arm-trunk| 1.15 > native spread 0
  - u7 d_angles_deg 4.11839: |arm-trunk| 1.02 > native spread 0.00181
  - u7 acc_angles_deg 1.026: |arm-trunk| 0.604 > native spread 0
  - u7 fsc0143_A 4.57097: |arm-trunk| 0.44 > native spread 0.000476
  - u7 fsc05_A 4.7316: |arm-trunk| 2.89 > native spread 0.000165
  - u7 mean_fsc_60_120 -0.324046: |arm-trunk| 0.66 > native spread 2.8e-05
  - u8 healpix_order 3 != trunk 2
  - u8 current_image_size 148 not in native+trunk values [136]
  - u8 log_resolution_A 7.58248: |arm-trunk| 1.52 > native spread 0
  - u8 offset_step_A 1.33849: |arm-trunk| 1.15 > native spread 0
  - u8 d_angles_deg 2.48509: |arm-trunk| 2.73 > native spread 0.00122
  - u8 acc_angles_deg 0.943: |arm-trunk| 0.719 > native spread 0
  - u8 fsc0143_A 4.20277: |arm-trunk| 0.791 > native spread 0.00431
  - u8 fsc05_A 4.30334: |arm-trunk| 3.25 > native spread 0.000197
  - u8 mean_fsc_60_120 -0.228428: |arm-trunk| 0.565 > native spread 1.98e-05
  - u9 healpix_order 4 != trunk 3
  - u9 current_image_size 148 not in native+trunk values [134]
  - u9 log_resolution_A 6.63467: |arm-trunk| 0.948 > native spread 0
| update | metric | arm | trunk | native+trunk min | native+trunk max | in [min,max] | abs(arm-trunk) <= spread |
|---|---|---|---|---|---|---|---|
| 4 | log_resolution_A | 9.367 | 9.099 | 9.099 | 9.099 | n | **n** |
| 4 | offset_step_A | 2.488 | 2.488 | 2.488 | 2.488 | y | y |
| 4 | d_angles_deg | 4.678 | 6.244 | 6.244 | 6.244 | n | **n** |
| 4 | acc_angles_deg | 1.708 | 1.7 | 1.7 | 1.7 | n | **n** |
| 4 | fsc0143_A | 4.826 | 5.034 | 5.034 | 5.034 | n | **n** |
| 4 | fsc05_A | 7.628 | 7.698 | 7.698 | 7.699 | n | **n** |
| 4 | mean_fsc_60_120 | 0.407 | 0.3888 | 0.3888 | 0.3889 | n | **n** |
| 5 | log_resolution_A | 9.099 | 9.367 | 9.367 | 9.367 | n | **n** |
| 5 | offset_step_A | 2.488 | 2.488 | 2.488 | 2.488 | y | y |
| 5 | d_angles_deg | 5.123 | 5.171 | 5.171 | 5.171 | n | **n** |
| 5 | acc_angles_deg | 1.634 | 1.684 | 1.684 | 1.684 | n | **n** |
| 5 | fsc0143_A | 4.695 | 5.052 | 5.05 | 5.052 | n | **n** |
| 5 | fsc05_A | 7.605 | 7.607 | 7.607 | 7.607 | n | **n** |
| 5 | mean_fsc_60_120 | 0.3533 | 0.3381 | 0.338 | 0.3381 | n | **n** |
| 6 | log_resolution_A | 9.099 | 9.099 | 9.099 | 9.099 | y | y |
| 6 | offset_step_A | 2.488 | 2.488 | 2.488 | 2.488 | y | y |
| 6 | d_angles_deg | 5.351 | 5.213 | 5.212 | 5.213 | n | **n** |
| 6 | acc_angles_deg | 1.653 | 1.638 | 1.638 | 1.638 | n | **n** |
| 6 | fsc0143_A | 5.005 | 5.026 | 5.026 | 5.026 | n | **n** |
| 6 | fsc05_A | 7.595 | 7.556 | 7.556 | 7.557 | n | **n** |
| 6 | mean_fsc_60_120 | 0.3301 | 0.3239 | 0.3239 | 0.324 | n | **n** |
| 7 | log_resolution_A | 7.582 | 8.846 | 8.846 | 8.846 | n | **n** |
| 7 | offset_step_A | 1.338 | 2.488 | 2.488 | 2.488 | n | **n** |
| 7 | d_angles_deg | 4.118 | 5.142 | 5.142 | 5.144 | n | **n** |
| 7 | acc_angles_deg | 1.026 | 1.63 | 1.63 | 1.63 | n | **n** |
| 7 | fsc0143_A | 4.571 | 5.011 | 5.01 | 5.011 | n | **n** |
| 7 | fsc05_A | 4.732 | 7.618 | 7.618 | 7.618 | n | **n** |
| 7 | mean_fsc_60_120 | -0.324 | 0.3361 | 0.3361 | 0.3361 | n | **n** |
| 8 | log_resolution_A | 7.582 | 9.099 | 9.099 | 9.099 | n | **n** |
| 8 | offset_step_A | 1.338 | 2.488 | 2.488 | 2.488 | n | **n** |
| 8 | d_angles_deg | 2.485 | 5.211 | 5.211 | 5.212 | n | **n** |
| 8 | acc_angles_deg | 0.943 | 1.662 | 1.662 | 1.662 | n | **n** |
| 8 | fsc0143_A | 4.203 | 4.994 | 4.994 | 4.998 | n | **n** |
| 8 | fsc05_A | 4.303 | 7.557 | 7.557 | 7.557 | n | **n** |
| 8 | mean_fsc_60_120 | -0.2284 | 0.3368 | 0.3368 | 0.3368 | n | **n** |
| 9 | log_resolution_A | 6.635 | 7.582 | 7.582 | 7.582 | n | **n** |
| 9 | offset_step_A | 0.9203 | 1.337 | 1.337 | 1.337 | n | **n** |
| 9 | d_angles_deg | 1.588 | 3.961 | 3.958 | 3.961 | n | **n** |
| 9 | acc_angles_deg | 0.707 | 1.039 | 1.039 | 1.039 | n | **n** |
| 9 | fsc0143_A | 3.621 | 4.539 | 4.538 | 4.539 | n | **n** |
| 9 | fsc05_A | 4.255 | 4.727 | 4.727 | 4.727 | n | **n** |
| 9 | mean_fsc_60_120 | 0.1325 | -0.3249 | -0.3249 | -0.3241 | n | **n** |
| 10 | log_resolution_A | 6.635 | 7.582 | 7.582 | 7.582 | n | **n** |
| 10 | offset_step_A | 0.9203 | 1.337 | 1.337 | 1.337 | n | **n** |
| 10 | d_angles_deg | 1.071 | 2.231 | 2.231 | 2.232 | n | **n** |
| 10 | acc_angles_deg | 0.659 | 0.945 | 0.945 | 0.945 | n | **n** |
| 10 | fsc0143_A | 3.89 | 4.233 | 4.231 | 4.234 | n | **n** |
| 10 | fsc05_A | 3.978 | 4.311 | 4.311 | 4.312 | n | **n** |
| 10 | mean_fsc_60_120 | 0.1114 | -0.2471 | -0.2477 | -0.2465 | n | **n** |
| 11 | log_resolution_A | 4.825 | 6.635 | 6.635 | 6.635 | n | **n** |
| 11 | offset_step_A | 0.7225 | 0.9166 | 0.9166 | 0.9166 | n | **n** |
| 11 | d_angles_deg | 0.715 | 1.616 | 1.616 | 1.619 | n | **n** |
| 11 | acc_angles_deg | 0.58 | 0.728 | 0.728 | 0.729 | n | **n** |
| 11 | fsc0143_A | 3.575 | 3.593 | 3.593 | 3.596 | n | **n** |
| 11 | fsc05_A | 3.958 | 4.257 | 4.256 | 4.257 | n | **n** |
| 11 | mean_fsc_60_120 | 0.258 | 0.1473 | 0.1448 | 0.1473 | n | **n** |
| 12 | log_resolution_A | 4.825 | 6.635 | 6.635 | 6.635 | n | **n** |
| 12 | offset_step_A | 0.7225 | 0.9166 | 0.9166 | 0.9166 | n | **n** |
| 12 | d_angles_deg | 0.5654 | 1.127 | 1.127 | 1.128 | n | **n** |
| 12 | acc_angles_deg | 0.547 | 0.663 | 0.663 | 0.663 | n | **n** |
| 12 | fsc0143_A | 3.289 | 3.881 | 3.881 | 3.884 | n | **n** |
| 12 | fsc05_A | 3.631 | 3.976 | 3.976 | 3.978 | n | **n** |
| 12 | mean_fsc_60_120 | 0.281 | 0.1307 | 0.1277 | 0.1306 | n | **n** |
| 13 | log_resolution_A | 4.615 | 4.825 | 4.825 | 4.825 | n | **n** |
| 13 | offset_step_A | 0.56 | 0.7112 | 0.7112 | 0.715 | n | **n** |
| 13 | d_angles_deg | 0.3299 | 0.7041 | 0.7008 | 0.704 | n | **n** |
| 13 | acc_angles_deg | 0.516 | 0.576 | 0.576 | 0.576 | n | **n** |
| 13 | fsc0143_A | 3.273 | 3.569 | 3.568 | 3.572 | n | **n** |
| 13 | fsc05_A | 3.554 | 3.955 | 3.955 | 3.956 | n | **n** |
| 13 | mean_fsc_60_120 | 0.3228 | 0.2535 | 0.2522 | 0.2536 | n | **n** |
| 14 | log_resolution_A | 4.615 | 4.615 | 4.615 | 4.615 | y | y |
| 14 | offset_step_A | 0.56 | 0.7112 | 0.7112 | 0.715 | n | **n** |
| 14 | d_angles_deg | 0.2668 | 0.5805 | 0.5792 | 0.5822 | n | **n** |
| 14 | acc_angles_deg | 0.509 | 0.554 | 0.553 | 0.555 | n | **n** |
| 14 | fsc0143_A | 3.203 | 3.275 | 3.275 | 3.28 | n | **n** |
| 14 | fsc05_A | 3.546 | 3.625 | 3.625 | 3.63 | n | **n** |
| 14 | mean_fsc_60_120 | 0.3436 | 0.3045 | 0.3012 | 0.3049 | n | **n** |
| 15 | log_resolution_A | 4.615 | 4.615 | 4.615 | 4.825 | y | y |
| 15 | offset_step_A | 0.56 | 0.7112 | 0.7112 | 0.715 | n | **n** |
| 15 | d_angles_deg | 0.1776 | 0.5537 | 0.5506 | 0.5545 | n | **n** |
| 15 | acc_angles_deg | 0.505 | 0.55 | 0.549 | 0.55 | n | **n** |
| 15 | fsc0143_A | 3.199 | 3.221 | 3.221 | 3.236 | n | **n** |
| 15 | fsc05_A | 3.519 | 3.609 | 3.61 | 3.613 | n | **n** |
| 15 | mean_fsc_60_120 | 0.3557 | 0.3214 | 0.3153 | 0.3213 | n | **n** |
| 16 | log_resolution_A | 4.615 | 4.615 | 4.615 | 4.615 | y | y |
| 16 | offset_step_A | 0.56 | 0.56 | 0.56 | 0.56 | y | y |
| 16 | d_angles_deg | 0.1443 | 0.3354 | 0.3341 | 0.3366 | n | **n** |
| 16 | acc_angles_deg | 0.505 | 0.522 | 0.52 | 0.523 | n | **n** |
| 16 | fsc0143_A | 3.197 | 3.204 | 3.205 | 3.268 | n | y |
| 16 | fsc05_A | 3.517 | 3.537 | 3.535 | 3.538 | n | **n** |
| 16 | mean_fsc_60_120 | 0.3627 | 0.3464 | 0.3332 | 0.346 | n | **n** |
| 17 | log_resolution_A | 4.615 | 4.615 | 4.615 | 4.615 | y | y |
| 17 | offset_step_A | 0.56 | 0.56 | 0.56 | 0.56 | y | y |
| 17 | d_angles_deg | 0.1258 | 0.2428 | 0.2426 | 0.2457 | n | **n** |
| 17 | acc_angles_deg | 0.504 | 0.517 | 0.517 | 0.517 | n | **n** |
| 17 | fsc0143_A | 3.199 | 3.203 | 3.203 | 3.213 | n | y |
| 17 | fsc05_A | 3.516 | 3.532 | 3.528 | 3.531 | n | **n** |
| 17 | mean_fsc_60_120 | 0.3631 | 0.3498 | 0.3478 | 0.3504 | n | **n** |
| final | masked_0143 | 3.01 | 3.01 | 3.008 | 3.01 | y | y |
| final | masked_05 | 3.484 | 3.494 | 3.493 | 3.495 | n | **n** |
| final | mean_fsc_60_120 | 0.5028 | 0.4973 | 0.497 | 0.4976 | n | **n** |

## /opt/relion-opt-tools/testbed/runs/D4/pass3/bg/cont-native-2
schedule 22222233445566777 (17 updates); strict gate vs trunk: FAIL (d0.143 -0.0029, d0.5 -0.0110, dmeanFSC +0.0058); 0.10 A gate PASS
per-update/final values checked: 101; |arm-trunk| > native spread: 89; (info: outside native+trunk [min,max]: 91); VERDICT FAIL
  - schedule 22222233445566777 != trunk 22222222334455566777
  - u4 log_resolution_A 9.36659: |arm-trunk| 0.268 > native spread 0
  - u4 d_angles_deg 4.67789: |arm-trunk| 1.57 > native spread 0
  - u4 acc_angles_deg 1.708: |arm-trunk| 0.008 > native spread 0
  - u4 fsc0143_A 4.82591: |arm-trunk| 0.208 > native spread 0.000178
  - u4 fsc05_A 7.62754: |arm-trunk| 0.071 > native spread 0.000254
  - u4 mean_fsc_60_120 0.407024: |arm-trunk| 0.0182 > native spread 9.68e-05
  - u5 current_image_size 132 not in native+trunk values [134]
  - u5 log_resolution_A 9.09897: |arm-trunk| 0.268 > native spread 0
  - u5 d_angles_deg 5.12259: |arm-trunk| 0.0488 > native spread 0.00058
  - u5 acc_angles_deg 1.634: |arm-trunk| 0.05 > native spread 0
  - u5 fsc0143_A 4.69549: |arm-trunk| 0.356 > native spread 0.00242
  - u5 fsc05_A 7.60519: |arm-trunk| 0.00198 > native spread 0.000266
  - u5 mean_fsc_60_120 0.353316: |arm-trunk| 0.0152 > native spread 0.000112
  - u6 current_image_size 134 not in native+trunk values [132]
  - u6 d_angles_deg 5.35151: |arm-trunk| 0.139 > native spread 0.00082
  - u6 acc_angles_deg 1.653: |arm-trunk| 0.015 > native spread 0
  - u6 fsc0143_A 5.00414: |arm-trunk| 0.0216 > native spread 0.000116
  - u6 fsc05_A 7.59396: |arm-trunk| 0.0377 > native spread 0.000254
  - u6 mean_fsc_60_120 0.33015: |arm-trunk| 0.00629 > native spread 0.000113
  - u7 healpix_order 3 != trunk 2
  - u7 log_resolution_A 7.58248: |arm-trunk| 1.26 > native spread 0
  - u7 offset_step_A 1.33849: |arm-trunk| 1.15 > native spread 0
  - u7 d_angles_deg 4.11963: |arm-trunk| 1.02 > native spread 0.00181
  - u7 acc_angles_deg 1.026: |arm-trunk| 0.604 > native spread 0
  - u7 fsc0143_A 4.57166: |arm-trunk| 0.439 > native spread 0.000476
  - u7 fsc05_A 4.7317: |arm-trunk| 2.89 > native spread 0.000165
  - u7 mean_fsc_60_120 -0.324146: |arm-trunk| 0.66 > native spread 2.8e-05
  - u8 healpix_order 3 != trunk 2
  - u8 current_image_size 148 not in native+trunk values [136]
  - u8 log_resolution_A 7.58248: |arm-trunk| 1.52 > native spread 0
  - u8 offset_step_A 1.33849: |arm-trunk| 1.15 > native spread 0
  - u8 d_angles_deg 2.48587: |arm-trunk| 2.73 > native spread 0.00122
  - u8 acc_angles_deg 0.943: |arm-trunk| 0.719 > native spread 0
  - u8 fsc0143_A 4.20163: |arm-trunk| 0.792 > native spread 0.00431
  - u8 fsc05_A 4.30307: |arm-trunk| 3.25 > native spread 0.000197
  - u8 mean_fsc_60_120 -0.226777: |arm-trunk| 0.564 > native spread 1.98e-05
  - u9 healpix_order 4 != trunk 3
  - u9 current_image_size 148 not in native+trunk values [134]
  - u9 log_resolution_A 6.63467: |arm-trunk| 0.948 > native spread 0
| update | metric | arm | trunk | native+trunk min | native+trunk max | in [min,max] | abs(arm-trunk) <= spread |
|---|---|---|---|---|---|---|---|
| 4 | log_resolution_A | 9.367 | 9.099 | 9.099 | 9.099 | n | **n** |
| 4 | offset_step_A | 2.488 | 2.488 | 2.488 | 2.488 | y | y |
| 4 | d_angles_deg | 4.678 | 6.244 | 6.244 | 6.244 | n | **n** |
| 4 | acc_angles_deg | 1.708 | 1.7 | 1.7 | 1.7 | n | **n** |
| 4 | fsc0143_A | 4.826 | 5.034 | 5.034 | 5.034 | n | **n** |
| 4 | fsc05_A | 7.628 | 7.698 | 7.698 | 7.699 | n | **n** |
| 4 | mean_fsc_60_120 | 0.407 | 0.3888 | 0.3888 | 0.3889 | n | **n** |
| 5 | log_resolution_A | 9.099 | 9.367 | 9.367 | 9.367 | n | **n** |
| 5 | offset_step_A | 2.488 | 2.488 | 2.488 | 2.488 | y | y |
| 5 | d_angles_deg | 5.123 | 5.171 | 5.171 | 5.171 | n | **n** |
| 5 | acc_angles_deg | 1.634 | 1.684 | 1.684 | 1.684 | n | **n** |
| 5 | fsc0143_A | 4.695 | 5.052 | 5.05 | 5.052 | n | **n** |
| 5 | fsc05_A | 7.605 | 7.607 | 7.607 | 7.607 | n | **n** |
| 5 | mean_fsc_60_120 | 0.3533 | 0.3381 | 0.338 | 0.3381 | n | **n** |
| 6 | log_resolution_A | 9.099 | 9.099 | 9.099 | 9.099 | y | y |
| 6 | offset_step_A | 2.488 | 2.488 | 2.488 | 2.488 | y | y |
| 6 | d_angles_deg | 5.352 | 5.213 | 5.212 | 5.213 | n | **n** |
| 6 | acc_angles_deg | 1.653 | 1.638 | 1.638 | 1.638 | n | **n** |
| 6 | fsc0143_A | 5.004 | 5.026 | 5.026 | 5.026 | n | **n** |
| 6 | fsc05_A | 7.594 | 7.556 | 7.556 | 7.557 | n | **n** |
| 6 | mean_fsc_60_120 | 0.3302 | 0.3239 | 0.3239 | 0.324 | n | **n** |
| 7 | log_resolution_A | 7.582 | 8.846 | 8.846 | 8.846 | n | **n** |
| 7 | offset_step_A | 1.338 | 2.488 | 2.488 | 2.488 | n | **n** |
| 7 | d_angles_deg | 4.12 | 5.142 | 5.142 | 5.144 | n | **n** |
| 7 | acc_angles_deg | 1.026 | 1.63 | 1.63 | 1.63 | n | **n** |
| 7 | fsc0143_A | 4.572 | 5.011 | 5.01 | 5.011 | n | **n** |
| 7 | fsc05_A | 4.732 | 7.618 | 7.618 | 7.618 | n | **n** |
| 7 | mean_fsc_60_120 | -0.3241 | 0.3361 | 0.3361 | 0.3361 | n | **n** |
| 8 | log_resolution_A | 7.582 | 9.099 | 9.099 | 9.099 | n | **n** |
| 8 | offset_step_A | 1.338 | 2.488 | 2.488 | 2.488 | n | **n** |
| 8 | d_angles_deg | 2.486 | 5.211 | 5.211 | 5.212 | n | **n** |
| 8 | acc_angles_deg | 0.943 | 1.662 | 1.662 | 1.662 | n | **n** |
| 8 | fsc0143_A | 4.202 | 4.994 | 4.994 | 4.998 | n | **n** |
| 8 | fsc05_A | 4.303 | 7.557 | 7.557 | 7.557 | n | **n** |
| 8 | mean_fsc_60_120 | -0.2268 | 0.3368 | 0.3368 | 0.3368 | n | **n** |
| 9 | log_resolution_A | 6.635 | 7.582 | 7.582 | 7.582 | n | **n** |
| 9 | offset_step_A | 0.9203 | 1.337 | 1.337 | 1.337 | n | **n** |
| 9 | d_angles_deg | 1.589 | 3.961 | 3.958 | 3.961 | n | **n** |
| 9 | acc_angles_deg | 0.707 | 1.039 | 1.039 | 1.039 | n | **n** |
| 9 | fsc0143_A | 3.621 | 4.539 | 4.538 | 4.539 | n | **n** |
| 9 | fsc05_A | 4.255 | 4.727 | 4.727 | 4.727 | n | **n** |
| 9 | mean_fsc_60_120 | 0.133 | -0.3249 | -0.3249 | -0.3241 | n | **n** |
| 10 | log_resolution_A | 6.635 | 7.582 | 7.582 | 7.582 | n | **n** |
| 10 | offset_step_A | 0.9203 | 1.337 | 1.337 | 1.337 | n | **n** |
| 10 | d_angles_deg | 1.071 | 2.231 | 2.231 | 2.232 | n | **n** |
| 10 | acc_angles_deg | 0.659 | 0.945 | 0.945 | 0.945 | n | **n** |
| 10 | fsc0143_A | 3.888 | 4.233 | 4.231 | 4.234 | n | **n** |
| 10 | fsc05_A | 3.978 | 4.311 | 4.311 | 4.312 | n | **n** |
| 10 | mean_fsc_60_120 | 0.1125 | -0.2471 | -0.2477 | -0.2465 | n | **n** |
| 11 | log_resolution_A | 4.825 | 6.635 | 6.635 | 6.635 | n | **n** |
| 11 | offset_step_A | 0.7225 | 0.9166 | 0.9166 | 0.9166 | n | **n** |
| 11 | d_angles_deg | 0.7152 | 1.616 | 1.616 | 1.619 | n | **n** |
| 11 | acc_angles_deg | 0.579 | 0.728 | 0.728 | 0.729 | n | **n** |
| 11 | fsc0143_A | 3.574 | 3.593 | 3.593 | 3.596 | n | **n** |
| 11 | fsc05_A | 3.958 | 4.257 | 4.256 | 4.257 | n | **n** |
| 11 | mean_fsc_60_120 | 0.26 | 0.1473 | 0.1448 | 0.1473 | n | **n** |
| 12 | log_resolution_A | 4.825 | 6.635 | 6.635 | 6.635 | n | **n** |
| 12 | offset_step_A | 0.7225 | 0.9166 | 0.9166 | 0.9166 | n | **n** |
| 12 | d_angles_deg | 0.5649 | 1.127 | 1.127 | 1.128 | n | **n** |
| 12 | acc_angles_deg | 0.548 | 0.663 | 0.663 | 0.663 | n | **n** |
| 12 | fsc0143_A | 3.286 | 3.881 | 3.881 | 3.884 | n | **n** |
| 12 | fsc05_A | 3.634 | 3.976 | 3.976 | 3.978 | n | **n** |
| 12 | mean_fsc_60_120 | 0.2813 | 0.1307 | 0.1277 | 0.1306 | n | **n** |
| 13 | log_resolution_A | 4.615 | 4.825 | 4.825 | 4.825 | n | **n** |
| 13 | offset_step_A | 0.56 | 0.7112 | 0.7112 | 0.715 | n | **n** |
| 13 | d_angles_deg | 0.3303 | 0.7041 | 0.7008 | 0.704 | n | **n** |
| 13 | acc_angles_deg | 0.515 | 0.576 | 0.576 | 0.576 | n | **n** |
| 13 | fsc0143_A | 3.271 | 3.569 | 3.568 | 3.572 | n | **n** |
| 13 | fsc05_A | 3.547 | 3.955 | 3.955 | 3.956 | n | **n** |
| 13 | mean_fsc_60_120 | 0.325 | 0.2535 | 0.2522 | 0.2536 | n | **n** |
| 14 | log_resolution_A | 4.615 | 4.615 | 4.615 | 4.615 | y | y |
| 14 | offset_step_A | 0.56 | 0.7112 | 0.7112 | 0.715 | n | **n** |
| 14 | d_angles_deg | 0.2672 | 0.5805 | 0.5792 | 0.5822 | n | **n** |
| 14 | acc_angles_deg | 0.51 | 0.554 | 0.553 | 0.555 | n | **n** |
| 14 | fsc0143_A | 3.203 | 3.275 | 3.275 | 3.28 | n | **n** |
| 14 | fsc05_A | 3.539 | 3.625 | 3.625 | 3.63 | n | **n** |
| 14 | mean_fsc_60_120 | 0.345 | 0.3045 | 0.3012 | 0.3049 | n | **n** |
| 15 | log_resolution_A | 4.615 | 4.615 | 4.615 | 4.825 | y | y |
| 15 | offset_step_A | 0.56 | 0.7112 | 0.7112 | 0.715 | n | **n** |
| 15 | d_angles_deg | 0.1754 | 0.5537 | 0.5506 | 0.5545 | n | **n** |
| 15 | acc_angles_deg | 0.505 | 0.55 | 0.549 | 0.55 | n | **n** |
| 15 | fsc0143_A | 3.201 | 3.221 | 3.221 | 3.236 | n | **n** |
| 15 | fsc05_A | 3.516 | 3.609 | 3.61 | 3.613 | n | **n** |
| 15 | mean_fsc_60_120 | 0.3559 | 0.3214 | 0.3153 | 0.3213 | n | **n** |
| 16 | log_resolution_A | 4.615 | 4.615 | 4.615 | 4.615 | y | y |
| 16 | offset_step_A | 0.56 | 0.56 | 0.56 | 0.56 | y | y |
| 16 | d_angles_deg | 0.1434 | 0.3354 | 0.3341 | 0.3366 | n | **n** |
| 16 | acc_angles_deg | 0.505 | 0.522 | 0.52 | 0.523 | n | **n** |
| 16 | fsc0143_A | 3.197 | 3.204 | 3.205 | 3.268 | n | y |
| 16 | fsc05_A | 3.515 | 3.537 | 3.535 | 3.538 | n | **n** |
| 16 | mean_fsc_60_120 | 0.3642 | 0.3464 | 0.3332 | 0.346 | n | **n** |
| 17 | log_resolution_A | 4.615 | 4.615 | 4.615 | 4.615 | y | y |
| 17 | offset_step_A | 0.56 | 0.56 | 0.56 | 0.56 | y | y |
| 17 | d_angles_deg | 0.1268 | 0.2428 | 0.2426 | 0.2457 | n | **n** |
| 17 | acc_angles_deg | 0.505 | 0.517 | 0.517 | 0.517 | n | **n** |
| 17 | fsc0143_A | 3.199 | 3.203 | 3.203 | 3.213 | n | y |
| 17 | fsc05_A | 3.515 | 3.532 | 3.528 | 3.531 | n | **n** |
| 17 | mean_fsc_60_120 | 0.3646 | 0.3498 | 0.3478 | 0.3504 | n | **n** |
| final | masked_0143 | 3.007 | 3.01 | 3.008 | 3.01 | n | **n** |
| final | masked_05 | 3.483 | 3.494 | 3.493 | 3.495 | n | **n** |
| final | mean_fsc_60_120 | 0.5031 | 0.4973 | 0.497 | 0.4976 | n | **n** |
