# Current-head attribution (opt/int3 18f23ed4 = builds/A2w), 2026-12-02, EPP performance

E-step = RELION `expectation` timer of the plain (timers) run; kernel times from `nsys -t cuda` (prof.sh). Shares are kernel time / E-step wall (upper bound of the E-step saving if that kernel class vanished).

| regime | E-step s | all kernels | coarse SGEMM | local coarse (v3+prep) | fine diff2 | wavg+BP | weights pipeline |
|---|---|---|---|---|---|---|---|
| G3 | 2.67 | 75% | 45.8% | 0.7% | 2.1% | 1.3% | 14.5% |
| RG3 | 2.60 | 60% | 27.7% | 0.5% | 2.7% | 1.5% | 14.6% |
| RE2 | 1.72 | 42% | 1.5% | 0.4% | 10.2% | 9.2% | 8.2% |
| L5 | 1.02 | 38% | 0.0% | 8.1% | 8.8% | 4.0% | 7.4% |
| RL5 | 1.83 | 31% | 0.0% | 4.9% | 8.3% | 3.4% | 3.8% |
