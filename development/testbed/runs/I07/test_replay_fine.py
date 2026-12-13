#!/usr/bin/env python3
import unittest
import numpy as np
from replay_fine import decode, weights, threshold


class FineReplayTest(unittest.TestCase):
    def setUp(self):
        self.ids = np.array([0, 1, 2, 3, 12, 13, 14, 15], dtype=np.uint64)
        self.rot = np.repeat([0, 1], 4).astype(np.uint64)
        self.trans = np.array([0, 1, 0, 1, 2, 3, 2, 3], dtype=np.uint64)
        self.starts = np.array([0, 2, 4, 6], dtype=np.uint64)
        self.lengths = np.array([2, 2, 2, 2], dtype=np.uint64)
        self.info = dict(directions=2, psi=1, translations=2, rot_children=2, trans_children=2)

    def test_candidate_identity_and_parent_priors(self):
        o, t, parent = decode(self.ids, self.rot, self.trans, self.starts, self.lengths, self.info)
        np.testing.assert_array_equal(o, [0, 0, 0, 0, 1, 1, 1, 1])
        np.testing.assert_array_equal(t, o)
        np.testing.assert_array_equal(parent, [0, 0, 0, 0, 3, 3, 3, 3])
        output = weights(np.arange(8, dtype=np.float32)+10, o, t, np.array([0, -1], np.float32),
                         np.array([0, -2], np.float32), np.array([True, False]), np.array([False, False]), 10.)
        self.assertEqual(np.flatnonzero(output).tolist(), [4, 5, 6, 7])
        self.assertEqual(np.argmax(output), 4)

    def test_bad_translation_index(self):
        self.trans[6] = 1
        with self.assertRaises(ValueError):
            decode(self.ids, self.rot, self.trans, self.starts, self.lengths, self.info)

    def test_job_hole(self):
        self.starts[1] += 1
        with self.assertRaises(ValueError):
            decode(self.ids, self.rot, self.trans, self.starts, self.lengths, self.info)

    def test_inclusive_threshold_with_zero_weights(self):
        w = np.array([2, 0, 1, 2], dtype=np.float32)
        selected = w >= threshold(w, .6, 5.)
        self.assertEqual(selected.tolist(), [True, False, False, True])


if __name__ == '__main__':
    unittest.main()
