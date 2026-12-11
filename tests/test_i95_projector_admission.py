#!/usr/bin/env python3
"""Regression for I95 FIX-RIB-CLS 2-iteration projector imbalance.
Run with MSTEP timers, n3/j8, 4 classes. Both ranks must use the fast
transform path; generous limits separate CPU fallback (~5s) from GPU (~0.3s).
"""
import pathlib, re, sys, unittest
text=pathlib.Path(sys.argv.pop()).read_text(errors='replace')
class ProjectorAdmission(unittest.TestCase):
    def test_both_followers_avoid_cpu_fft_fallback(self):
        self.assertIn('EXIT_CODE 0',text)
        for rank in (1,2):
            m=re.search(rf'MSTEP rank={rank} P:  TIMING_TRANS\s+wall_s\s+([\d.]+) calls (\d+)',text)
            self.assertIsNotNone(m,f'missing rank {rank} timer')
            self.assertEqual(int(m[2]),8)
            self.assertLess(float(m[1]),1.0,f'rank {rank} fell back to CPU FFT')
            g=re.search(rf'MSTEP rank={rank} P:  TIMING_GRID\s+wall_s\s+([\d.]+)',text)
            self.assertIsNotNone(g)
            self.assertLess(float(g[1]),0.1,f'rank {rank} used CPU gridding')
unittest.main()
