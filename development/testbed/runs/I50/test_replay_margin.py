import unittest

import numpy as np

from replay_margin import metrics, window_selection


class Margin(unittest.TestCase):
    def test_window_never_skips_negative_remainders_and_rescores_overflow(self):
        raw = np.array([[8, 11, 19, 21]], np.float32)
        b = np.array([[0, 2, 2, 0]], np.float32)
        np.testing.assert_array_equal(window_selection(raw, b, 9, 8, 2, 9),
                                      [[True, True, False, False]])
        np.testing.assert_array_equal(window_selection(raw, b, 9, 8, 2, 1), [[True]*4])

    def test_metrics_use_reference_mass_of_dropped_entries(self):
        ref = np.array([.7, .2, .09, .01])
        a = np.array([True, True, False, False])
        b = np.array([True, False, True, True])
        m = metrics(ref, a, b)
        self.assertAlmostEqual(m['jaccard'], .25)
        self.assertAlmostEqual(m['dropped_mass'], .2)
        self.assertAlmostEqual(m['extra_parents'], 1)
        self.assertFalse(m['pass_gate'])


if __name__ == '__main__':
    unittest.main()
