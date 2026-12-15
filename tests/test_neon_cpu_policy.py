#!/usr/bin/env python3
"""Source-level default-safety gate; runtime parity is checked separately."""
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[1]


class NeonCpuPolicy(unittest.TestCase):
    def test_unqualified_workers_and_crop_default_off(self):
        source = (ROOT / 'src/jaz/single_particle/motion/motion_estimator.cpp').read_text()
        self.assertIn('"--mg_workers", "Concurrent micrograph worker pools per rank (0 = auto, 1 = off)", "1"', source)
        self.assertIn('"--cc_crop_radius", "Half-width [px] of cropped correlation maps around initial tracks (0 = full)", "0"', source)


if __name__ == '__main__':
    unittest.main()
