import unittest

import numpy as np

from replay_coarse_scoring import coarse_scores, scatter_scores


class CoarseScoring(unittest.TestCase):
    def test_phase_corr_seed_and_outside_radius(self):
        # Fourier grid 2 x 2. With identity and r²=0 only DC projects;
        # outside the radius the particle term must still be included.
        tex = np.zeros((2, 2, 2, 2), np.float32)
        tex[0, 0, 0] = [3, 4]
        image = np.asarray([[3, 4], [1, 0], [0, 2], [0, 0]], np.float32)
        corr = np.asarray([1, 2, 3, 4], np.float32)
        trans = np.asarray([[0, 0], [np.pi, np.pi]], np.float32)
        # The phase rotates only the non-DC terms, whose norm is unchanged.
        answer = coarse_scores(tex, (2, 2, 0, 0, 1, 0, 0), np.eye(3, dtype=np.float32)[None],
                               image, corr, trans, 11)
        np.testing.assert_allclose(answer, [[18, 18]], rtol=0, atol=1e-6)

    def test_phase_rotates_the_image_with_positive_sign(self):
        tex = np.zeros((2, 2, 2, 2), np.float32)
        tex[0, 0, 1] = [0, 1]
        image = np.asarray([[0, 0], [1, 0]], np.float32)
        trans = np.asarray([[np.pi/2, 0], [-np.pi/2, 0]], np.float32)
        out = coarse_scores(tex, (2, 1, 1, 1, 1, 0, 0), np.eye(3, dtype=np.float32)[None],
                            image, np.ones(2, np.float32), trans, 0)
        np.testing.assert_allclose(out, [[0, 2]], rtol=0, atol=1e-6)

    def test_scatter_preserves_noncandidate_sentinel(self):
        result = scatter_scores(np.array([[1, 2], [3, 4]], np.float32), np.array([2, 0]), 3)
        self.assertEqual(result.shape, (3, 2))
        np.testing.assert_array_equal(result[[2, 0]], [[1, 2], [3, 4]])
        self.assertTrue(np.isneginf(result[1]).all())
        with self.assertRaises(ValueError):
            scatter_scores(np.ones((2, 2)), np.array([0, 0]), 3)


if __name__ == '__main__':
    unittest.main()
